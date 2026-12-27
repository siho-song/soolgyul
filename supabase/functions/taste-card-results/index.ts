import {
  answerBeforeWork,
  corsHeaders,
  jsonResponse,
  readJsonBody,
  SoolgyulHttpError,
} from "../_shared/http.ts";
import { errorResponse } from "../_shared/errors.ts";
import {
  anonymousSessionDigest,
  assertVisitorTicket,
} from "../_shared/taste_card/service/conversion_token.ts";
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
  openVisitorTasteCard,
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
  OpenVisitorTasteCardRequest,
  OpenVisitorTasteCardResponse,
  PreviewTasteCardNoteResponse,
  RecordCardHandoffRequest,
  ReviseTasteCardResponse,
} from "../_shared/contract/api.g.ts";

/** The part of a card a path after the function's name asks for: `/answers`, `/note`, `/visitor`, `/handoff`. */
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
 * DELETE removes the record behind it. POST at /visitor reads a visitor's
 * card again by its ticket, which stands in for the sign-in
 * (openVisitorTasteCard). POST at /handoff records a click or a receipt
 * using the same proof, without converting the card.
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
    if (request.method === "POST" && partOf(request) === "handoff") {
      await resolveAuth(request);
      const body = await readJsonBody(request);
      if (!body || typeof body !== "object") {
        throw new SoolgyulHttpError(400, "handoff_invalid");
      }
      const { platform, arrived, displayed = false, ...fields } =
        body as Partial<
          RecordCardHandoffRequest
        >;
      if (
        (platform !== "ios" && platform !== "android") ||
        typeof arrived !== "boolean" || typeof displayed !== "boolean" ||
        (displayed && !arrived)
      ) {
        throw new SoolgyulHttpError(400, "handoff_invalid");
      }
      const ticket = visitorTicketFrom(fields);
      await assertVisitorTicket(resolved.token_signer, {
        resultId: ticket.result_id,
        sessionId: ticket.anonymous_session_id,
        ticket: ticket.conversion_token,
      });
      await resolved.repository.recordHandoff(
        await anonymousSessionDigest(ticket.anonymous_session_id),
        ticket.result_id,
        platform,
        arrived,
        displayed,
      );
      return new Response(null, { status: 204, headers: corsHeaders(request) });
    }
    if (request.method === "POST" && partOf(request) === "visitor") {
      // A visitor presents the project's key, not a session.
      await resolveAuth(request);
      const opened: OpenVisitorTasteCardResponse = await openVisitorTasteCard(
        resolved,
        visitorTicketFrom(await readJsonBody(request)),
      );
      return jsonResponse(request, 200, opened);
    }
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

function visitorTicketFrom(body: unknown): OpenVisitorTasteCardRequest {
  const fields = (body && typeof body === "object" ? body : {}) as Partial<
    Record<keyof OpenVisitorTasteCardRequest, unknown>
  >;
  const text = (value: unknown, max: number): value is string =>
    typeof value === "string" && value.trim() !== "" && value.length <= max;
  if (
    typeof fields.result_id !== "string" ||
    !UUID_PATTERN.test(fields.result_id) ||
    !text(fields.anonymous_session_id, 512) ||
    !text(fields.conversion_token, 4096) ||
    Object.keys(fields).some((key) =>
      !["result_id", "anonymous_session_id", "conversion_token"].includes(key)
    )
  ) {
    throw new SoolgyulHttpError(400, "visitor_card_request_invalid");
  }
  return {
    result_id: fields.result_id,
    anonymous_session_id: fields.anonymous_session_id,
    conversion_token: fields.conversion_token,
  };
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
