// The contract's findLabelDrinks: the drink a photo of a bottle shows, from
// the lines the phone read off it, and checked against the bottle's photo
// when the phone sent it. The photo goes to the model and is kept nowhere.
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
import { serviceRoleEnv } from "../_shared/supabase.ts";
import type {
  AddLabelToFitListRequest,
  FindLabelDrinksRequest,
  FindLabelDrinksResponse,
  FitList,
} from "../_shared/contract/api.g.ts";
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
import { SupabaseLabelCandidateRepository } from "../_shared/label_pick/candidates.ts";
import { AnthropicLabelJudge } from "../_shared/label_pick/judge.ts";
import type { PhotoCheck } from "../_shared/label_find/find.ts";
import type { ReadLine } from "../_shared/label_find/layout.ts";
import type { LabelCatalog } from "../_shared/label_find/line_search.ts";
import { SupabaseLabelCatalog } from "../_shared/label_find/catalog.ts";
import {
  findLabelDrinks,
  type LabelFindRequest,
  photoCheckOf,
} from "../_shared/label_find/service.ts";

/** The contract's limits: a shelf reads as 300 lines at most; a bottle cut out at 640 px is 30–90 kB, base64 a third more. */
const MAX_LINES = 400;
const MAX_LINE_LENGTH = 1000;
const MAX_PHOTO_BASE64_LENGTH = 280 * 1024;
const MAX_BODY_BYTES = 800 * 1024;
/** `/9j/` is how the base64 of every JPEG begins. */
const BASE64_JPEG = /^\/9j\/[A-Za-z0-9+/]+={0,2}$/;

function requestFrom(body: unknown): LabelFindRequest {
  const fields = (body && typeof body === "object" ? body : {}) as Partial<
    Record<keyof FindLabelDrinksRequest, unknown>
  >;
  const { lines, cut, photo } = fields;
  if (
    !Array.isArray(lines) || lines.length > MAX_LINES ||
    typeof cut !== "boolean"
  ) {
    throw new SoolgyulHttpError(400, "lines_invalid");
  }
  if (
    photo !== undefined && photo !== null &&
    (typeof photo !== "string" || photo.length > MAX_PHOTO_BASE64_LENGTH ||
      !BASE64_JPEG.test(photo))
  ) {
    throw new SoolgyulHttpError(400, "photo_invalid");
  }
  return {
    lines: lines.map(lineFrom),
    cut,
    photo: typeof photo === "string" ? photo : null,
  };
}

function lineFrom(line: unknown): ReadLine {
  const { text, left, top, width, height, confidence } =
    (line && typeof line === "object" ? line : {}) as Record<string, unknown>;
  if (
    typeof text !== "string" || text.length > MAX_LINE_LENGTH ||
    !isNumber(left) || !isNumber(top) || !isNumber(width) ||
    !isNumber(height) || !isNumber(confidence) || confidence < 0 ||
    confidence > 1
  ) {
    throw new SoolgyulHttpError(400, "lines_invalid");
  }
  return { text, left, top, width, height, confidence };
}

function isNumber(value: unknown): value is number {
  return typeof value === "number" && Number.isFinite(value);
}

function catalogFromEnv(): LabelCatalog {
  const { url, key } = serviceRoleEnv();
  return new SupabaseLabelCatalog(url, key);
}

/** The model's check; `null` when the function has no key for it, and the label match's answer stands. */
function checkFromEnv(): PhotoCheck | null {
  const key = Deno.env.get("ANTHROPIC_API_KEY") ?? "";
  if (!key) return null;
  const { url, key: serviceKey } = serviceRoleEnv();
  return photoCheckOf(
    new SupabaseLabelCandidateRepository(url, serviceKey),
    new AnthropicLabelJudge(key),
  );
}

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
): Promise<Response> {
  const early = answerBeforeWork(request, ["POST"]);
  if (early !== null) return early;
  try {
    const auth = await resolveAuth(request);
    if (auth === null) {
      throw new SoolgyulHttpError(401, "authorization_required");
    }
    const listing = new URL(request.url).pathname.endsWith("/list");
    const body = await readJsonBody(request, MAX_BODY_BYTES);
    const judgmentId = listing ? judgmentIdFrom(body) : null;
    const asked = requestFrom(body);
    const started = Date.now();
    const answer: FindLabelDrinksResponse = await findLabelDrinks(
      catalog ?? catalogFromEnv(),
      asked.photo === null
        ? null
        : check === undefined
        ? checkFromEnv()
        : check,
      asked,
    );
    console.log(JSON.stringify({
      event: "label_find",
      lines: asked.lines.length,
      cut: asked.cut,
      photo: asked.photo !== null,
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
