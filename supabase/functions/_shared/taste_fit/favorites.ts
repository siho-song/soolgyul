/**
 * 아끼는 술: the records a member holds dear, picked among their own records.
 * The list is the member's own, the newest added first; the choices are all
 * their records, the best-rated first, each saying whether it is on the list.
 */
import { UUID_PATTERN } from "../contract.ts";
import {
  callRpc,
  type ServiceRest,
  serviceRest,
} from "../database/service_rest.ts";
import { SoolgyulHttpError } from "../http.ts";
import { boundedFetch } from "../supabase.ts";
import type {
  Drink,
  FavoriteDrink,
  FavoriteDrinks,
  FavoriteRecordChoice,
  FavoriteRecordChoices,
  FavoriteState,
} from "../contract/api.g.ts";

/** A record as the database answers it; the list adds `added_at`, the choices `favorite`. */
type RecordRow = {
  drink: Drink;
  record_id: string;
  rating: number | null;
  memo: string | null;
  recorded_at: string;
};
/** The list adds when it was kept and the record's card, which opens it. */
export type FavoriteRow = RecordRow & {
  added_at: string;
  card_id?: string | null;
};
export type FavoriteChoiceRow = RecordRow & { favorite: boolean };

export interface FavoritesStore {
  /** The member's list, the newest added first. */
  list(userId: string): Promise<FavoriteRow[]>;
  /** All the member's own records, the best-rated first (none last), then the newest. */
  choices(userId: string): Promise<FavoriteChoiceRow[]>;
  /** Puts the record on the list or takes it off; whether it is on now, null when it is not the member's own. */
  set(
    userId: string,
    recordId: string,
    favorite: boolean,
  ): Promise<boolean | null>;
}

export class SupabaseFavoritesStore implements FavoritesStore {
  private readonly rest: ServiceRest;

  constructor(
    supabaseUrl: string,
    serviceRoleKey: string,
    fetchImpl: typeof fetch = boundedFetch,
  ) {
    this.rest = serviceRest(supabaseUrl, serviceRoleKey, fetchImpl);
  }

  async list(userId: string): Promise<FavoriteRow[]> {
    return await callRpc<FavoriteRow[] | null>(
      this.rest,
      "soolgyul_my_favorite_records",
      { p_user_id: userId },
    ) ?? [];
  }

  async choices(userId: string): Promise<FavoriteChoiceRow[]> {
    return await callRpc<FavoriteChoiceRow[] | null>(
      this.rest,
      "soolgyul_favorite_record_choices",
      { p_user_id: userId },
    ) ?? [];
  }

  set(userId: string, recordId: string, favorite: boolean) {
    return callRpc<boolean | null>(this.rest, "soolgyul_set_favorite_record", {
      p_user_id: userId,
      p_record_id: recordId,
      p_favorite: favorite,
    });
  }
}

/** The stars and note when the member wrote them, left out when not. */
function written(row: RecordRow) {
  return {
    ...(row.rating === null ? {} : { rating: row.rating }),
    ...(row.memo ? { memo: row.memo } : {}),
  };
}

export async function myFavoriteDrinks(
  store: FavoritesStore,
  userId: string,
): Promise<FavoriteDrinks> {
  const rows = await store.list(userId);
  return {
    drinks: rows.map((row): FavoriteDrink => ({
      drink: row.drink,
      record_id: row.record_id,
      ...(row.card_id ? { card_id: row.card_id } : {}),
      ...written(row),
      recorded_at: row.recorded_at,
      added_at: row.added_at,
    })),
  };
}

export async function favoriteRecordChoices(
  store: FavoritesStore,
  userId: string,
): Promise<FavoriteRecordChoices> {
  const rows = await store.choices(userId);
  return {
    records: rows.map((row): FavoriteRecordChoice => ({
      record_id: row.record_id,
      drink: row.drink,
      ...written(row),
      recorded_at: row.recorded_at,
      favorite: row.favorite,
    })),
  };
}

export async function setFavoriteRecord(
  store: FavoritesStore,
  userId: string,
  body: unknown,
): Promise<FavoriteState> {
  const fields = (body && typeof body === "object" ? body : {}) as Record<
    string,
    unknown
  >;
  if (
    typeof fields.record_id !== "string" ||
    !UUID_PATTERN.test(fields.record_id) ||
    typeof fields.favorite !== "boolean"
  ) {
    throw new SoolgyulHttpError(400, "note_invalid");
  }
  const now = await store.set(userId, fields.record_id, fields.favorite);
  if (now === null) throw new SoolgyulHttpError(404, "record_not_found");
  return { favorite: now };
}
