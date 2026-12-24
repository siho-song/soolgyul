// The questionnaire of one drink (contract getQuestionnaire): POST
// { drink_id } answers the aromas, gauges and look a record of that drink
// asks. POST /facts with the same body answers who makes the drink and its
// grapes (contract getDrinkFacts), to tell the bottle by before it is
// recorded. A visitor and a member are answered alike.
import {
  answerBeforeWork,
  jsonResponse,
  readJsonBody,
  SoolgyulHttpError,
} from "../_shared/http.ts";
import { errorResponse } from "../_shared/errors.ts";
import { UUID_PATTERN } from "../_shared/contract.ts";
import {
  resolveCallerBySignature,
  type TasteCardAuthContext,
} from "../_shared/auth.ts";
import { serviceRoleEnv } from "../_shared/supabase.ts";
import { serviceRest } from "../_shared/database/service_rest.ts";
import { readPublishedBottles } from "../_shared/database/bottles.ts";
import {
  questionnaireFor,
  questionPlace,
} from "../_shared/taste_card/questions/questionnaire.ts";
import { catalogProduct } from "../_shared/record_reading/record/record_builder.ts";
import { productFacts } from "../_shared/taste_fit/facts.ts";
import type {
  DrinkFacts,
  GetQuestionnaireRequest,
} from "../_shared/contract/api.g.ts";

/** A published bottle's catalog row with its category and producer; null for none. */
export type DrinkReader = (
  drinkId: string,
) => Promise<Record<string, unknown> | null>;

function drinkReaderFromEnv(): DrinkReader {
  const { url, key } = serviceRoleEnv();
  const rest = serviceRest(url, key);
  return async (drinkId) =>
    (await readPublishedBottles(rest, [drinkId])).get(drinkId)?.item ?? null;
}

function factsOf(item: Record<string, unknown>): DrinkFacts {
  const facts = productFacts(catalogProduct(item, null));
  return {
    producer: facts.find((fact) => fact.kind === "producer")?.label ?? null,
    grapes: facts.filter((fact) => fact.kind === "grape")
      .map((fact) => fact.label),
  };
}

function requestFrom(body: unknown): GetQuestionnaireRequest {
  const drinkId = body && typeof body === "object"
    ? (body as Record<string, unknown>).drink_id
    : undefined;
  if (typeof drinkId !== "string" || !UUID_PATTERN.test(drinkId)) {
    throw new SoolgyulHttpError(400, "drink_id_invalid");
  }
  return { drink_id: drinkId };
}

export async function handleQuestionnaireRequest(
  request: Request,
  readDrink?: DrinkReader,
  resolveAuth: (request: Request) => Promise<TasteCardAuthContext | null> =
    resolveCallerBySignature,
): Promise<Response> {
  const early = answerBeforeWork(request, ["POST"]);
  if (early !== null) return early;
  try {
    await resolveAuth(request);
    const { drink_id } = requestFrom(await readJsonBody(request));
    const item = await (readDrink ?? drinkReaderFromEnv())(drink_id);
    if (item && new URL(request.url).pathname.endsWith("/facts")) {
      return jsonResponse(request, 200, factsOf(item));
    }
    // A drink the catalog does not serve, or of a category no
    // questionnaire knows, cannot be asked about.
    const category = item?.category as { category_key?: unknown } | null;
    const place = item && questionPlace(category?.category_key, item.style_key);
    if (!place) throw new SoolgyulHttpError(404, "catalog_item_not_found");
    return jsonResponse(
      request,
      200,
      questionnaireFor(drink_id, place.category, place.kind),
    );
  } catch (error) {
    return errorResponse(request, error);
  }
}

if (import.meta.main) {
  Deno.serve((request) => handleQuestionnaireRequest(request));
}
