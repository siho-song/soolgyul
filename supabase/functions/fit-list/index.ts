// The signed-in member's list of one camera, menu or album judgment: GET
// answers it as the cards stand now (getMyFitList), POST adds a drink picked
// by name to it (addDrinkToFitList). Photos are added by label-find and
// photo-drinks.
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
import { SupabaseTasteFitRepository } from "../_shared/taste_fit/repository.ts";
import {
  type FitJudge,
  fitJudgeForUser,
} from "../_shared/taste_fit/service.ts";
import {
  fitListAdding,
  fitListHeld,
  type FitListStore,
  SupabaseFitListStore,
} from "../_shared/fit_list/list.ts";
import { serveWithLiveDictionary } from "../_shared/record_reading/dictionary/help_live.ts";
import type {
  AddDrinkToFitListRequest,
  FitJudgmentSource,
  FitList,
} from "../_shared/contract/api.g.ts";

const SOURCES: readonly FitJudgmentSource[] = ["bottle", "menu", "album"];

/** What the list's work is done with; the live ones by default. */
export type FitListParts = {
  judge: (userId: string) => FitJudge;
  store: FitListStore;
};

function partsFromEnv(): FitListParts {
  const { url, key } = serviceRoleEnv();
  const fit = new SupabaseTasteFitRepository(url, key);
  return {
    judge: (userId) => fitJudgeForUser(fit, userId),
    store: new SupabaseFitListStore(url, key),
  };
}

function judgmentIdOf(value: unknown): string {
  if (typeof value !== "string" || !UUID_PATTERN.test(value)) {
    throw new SoolgyulHttpError(404, "judgment_not_found");
  }
  return value;
}

type AddRequest = {
  judgmentId: string;
  source: FitJudgmentSource;
  drinkId: string;
};

function addRequestFrom(body: unknown): AddRequest {
  const fields = (body && typeof body === "object" ? body : {}) as Partial<
    Record<keyof AddDrinkToFitListRequest, unknown>
  >;
  const { judgment_id: judgmentId, source, drink_id: drinkId } = fields;
  if (!SOURCES.includes(source as FitJudgmentSource)) {
    throw new SoolgyulHttpError(400, "judgment_source_invalid");
  }
  if (typeof drinkId !== "string" || !UUID_PATTERN.test(drinkId)) {
    throw new SoolgyulHttpError(400, "drink_ids_invalid");
  }
  return {
    judgmentId: judgmentIdOf(judgmentId),
    source: source as FitJudgmentSource,
    drinkId,
  };
}

export async function handleFitListRequest(
  request: Request,
  parts?: FitListParts,
  resolveAuth: (request: Request) => Promise<TasteCardAuthContext | null> =
    resolveCaller,
): Promise<Response> {
  const early = answerBeforeWork(request, ["GET", "POST"]);
  if (early !== null) return early;
  try {
    const auth = requireSignedIn(await resolveAuth(request));
    const { judge, store } = parts ?? partsFromEnv();
    let list: FitList;
    if (request.method === "GET") {
      const judgmentId = judgmentIdOf(
        new URL(request.url).searchParams.get("judgment_id"),
      );
      list = await fitListHeld(
        judge(auth.user_id),
        store,
        auth.user_id,
        judgmentId,
      );
    } else {
      const asked = addRequestFrom(await readJsonBody(request));
      list = await fitListAdding(
        judge(auth.user_id),
        store,
        auth.user_id,
        asked.judgmentId,
        asked.source,
        [asked.drinkId],
      );
    }
    return jsonResponse(request, 200, list);
  } catch (error) {
    return errorResponse(request, error);
  }
}

if (import.meta.main) {
  serveWithLiveDictionary((request) => handleFitListRequest(request));
}
