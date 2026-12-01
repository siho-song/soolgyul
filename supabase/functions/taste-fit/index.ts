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
import { serviceRoleEnv } from "../_shared/supabase.ts";
import {
  SupabaseTasteFitRepository,
  type TasteFitRepository,
} from "../_shared/taste_fit/repository.ts";
import {
  fitOfBottlesForUser,
  TASTE_FIT_MAX_PRODUCTS,
} from "../_shared/taste_fit/service.ts";
import { serveWithKindSpreads } from "../_shared/record_reading/facts/kind_spreads_live.ts";
import type {
  JudgeTasteFitRequest,
  JudgeTasteFitResponse,
} from "../_shared/contract/api.g.ts";

function drinkIdsFrom(body: unknown): string[] {
  const ids = body && typeof body === "object"
    ? (body as Partial<JudgeTasteFitRequest>).drink_ids
    : undefined;
  if (
    !Array.isArray(ids) || ids.length === 0 ||
    ids.length > TASTE_FIT_MAX_PRODUCTS ||
    !ids.every((id) => typeof id === "string" && UUID_PATTERN.test(id))
  ) {
    throw new SoolgyulHttpError(400, "drink_ids_invalid");
  }
  return [...new Set(ids)];
}

function repositoryFromEnv(): TasteFitRepository {
  const { url, key } = serviceRoleEnv();
  return new SupabaseTasteFitRepository(url, key);
}

export async function handleTasteFitRequest(
  request: Request,
  repository?: TasteFitRepository,
  resolveAuth: (request: Request) => Promise<TasteCardAuthContext | null> =
    resolveCaller,
): Promise<Response> {
  const early = answerBeforeWork(request, ["POST"]);
  if (early !== null) return early;
  try {
    const auth = requireSignedIn(await resolveAuth(request));
    const drinkIds = drinkIdsFrom(await readJsonBody(request));
    const result: JudgeTasteFitResponse = await fitOfBottlesForUser(
      repository ?? repositoryFromEnv(),
      auth.user_id,
      drinkIds,
    );
    return jsonResponse(request, 200, result);
  } catch (error) {
    return errorResponse(request, error);
  }
}

if (import.meta.main) {
  serveWithKindSpreads((request) => handleTasteFitRequest(request));
}
