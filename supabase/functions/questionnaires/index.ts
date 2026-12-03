// The questionnaire of one drink (contract getQuestionnaire): POST
// { drink_id } answers the aromas, gauges and look a record of that drink
// asks. A visitor and a member are asked alike.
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
import type { GetQuestionnaireRequest } from "../_shared/contract/api.g.ts";

/** A published bottle's category key and kind; null for none. */
export type DrinkKindReader = (
  drinkId: string,
) => Promise<{ category_key: unknown; style_key: unknown } | null>;

function kindReaderFromEnv(): DrinkKindReader {
  const { url, key } = serviceRoleEnv();
  const rest = serviceRest(url, key);
  return async (drinkId) => {
    const item = (await readPublishedBottles(rest, [drinkId])).get(drinkId)
      ?.item;
    if (!item) return null;
    const category = item.category as { category_key?: unknown } | null;
    return { category_key: category?.category_key, style_key: item.style_key };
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
  readKind?: DrinkKindReader,
  resolveAuth: (request: Request) => Promise<TasteCardAuthContext | null> =
    resolveCallerBySignature,
): Promise<Response> {
  const early = answerBeforeWork(request, ["POST"]);
  if (early !== null) return early;
  try {
    await resolveAuth(request);
    const { drink_id } = requestFrom(await readJsonBody(request));
    const drink = await (readKind ?? kindReaderFromEnv())(drink_id);
    // A drink the catalog does not serve, or of a category no
    // questionnaire knows, cannot be asked about.
    const place = drink && questionPlace(drink.category_key, drink.style_key);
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
