/**
 * The list of one camera, menu or album judgment, held here: the app adds a
 * photo or a drink under the judgment's id, and is answered the whole list
 * as it shows it: the drinks with a face best fit first, then those guessed
 * from other kinds and those neither judged nor guessed.
 */
import { SoolgyulHttpError } from "../http.ts";
import {
  callRpc,
  DatabaseError,
  type ServiceRest,
  serviceRest,
} from "../database/service_rest.ts";
import { boundedFetch } from "../supabase.ts";
import type {
  DiscoveryEvent,
  Drink,
  FitJudgmentSource,
  FitList,
  TasteFitVerdict,
} from "../contract/api.g.ts";
import type { FitJudge } from "../taste_fit/service.ts";

/** A judgment's list as it is kept: its drinks in the order found. */
export type HeldFitList = {
  judgment_id: string;
  revision: number;
  left_out: boolean;
  drinks: Drink[];
};

export interface FitListStore {
  /**
   * Adds [drinkIds] to [userId]'s judgment [judgmentId], making it when it
   * is new; [leftOut] says drinks were found that it does not show.
   */
  add(
    userId: string,
    judgmentId: string,
    source: FitJudgmentSource,
    drinkIds: readonly string[],
    leftOut: boolean,
  ): Promise<HeldFitList>;
  get(userId: string, judgmentId: string): Promise<HeldFitList>;
  /** Counts a label found or missed; a failure is let go. */
  record(
    userId: string,
    kind: DiscoveryEvent,
    drinkId: string | null,
    query: string,
  ): Promise<void>;
}

export class SupabaseFitListStore implements FitListStore {
  private readonly rest: ServiceRest;

  constructor(
    supabaseUrl: string,
    serviceRoleKey: string,
    fetchImpl: typeof fetch = boundedFetch,
  ) {
    this.rest = serviceRest(supabaseUrl, serviceRoleKey, fetchImpl);
  }

  add(
    userId: string,
    judgmentId: string,
    source: FitJudgmentSource,
    drinkIds: readonly string[],
    leftOut: boolean,
  ): Promise<HeldFitList> {
    return refused(callRpc<HeldFitList>(
      this.rest,
      "soolgyul_add_to_fit_list_for",
      {
        p_user_id: userId,
        p_judgment_id: judgmentId,
        p_source: source,
        p_drink_ids: drinkIds,
        p_left_out: leftOut,
      },
    ));
  }

  get(userId: string, judgmentId: string): Promise<HeldFitList> {
    return refused(callRpc<HeldFitList>(
      this.rest,
      "soolgyul_get_fit_list_for",
      { p_user_id: userId, p_judgment_id: judgmentId },
    ));
  }

  async record(
    userId: string,
    kind: DiscoveryEvent,
    drinkId: string | null,
    query: string,
  ): Promise<void> {
    try {
      await callRpc(this.rest, "soolgyul_record_discovery_event_for", {
        p_user_id: userId,
        event_kind: kind,
        event_surface: "taste_fit",
        target_alcohol_item_id: drinkId,
        event_query: query,
      });
    } catch (error) {
      console.error(JSON.stringify({
        event: "fit_list_record_failed",
        reason: error instanceof Error ? error.message : String(error),
      }));
    }
  }
}

async function refused<T>(call: Promise<T>): Promise<T> {
  try {
    return await call;
  } catch (error) {
    if (error instanceof DatabaseError && error.code === "P0002") {
      throw new SoolgyulHttpError(404, "judgment_not_found");
    }
    if (error instanceof DatabaseError && error.code === "42501") {
      throw new SoolgyulHttpError(403, "active_account_required");
    }
    if (error instanceof DatabaseError && error.code === "22023") {
      throw new SoolgyulHttpError(400, "judgment_source_invalid");
    }
    throw error;
  }
}

/**
 * Adds the drinks [found] (in the order found) to [userId]'s judgment, every
 * one of them; those the fit check shows with no face are also noted as left
 * out, for an app that lists only the faces. The list after.
 */
export async function fitListAdding(
  judge: FitJudge,
  store: FitListStore,
  userId: string,
  judgmentId: string,
  source: FitJudgmentSource,
  found: readonly string[],
): Promise<FitList> {
  const asked = found.length === 0 ? null : await judge(found);
  const shown = new Set(
    (asked?.verdicts ?? []).filter((verdict) => verdict.shown).map((
      verdict,
    ) => verdict.drink_id),
  );
  const held = await store.add(
    userId,
    judgmentId,
    source,
    found,
    found.some((id) => !shown.has(id)),
  );
  const known = new Map(
    (asked?.verdicts ?? []).map((verdict) => [verdict.drink_id, verdict]),
  );
  const rest = held.drinks.map((drink) => drink.id).filter((id) =>
    !known.has(id)
  );
  const answer = rest.length === 0 && asked !== null
    ? asked
    : await judge(rest);
  for (const verdict of answer.verdicts) known.set(verdict.drink_id, verdict);
  return fitListOf(held, known, answer.has_cards, answer.no_cards_note);
}

/** [userId]'s judgment [judgmentId], as the cards stand now. */
export async function fitListHeld(
  judge: FitJudge,
  store: FitListStore,
  userId: string,
  judgmentId: string,
): Promise<FitList> {
  const held = await store.get(userId, judgmentId);
  const answer = await judge(held.drinks.map((drink) => drink.id));
  return fitListOf(
    held,
    new Map(answer.verdicts.map((verdict) => [verdict.drink_id, verdict])),
    answer.has_cards,
    answer.no_cards_note,
  );
}

/**
 * The list as a screen shows it: the drinks with a face, the best fit
 * first; those guessed from the member's other kinds, in the order of their
 * faces; and the rest in the order found. Drinks of one rank keep the order
 * found.
 */
export function fitListOf(
  held: HeldFitList,
  verdicts: ReadonlyMap<string, TasteFitVerdict>,
  hasCards: boolean,
  noCardsNote: string | null,
): FitList {
  const found = held.drinks.flatMap((drink, place) => {
    const verdict = verdicts.get(drink.id);
    return verdict ? [{ drink, verdict, place }] : [];
  });
  const ranked = (rows: typeof found) =>
    rows.sort((a, b) => a.verdict.rank - b.verdict.rank || a.place - b.place)
      .map(({ drink, verdict }) => ({ drink, verdict }));
  return {
    judgment_id: held.judgment_id,
    revision: held.revision,
    has_cards: hasCards,
    no_cards_note: noCardsNote,
    rows: ranked(found.filter((row) => row.verdict.shown)),
    guess_rows: ranked(
      found.filter((row) => !row.verdict.shown && row.verdict.guessed),
    ),
    unjudged_rows: found.filter((row) =>
      !row.verdict.shown && !row.verdict.guessed
    ).map(({ drink, verdict }) => ({ drink, verdict })),
    left_out: held.left_out,
  };
}
