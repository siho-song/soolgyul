// Keeps a camera or album list on the signed-in member's 최근 스캔한 술 (the
// contract's keepMyFitJudgment): of the drinks found, those the fit check,
// judged here, shows.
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
  type FitJudgmentsRepository,
  keepFitJudgmentForUser,
  SupabaseFitJudgmentsRepository,
} from "../_shared/taste_fit/keep_judgment.ts";
import { serveWithKindSpreads } from "../_shared/record_reading/facts/kind_spreads_live.ts";
import type {
  FitJudgmentSource,
  KeepMyFitJudgmentRequest,
  KeepMyFitJudgmentResponse,
} from "../_shared/contract/api.g.ts";

/** The contract's limit on a judgment's list. */
const MAX_DRINKS = 400;
const SOURCES: readonly FitJudgmentSource[] = ["bottle", "menu", "album"];

type KeepRequest = {
  source: FitJudgmentSource;
  drinkIds: string[];
  judgmentId: string | null;
};

function keepRequestFrom(body: unknown): KeepRequest {
  const fields = (body && typeof body === "object" ? body : {}) as Partial<
    Record<keyof KeepMyFitJudgmentRequest, unknown>
  >;
  const { source, drink_ids: ids, judgment_id: judgmentId } = fields;
  if (!SOURCES.includes(source as FitJudgmentSource)) {
    throw new SoolgyulHttpError(400, "judgment_source_invalid");
  }
  if (
    !Array.isArray(ids) || ids.length === 0 || ids.length > MAX_DRINKS ||
    !ids.every((id) => typeof id === "string" && UUID_PATTERN.test(id))
  ) {
    throw new SoolgyulHttpError(400, "drink_ids_invalid");
  }
  if (
    judgmentId !== undefined && judgmentId !== null &&
    (typeof judgmentId !== "string" || !UUID_PATTERN.test(judgmentId))
  ) {
    throw new SoolgyulHttpError(404, "judgment_not_found");
  }
  return {
    source: source as FitJudgmentSource,
    drinkIds: [...new Set(ids as string[])],
    judgmentId: typeof judgmentId === "string" ? judgmentId : null,
  };
}

type Repositories = {
  fit: TasteFitRepository;
  judgments: FitJudgmentsRepository;
};

function repositoriesFromEnv(): Repositories {
  const { url, key } = serviceRoleEnv();
  return {
    fit: new SupabaseTasteFitRepository(url, key),
    judgments: new SupabaseFitJudgmentsRepository(url, key),
  };
}

export async function handleKeepFitJudgmentRequest(
  request: Request,
  repositories?: Repositories,
  resolveAuth: (request: Request) => Promise<TasteCardAuthContext | null> =
    resolveCaller,
): Promise<Response> {
  const early = answerBeforeWork(request, ["POST"]);
  if (early !== null) return early;
  try {
    const auth = requireSignedIn(await resolveAuth(request));
    const asked = keepRequestFrom(await readJsonBody(request));
    const { fit, judgments } = repositories ?? repositoriesFromEnv();
    const kept: KeepMyFitJudgmentResponse = await keepFitJudgmentForUser(
      fit,
      judgments,
      auth.user_id,
      asked.source,
      asked.drinkIds,
      asked.judgmentId,
    );
    return jsonResponse(request, 200, kept);
  } catch (error) {
    return errorResponse(request, error);
  }
}

if (import.meta.main) {
  serveWithKindSpreads((request) => handleKeepFitJudgmentRequest(request));
}
