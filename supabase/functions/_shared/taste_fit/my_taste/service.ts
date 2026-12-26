/**
 * 내 술 취향 (the home's 어느새 파악당한 내 술 취향) as the contract carries
 * it: for each 주종 the member has a record of, what their taste is and the
 * moments it changed.
 */
import {
  callRpc,
  type ServiceRest,
  serviceRest,
} from "../../database/service_rest.ts";
import { type Account, readAccount } from "../../database/accounts.ts";
import { SoolgyulHttpError } from "../../http.ts";
import { josa } from "../../korean.ts";
import { boundedFetch } from "../../supabase.ts";
import { drinkName } from "../../record_reading/dictionary/dictionary.ts";
import {
  type LoadedRecord,
  loadRecordReadings,
} from "../../record_reading/load_record_readings.ts";
import type {
  Drink,
  KindTaste,
  MyTaste,
  TasteMoment,
} from "../../contract/api.g.ts";
import { type TasteRecord, tasteRecord } from "./kind_taste.ts";
import { type TasteChange, tasteChanges } from "./moments.ts";

export interface MyTasteStore {
  loadReader(userId: string): Promise<Account>;
  /** The member's records as answered, oldest first. */
  loadRecords(userId: string): Promise<LoadedRecord[]>;
  /** The published drinks of these ids. */
  loadDrinks(drinkIds: readonly string[]): Promise<Drink[]>;
}

export class SupabaseMyTasteStore implements MyTasteStore {
  private readonly rest: ServiceRest;

  constructor(
    supabaseUrl: string,
    serviceRoleKey: string,
    fetchImpl: typeof fetch = boundedFetch,
  ) {
    this.rest = serviceRest(supabaseUrl, serviceRoleKey, fetchImpl);
  }

  loadReader(userId: string): Promise<Account> {
    return readAccount(this.rest, userId);
  }

  loadRecords(userId: string): Promise<LoadedRecord[]> {
    return loadRecordReadings(this.rest, userId);
  }

  async loadDrinks(drinkIds: readonly string[]): Promise<Drink[]> {
    if (drinkIds.length === 0) return [];
    return await callRpc<Drink[] | null>(
      this.rest,
      "soolgyul_friend_note_drinks",
      { p_ids: [...new Set(drinkIds)] },
    ) ?? [];
  }
}

/** A record that can be read, with where it came from. */
type Kept = { loaded: LoadedRecord; record: TasteRecord };

/** The 주종 in the order the app shows them. */
const KINDS = ["whisky", "wine", "sake", "korean_traditional"] as const;

export async function myTaste(
  store: MyTasteStore,
  userId: string,
): Promise<MyTaste> {
  const [reader, loaded] = await Promise.all([
    store.loadReader(userId),
    store.loadRecords(userId),
  ]);
  if (!reader.active) {
    throw new SoolgyulHttpError(403, "active_account_required");
  }
  const kept = loaded.flatMap((each): Kept[] => {
    const record = each.reading
      ? tasteRecord(each.reading.answers, each.reading.bottle)
      : null;
    return record ? [{ loaded: each, record }] : [];
  });
  const kinds = KINDS.flatMap((kind) => {
    const own = kept.filter(({ record }) => record.category === kind);
    return own.length > 0
      ? [{ kind, own, changes: tasteChanges(own.map(({ record }) => record)) }]
      : [];
  });
  const drinks = new Map(
    (await store.loadDrinks(
      kinds.flatMap(({ own, changes }) =>
        changes.map(({ at }) => own[at].loaded.drink_id)
      ),
    )).map((drink) => [drink.id, drink]),
  );
  return {
    opening_kind: kept.at(-1)?.record.category ?? null,
    kinds: kinds.map(({ kind, own, changes }): KindTaste => {
      const now = changes.at(-1)?.taste;
      return {
        kind,
        records: own.length,
        taste: now
          ? {
            words: now.words,
            name: now.style.name,
            lookalike: now.style.like,
            lookalike_note: now.style.note,
            headline: now.headline,
            gauges: now.gauges(),
            aromas: now.aromas(),
            moments: changes.map((change) =>
              momentOf(change, own, drinks, kind)
            ).reverse(),
          }
          : null,
      };
    }),
  };
}

function momentOf(
  { at, taste, changes }: TasteChange,
  own: readonly Kept[],
  drinks: ReadonlyMap<string, Drink>,
  kind: string,
): TasteMoment {
  const { loaded, record } = own[at];
  const { name } = record.bottle;
  return {
    nickname: `${taste.words} ${taste.style.name}`,
    recorded_at: loaded.recorded_at,
    note: at === 0
      ? josa(`${name}{이} 첫 ${drinkName(kind)} 기록이었어요`)
      : josa(`${name}{을} 드신 날부터`),
    changes,
    photo_url: drinks.get(loaded.drink_id)?.photo_url ?? null,
  };
}
