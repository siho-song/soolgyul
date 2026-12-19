/**
 * The lists the fit screens show, each drink with its verdict for the
 * member: a page of a name search, the 자주 찾는 술, a page of 저장한 술
 * and one of the home's 인기 술 lists. The drinks are read here, judged
 * here, and answered in the order the list gives them.
 */
import {
  callRpc,
  type ServiceRest,
  serviceRest,
} from "../database/service_rest.ts";
import { boundedFetch } from "../supabase.ts";
import { SoolgyulHttpError } from "../http.ts";
import type {
  Drink,
  FitRows,
  FitSearchAnswer,
  LineupFitList,
  SavedFitDrinks,
} from "../contract/api.g.ts";
import type { FitJudge } from "./service.ts";
import { ANY_BAND, PRICE_BANDS } from "./visitor_ranking.ts";

/**
 * The 주종 a list may be kept to: catalog category keys, the keys a
 * member's 관심 주종 are.
 */
export const DRINK_KINDS = ["wine", "whisky", "sake", "korean_traditional"];

export type SearchPage = {
  drinks: Drink[];
  note: string | null;
  has_more: boolean;
};

/**
 * One of the home's 인기 술 lists: its 주종's popular bottles, each band's
 * first before any band's second, and the band of each (bands[i] is
 * drinks[i]'s).
 */
export type Lineup = {
  key: string;
  kind: string;
  note: string;
  drinks: Drink[];
  bands: string[];
};

export interface FitRowsCatalog {
  /** A page of [query]'s drinks, of the 주종 [kind] or all. */
  search(
    query: string,
    offset: number,
    kind: string | null,
  ): Promise<SearchPage>;
  /** The 자주 찾는 술 of [userId], of the 주종 [kind] or of all. */
  suggested(userId: string, kind: string | null): Promise<Drink[]>;
  saved(
    userId: string,
    offset: number,
    kind: string | null,
  ): Promise<{ total: number; drinks: Drink[] }>;
  /** The shown lineup [key]; null when there is none. */
  lineup(key: string): Promise<Lineup | null>;
}

export class SupabaseFitRowsCatalog implements FitRowsCatalog {
  private readonly rest: ServiceRest;

  constructor(
    supabaseUrl: string,
    serviceRoleKey: string,
    fetchImpl: typeof fetch = boundedFetch,
  ) {
    this.rest = serviceRest(supabaseUrl, serviceRoleKey, fetchImpl);
  }

  // No 주종 is sent as no argument, so a database without the argument
  // still answers.
  search(
    query: string,
    offset: number,
    kind: string | null,
  ): Promise<SearchPage> {
    return callRpc<SearchPage>(this.rest, "soolgyul_search_catalog", {
      p_query: query,
      p_offset: offset,
      ...(kind === null ? {} : { p_kind: kind }),
    });
  }

  async suggested(userId: string, kind: string | null): Promise<Drink[]> {
    const drinks = await callRpc<Drink[] | null>(
      this.rest,
      "soolgyul_get_suggested_drinks_for",
      { p_user_id: userId, ...(kind === null ? {} : { p_kind: kind }) },
    );
    return drinks ?? [];
  }

  saved(
    userId: string,
    offset: number,
    kind: string | null,
  ): Promise<{ total: number; drinks: Drink[] }> {
    return callRpc(this.rest, "soolgyul_get_saved_drinks_for", {
      p_user_id: userId,
      p_offset: offset,
      p_kind: kind,
    });
  }

  lineup(key: string): Promise<Lineup | null> {
    return callRpc<Lineup | null>(this.rest, "soolgyul_get_home_lineup_for", {
      p_key: key,
    });
  }
}

/** [drinks] in their order, each with its verdict. */
export async function fitRowsOf(
  judge: FitJudge,
  drinks: readonly Drink[],
): Promise<FitRows> {
  const answer = await judge(drinks.map((drink) => drink.id));
  const verdicts = new Map(
    answer.verdicts.map((verdict) => [verdict.drink_id, verdict]),
  );
  return {
    has_cards: answer.has_cards,
    no_cards_note: answer.no_cards_note,
    rows: drinks.flatMap((drink) => {
      const verdict = verdicts.get(drink.id);
      return verdict ? [{ drink, verdict }] : [];
    }),
  };
}

export async function searchWithFit(
  catalog: FitRowsCatalog,
  judge: FitJudge,
  query: string,
  offset: number,
  kind: string | null = null,
): Promise<FitSearchAnswer> {
  const words = query.trim();
  if (words === "") {
    return { ...(await fitRowsOf(judge, [])), note: null, has_more: false };
  }
  const page = await catalog.search(words, offset, kind);
  return {
    ...(await fitRowsOf(judge, page.drinks)),
    note: page.note,
    has_more: page.has_more,
  };
}

export async function suggestedWithFit(
  catalog: FitRowsCatalog,
  judge: FitJudge,
  userId: string,
  kind: string | null = null,
): Promise<FitRows> {
  return fitRowsOf(judge, await catalog.suggested(userId, kind));
}

export async function savedWithFit(
  catalog: FitRowsCatalog,
  judge: FitJudge,
  userId: string,
  offset: number,
  kind: string | null,
): Promise<SavedFitDrinks> {
  const page = await catalog.saved(userId, offset, kind);
  return { ...(await fitRowsOf(judge, page.drinks)), total: page.total };
}

/**
 * The lineup [key] as its page shows it, of the price band [band] (null or
 * any: every band). Every bottle is given a face where the member's records
 * can say anything of it: the bottles judged from records of their own kind
 * best fit first, then those guessed from other kinds in the order of their
 * faces. Bottles of one rank keep the list's order. What is left (a member
 * with no card, a bottle with no data) stays in the list's order. The bands the list may be
 * narrowed to come with it, cheapest first and 상관없어요 last; a band the
 * list does not have is answered as every band.
 */
export async function lineupWithFit(
  catalog: FitRowsCatalog,
  judge: FitJudge,
  key: string,
  band: string | null = null,
): Promise<LineupFitList> {
  const lineup = await catalog.lineup(key);
  if (!lineup) throw new SoolgyulHttpError(404, "lineup_not_found");
  const listed = new Set(lineup.bands ?? []);
  const kindBands = (PRICE_BANDS[lineup.kind]?.bands ?? []).filter((each) =>
    listed.has(each.key)
  );
  const chosen = kindBands.some((each) => each.key === band) ? band : null;
  const drinks = lineup.drinks.filter((_, at) =>
    chosen === null || lineup.bands[at] === chosen
  );
  const answer = await judge(drinks.map((drink) => drink.id));
  const verdicts = new Map(
    answer.verdicts.map((verdict) => [verdict.drink_id, verdict]),
  );
  const found = drinks.flatMap((drink, place) => {
    const verdict = verdicts.get(drink.id);
    return verdict ? [{ drink, verdict, place }] : [];
  });
  const ranked = (rows: typeof found) =>
    rows.sort((a, b) => a.verdict.rank - b.verdict.rank || a.place - b.place)
      .map(({ drink, verdict }) => ({ drink, verdict }));
  return {
    key: lineup.key,
    kind: lineup.kind,
    note: lineup.note,
    has_cards: answer.has_cards,
    no_cards_note: answer.no_cards_note,
    rows: ranked(found.filter((row) => row.verdict.shown)),
    guess_rows: ranked(
      found.filter((row) => !row.verdict.shown && row.verdict.guessed),
    ),
    bands: kindBands.length ? [...kindBands, ANY_BAND] : [],
    band: chosen ?? ANY_BAND.key,
  };
}
