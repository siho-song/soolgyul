import {
  answerBeforeWork,
  jsonResponse,
  readJsonBody,
  SoolgyulHttpError,
} from "../_shared/http.ts";
import { errorResponse } from "../_shared/errors.ts";
import { UUID_PATTERN } from "../_shared/contract.ts";
import {
  requireSignedIn,
  resolveCaller,
  type TasteCardAuthContext,
} from "../_shared/auth.ts";
import {
  deleteOwnedTasteCardRecord,
  getOwnedTasteCardAnswers,
  getOwnedTasteCardResult,
  previewOwnedTasteCardNote,
  reviseOwnedTasteCard,
  type TasteCardOrchestratorDependencies,
} from "../_shared/taste_card/service/orchestrator.ts";
import { parseReviseTasteCardRequest } from "../_shared/taste_card/service/serialization.ts";
import { tasteCardDependenciesFromEnv } from "../_shared/taste_card/service/dependencies.ts";
import { serveWithLiveDictionary } from "../_shared/record_reading/dictionary/help_live.ts";
import type {
  DeleteTasteCardResponse,
  GetTasteCardAnswersResponse,
  GetTasteCardQuery,
  GetTasteCardResponse,
  PreviewTasteCardNoteResponse,
  ReviseTasteCardResponse,
} from "../_shared/contract/api.g.ts";

/** The part of a card a path after the function's name asks for: `/answers`, `/note`. */
function partOf(request: Request): string | null {
  const { pathname } = new URL(request.url);
  return pathname.match(/\/taste-card-results\/([^/]+)\/?$/)?.[1] ?? null;
}

/**
 * One of the member's saved cards (contract getTasteCard, reviseTasteCard,
 * deleteTasteCard, getTasteCardAnswers, previewTasteCardNote), by
 * `?result_id=`: GET reads it, or at /answers what its record was answered
 * with; POST at /note gives the note it would have from the answers the
 * member corrected, storing nothing; PATCH writes it again from them;
 * DELETE removes the record behind it.
 */
export async function handleTasteCardResultRequest(
  request: Request,
  dependencies?: TasteCardOrchestratorDependencies,
  resolveAuth: (request: Request) => Promise<TasteCardAuthContext | null> =
    resolveCaller,
): Promise<Response> {
  const early = answerBeforeWork(request, [
    "GET",
    "POST",
    "PATCH",
    "DELETE",
  ]);
  if (early !== null) return early;
  try {
    const resolved = dependencies ?? tasteCardDependenciesFromEnv();
    const auth = requireSignedIn(await resolveAuth(request));
    const query: GetTasteCardQuery = { result_id: resultIdOf(request) };
    const resultId = query.result_id;
    const route = `${request.method} ${partOf(request) ?? ""}`.trim();
    const corrected = async () =>
      parseReviseTasteCardRequest(await readJsonBody(request));
    let body:
      | GetTasteCardResponse
      | GetTasteCardAnswersResponse
      | PreviewTasteCardNoteResponse
      | ReviseTasteCardResponse
      | DeleteTasteCardResponse;
    switch (route) {
      case "GET":
        body = await getOwnedTasteCardResult(resolved, resultId, auth);
        break;
      case "GET answers":
        body = await getOwnedTasteCardAnswers(resolved, resultId, auth);
        break;
      case "POST note":
        body = await previewOwnedTasteCardNote(
          resolved,
          resultId,
          await corrected(),
          auth,
        );
        break;
      case "PATCH":
        body = await reviseOwnedTasteCard(
          resolved,
          resultId,
          await corrected(),
          auth,
        );
        break;
      case "DELETE":
        body = await deleteOwnedTasteCardRecord(resolved, resultId, auth);
        break;
      default:
        throw new SoolgyulHttpError(400, "part_invalid");
    }
    return jsonResponse(request, 200, body);
  } catch (error) {
    return errorResponse(request, error);
  }
}

function resultIdOf(request: Request): string {
  const resultId = new URL(request.url).searchParams.get("result_id");
  if (resultId === null || !UUID_PATTERN.test(resultId)) {
    throw new SoolgyulHttpError(400, "result_id_invalid");
  }
  return resultId;
}

if (import.meta.main) {
  serveWithLiveDictionary((request) => handleTasteCardResultRequest(request));
}
