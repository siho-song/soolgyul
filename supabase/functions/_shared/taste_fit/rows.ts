/**
 * The lists the fit screens show, each drink with its verdict for the
 * member: a page of a name search, the 자주 찾는 술 and a page of 저장한
 * 술. The drinks are read here, judged here, and answered in the order the
 * list gives them.
 */
import {
  callRpc,
  type ServiceRest,
  serviceRest,
} from "../database/service_rest.ts";
import { boundedFetch } from "../supabase.ts";
import type {
  Drink,
  FitRows,
  FitSearchAnswer,
  SavedFitDrinks,
} from "../contract/api.g.ts";
import type { FitJudge } from "./service.ts";

/** The 주종 a saved list may be kept to: catalog category keys. */
export const DRINK_KINDS = ["wine", "whisky", "sake", "korean_traditional"];

export type SearchPage = {
  drinks: Drink[];
  note: string | null;
  has_more: boolean;
};

export interface FitRowsCatalog {
  search(query: string, offset: number): Promise<SearchPage>;
  suggested(userId: string): Promise<Drink[]>;
  saved(
    userId: string,
    offset: number,
    kind: string | null,
  ): Promise<{ total: number; drinks: Drink[] }>;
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

  search(query: string, offset: number): Promise<SearchPage> {
    return callRpc<SearchPage>(this.rest, "soolgyul_search_catalog", {
      p_query: query,
      p_offset: offset,
    });
  }

  async suggested(userId: string): Promise<Drink[]> {
    const drinks = await callRpc<Drink[] | null>(
      this.rest,
      "soolgyul_get_suggested_drinks_for",
      { p_user_id: userId },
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
): Promise<FitSearchAnswer> {
  const words = query.trim();
  if (words === "") {
    return { ...(await fitRowsOf(judge, [])), note: null, has_more: false };
  }
  const page = await catalog.search(words, offset);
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
): Promise<FitRows> {
  return fitRowsOf(judge, await catalog.suggested(userId));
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
