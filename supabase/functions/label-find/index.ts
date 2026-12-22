// The contract's findLabelDrinks: the drink a photo of a bottle shows, from
// the lines the phone read off it, and checked against the bottle's photo
// when the phone sent it. An optional full scan is stored separately
// with consent. The small photo goes to the model and is kept for a
// bottle no one is sure of: the model then reads the label, and the reading
// is kept with the photo for the drink to be added (label_read), published
// at once as a temporary drink when the reading settles one. The numbers
// the phone's picture model read it into are kept nowhere.
// At /list (addLabelToFitList) the drink it surely shows is added to the
// member's camera list, which is answered whole.
import {
  answerBeforeWork,
  jsonResponse,
  readJsonBody,
  SoolgyulHttpError,
} from "../_shared/http.ts";
import { errorResponse } from "../_shared/errors.ts";
import {
  resolveCallerBySignature,
  type TasteCardAuthContext,
} from "../_shared/auth.ts";
import { keepScanPhoto, type SaveScan } from "../_shared/scan_photo.ts";
import { MODEL as LABEL_MODEL } from "../_shared/label_pick/judge.ts";
import { serviceRoleEnv } from "../_shared/supabase.ts";
import type {
  AddLabelToFitListRequest,
  FindLabelDrinksResponse,
  FitList,
} from "../_shared/contract/api.g.ts";
import { isJsonObject } from "../_shared/json.ts";
import { UUID_PATTERN } from "../_shared/contract.ts";
import {
  fitListAdding,
  type FitListStore,
  SupabaseFitListStore,
} from "../_shared/fit_list/list.ts";
import { SupabaseTasteFitRepository } from "../_shared/taste_fit/repository.ts";
import {
  type FitJudge,
  fitJudgeForUser,
} from "../_shared/taste_fit/service.ts";
import type { PhotoCheck } from "../_shared/label_find/find.ts";
import type { LabelCatalog } from "../_shared/label_find/line_search.ts";
import {
  labelCatalogFromEnv,
  photoCheckFromEnv,
  unfoundLabelFromEnv,
} from "../_shared/label_find/live.ts";
import type { UnfoundLabel } from "../_shared/label_read/service.ts";
import {
  LABEL_REQUEST_MAX_BODY_BYTES,
  labelFindRequestFrom,
} from "../_shared/label_find/request.ts";
import { findLabelDrinks } from "../_shared/label_find/service.ts";

/** What the camera list's work is done with; the live ones by default. */
export type FitListParts = {
  judge: (userId: string) => FitJudge;
  store: FitListStore;
};

function fitListPartsFromEnv(): FitListParts {
  const { url, key } = serviceRoleEnv();
  const fit = new SupabaseTasteFitRepository(url, key);
  return {
    judge: (userId) => fitJudgeForUser(fit, userId),
    store: new SupabaseFitListStore(url, key),
  };
}

function judgmentIdFrom(body: unknown): string {
  const id = body && typeof body === "object"
    ? (body as Partial<AddLabelToFitListRequest>).judgment_id as unknown
    : undefined;
  if (typeof id !== "string" || !UUID_PATTERN.test(id)) {
    throw new SoolgyulHttpError(404, "judgment_not_found");
  }
  return id;
}

export async function handleLabelFindRequest(
  request: Request,
  catalog?: LabelCatalog,
  check?: PhotoCheck | null,
  // The answer is catalog drinks, and every photo waits on this check: the
  // session is told by its signature. The list's own writes check the
  // account in the database.
  resolveAuth: (request: Request) => Promise<TasteCardAuthContext | null> =
    resolveCallerBySignature,
  fitList?: FitListParts,
  unfound?: UnfoundLabel | null,
  saveScan?: SaveScan,
): Promise<Response> {
  const early = answerBeforeWork(request, ["POST"]);
  if (early !== null) return early;
  try {
    const auth = await resolveAuth(request);
    if (auth === null) {
      throw new SoolgyulHttpError(401, "authorization_required");
    }
    const listing = new URL(request.url).pathname.endsWith("/list");
    const body = await readJsonBody(
      request,
      LABEL_REQUEST_MAX_BODY_BYTES,
    );
    const judgmentId = listing ? judgmentIdFrom(body) : null;
    const asked = labelFindRequestFrom(body);
    const started = Date.now();
    if (
      !listing && !asked.lines.length && !asked.photo && isJsonObject(body) &&
      isJsonObject(body.scan_photo)
    ) {
      const source = body.scan_photo.source;
      if (source === "bottle" || source === "menu" || source === "album") {
        await keepScanPhoto(body, auth.user_id, {
          source,
          lines: [],
          cut: false,
          state: "unreadable",
          drinkIds: [],
          model: null,
        }, saveScan);
        return jsonResponse(request, 200, {
          state: "none",
          drinks: [],
          queries: [],
          back_side: false,
        });
      }
    }
    const checker = asked.photo === null
      ? null
      : check === undefined
      ? photoCheckFromEnv()
      : check;
    const reading = {
      source: "bottle" as const,
      lines: asked.lines,
      cut: asked.cut,
      model: checker ? LABEL_MODEL : null,
    };
    let answer: FindLabelDrinksResponse;
    try {
      answer = await findLabelDrinks(
        catalog ?? labelCatalogFromEnv(),
        checker,
        asked,
        unfound === undefined ? unfoundLabelFromEnv() : unfound,
      );
    } catch (error) {
      await keepScanPhoto(body, auth.user_id, {
        ...reading,
        state: "error",
        drinkIds: [],
      }, saveScan);
      throw error;
    }
    await keepScanPhoto(body, auth.user_id, {
      ...reading,
      state: answer.state,
      drinkIds: answer.state === "sure"
        ? answer.drinks.slice(0, 1).map((d) => d.id)
        : [],
    }, saveScan);
    console.log(JSON.stringify({
      event: "label_find",
      lines: asked.lines.length,
      cut: asked.cut,
      photo: asked.photo !== null,
      vector: asked.photoVector !== null,
      state: answer.state,
      drinks: answer.drinks.length,
      ms: Date.now() - started,
    }));
    if (judgmentId === null) return jsonResponse(request, 200, answer);
    const parts = fitList ?? fitListPartsFromEnv();
    // Only a drink the server is sure of joins the list. The find or miss
    // is counted while the list is made.
    const sure = answer.state === "sure" ? answer.drinks[0] ?? null : null;
    const query = answer.queries.join(" ");
    const counted = sure !== null
      ? parts.store.record(auth.user_id, "label_match", sure.id, query)
      : query !== ""
      ? parts.store.record(auth.user_id, "label_miss", null, query)
      : Promise.resolve();
    const [list]: [FitList, void] = await Promise.all([
      fitListAdding(
        parts.judge(auth.user_id),
        parts.store,
        auth.user_id,
        judgmentId,
        "bottle",
        sure === null ? [] : [sure.id],
      ),
      counted,
    ]);
    return jsonResponse(request, 200, list);
  } catch (error) {
    return errorResponse(request, error);
  }
}

if (import.meta.main) {
  Deno.serve((request) => handleLabelFindRequest(request));
}
