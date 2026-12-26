import type {
  Drink,
  FitListRow,
  VisitorSearchState,
} from "../contract/api.g.ts";
import { UUID_PATTERN } from "../contract.ts";
import { callRpc, type ServiceRest } from "../database/service_rest.ts";
import { SoolgyulHttpError } from "../http.ts";
import { fitJudgeForVisitor } from "./service.ts";
import type { VisitorRankingDependencies } from "./visitor_ranking.ts";

export interface VisitorSearchStore {
  update(
    resultId: string,
    action: string,
    withSearch: boolean,
    row?: FitListRow,
  ): Promise<VisitorSearchState | null>;
  drink(id: string): Promise<Drink | undefined>;
}

export class SupabaseVisitorSearchStore implements VisitorSearchStore {
  constructor(private rest: ServiceRest) {}
  update(
    resultId: string,
    action: string,
    withSearch: boolean,
    row?: FitListRow,
  ) {
    return callRpc<VisitorSearchState | null>(
      this.rest,
      "soolgyul_visitor_search",
      {
        p_result: resultId,
        p_action: action,
        p_with_search: withSearch,
        p_fit: row ?? null,
      },
    );
  }
  async drink(id: string) {
    const drinks = await callRpc<Drink[]>(
      this.rest,
      "soolgyul_catalog_drinks",
      { p_ids: [id] },
    );
    return drinks[0];
  }
}

// Called only after the card and session have passed the visitor ticket check.
// Neither the category nor the saved fit is supplied by the browser.
export async function visitorSearch(
  dependencies: VisitorRankingDependencies,
  search: VisitorSearchStore,
  resultId: string,
  body: unknown,
): Promise<VisitorSearchState> {
  const { action, with_search, drink_id } = body as Record<string, unknown>;
  if (
    typeof with_search !== "boolean" || typeof action !== "string" ||
    !["expose", "open", "judge", "repeat", "repeat_click"].includes(action) ||
    (action === "judge"
      ? typeof drink_id !== "string" || !UUID_PATTERN.test(drink_id)
      : drink_id != null)
  ) {
    throw new SoolgyulHttpError(400, "visitor_search_invalid");
  }
  async function update(event: string, row?: FitListRow) {
    const state = await search.update(
      resultId,
      event,
      with_search as boolean,
      row,
    );
    if (!state) throw new SoolgyulHttpError(403, "visitor_search_unavailable");
    return state;
  }
  if (action !== "judge") return await update(action);
  const prior = await update("open");
  if (prior.rows.length) return prior;
  const [card, drink] = await Promise.all([
    dependencies.store.cardRecord(resultId),
    search.drink(drink_id as string),
  ]);
  if (!card || !drink || drink.category_key !== card.kind) {
    throw new SoolgyulHttpError(400, "visitor_drink_invalid");
  }
  const judge = fitJudgeForVisitor(dependencies.fit, [card.record]);
  const answer = await judge([drink.id]);
  const verdict = answer.verdicts.find((v) => v.drink_id === drink.id);
  if (!verdict) throw new SoolgyulHttpError(422, "visitor_fit_unavailable");
  return await update("judge", { drink, verdict });
}
