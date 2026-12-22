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
import {
  type PhotoDrinkCatalog,
  SupabasePhotoDrinkCatalog,
} from "../_shared/photo_drinks/catalog.ts";
import {
  AnthropicPhotoDrinkModel,
  MODEL as LIST_MODEL,
  type PhotoDrinkModel,
  PhotoDrinkModelUnavailable,
  type PhotoKind,
  type ReadLine,
} from "../_shared/photo_drinks/model.ts";
import { findPhotoDrinks } from "../_shared/photo_drinks/service.ts";
import { findAlbumDrinks } from "../_shared/photo_drinks/album.ts";
import type { PhotoCheck } from "../_shared/label_find/find.ts";
import type { LabelCatalog } from "../_shared/label_find/line_search.ts";
import {
  labelCatalogFromEnv,
  photoCheckFromEnv,
} from "../_shared/label_find/live.ts";
import {
  LABEL_REQUEST_MAX_BODY_BYTES,
  labelFindRequestFrom,
} from "../_shared/label_find/request.ts";
import {
  findLabelDrinks,
  type LabelFindRequest,
} from "../_shared/label_find/service.ts";
import type {
  AddPhotoToFitListRequest,
  FitJudgmentSource,
  FitList,
  LabelFindAnswer,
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

/**
 * The contract's limits on a photo's lines. A long menu reads as 300 lines;
 * a cart screenshot as 40 to 60.
 */
const MAX_LINES = 400;
const MAX_LINE_LENGTH = 200;

function linesFrom(body: unknown): ReadLine[] {
  const lines = body && typeof body === "object"
    ? (body as Partial<AddPhotoToFitListRequest>).lines as unknown
    : undefined;
  if (!Array.isArray(lines) || lines.length === 0 || lines.length > MAX_LINES) {
    throw new SoolgyulHttpError(400, "lines_invalid");
  }
  return lines.map((line) => {
    const { text, left, top } = line && typeof line === "object"
      ? line as Record<string, unknown>
      : {};
    if (
      typeof text !== "string" || text.length > MAX_LINE_LENGTH ||
      !isPlace(left) || !isPlace(top)
    ) {
      throw new SoolgyulHttpError(400, "lines_invalid");
    }
    return { text, left, top };
  });
}

function kindFrom(body: unknown): PhotoKind {
  const kind = body && typeof body === "object"
    ? (body as Partial<AddPhotoToFitListRequest>).kind as unknown
    : undefined;
  if (kind !== "menu" && kind !== "cart") {
    throw new SoolgyulHttpError(400, "kind_invalid");
  }
  return kind;
}

/**
 * How the photo reads as a photo of one bottle, which the app sends with a
 * photo from the album; `null` when it sent none or the reading holds no
 * line. A menu is shot as a menu and has none.
 */
function bottleFrom(body: unknown, kind: PhotoKind): LabelFindRequest | null {
  const bottle = body && typeof body === "object"
    ? (body as Partial<AddPhotoToFitListRequest>).bottle as unknown
    : undefined;
  if (kind !== "cart" || bottle === undefined || bottle === null) return null;
  const read = labelFindRequestFrom(bottle);
  return read.lines.length === 0 ? null : read;
}

function isPlace(value: unknown): value is number {
  return typeof value === "number" && value >= 0 && value <= 1;
}

function catalogFromEnv(): PhotoDrinkCatalog {
  const { url, key } = serviceRoleEnv();
  return new SupabasePhotoDrinkCatalog(url, key);
}

function modelFromEnv(): PhotoDrinkModel {
  const key = Deno.env.get("ANTHROPIC_API_KEY") ?? "";
  if (!key) throw new SoolgyulHttpError(503, "service_configuration_missing");
  return new AnthropicPhotoDrinkModel(key);
}

/** What the list's work is done with; the live ones by default. */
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
    ? (body as Partial<AddPhotoToFitListRequest>).judgment_id as unknown
    : undefined;
  if (typeof id !== "string" || !UUID_PATTERN.test(id)) {
    throw new SoolgyulHttpError(404, "judgment_not_found");
  }
  return id;
}

/** What a bottle is found with; the live ones by default. */
export type LabelFindParts = {
  catalog: LabelCatalog;
  check: PhotoCheck | null;
};

/** The judgment a list of each kind is kept as: a menu's, or a cart's from the album. */
const SOURCE_OF: Record<PhotoKind, FitJudgmentSource> = {
  menu: "menu",
  cart: "album",
};

/**
 * Adds the catalog drinks a photo of a list of them names (a menu shot at a
 * bar, a shopping app's cart) to a signed-in member's list of one judgment,
 * from the lines the phone read off it and what kind of list the member
 * said it is, and answers the list. A photo from the album may be of a
 * bottle instead: with the app's reading of it as one, the bottle is found
 * as the camera finds it ([findAlbumDrinks]). The lines and the bottle's
 * photo go to the model. Only an opted-in full scan is kept separately.
 */
export async function handlePhotoDrinksRequest(
  request: Request,
  catalog?: PhotoDrinkCatalog,
  model?: PhotoDrinkModel,
  // The session is told by its signature; the list's own writes check the
  // account in the database.
  resolveAuth: (request: Request) => Promise<TasteCardAuthContext | null> =
    resolveCallerBySignature,
  fitList?: FitListParts,
  label?: LabelFindParts,
  saveScan?: SaveScan,
): Promise<Response> {
  const early = answerBeforeWork(request, ["POST"]);
  if (early !== null) return early;
  try {
    const auth = await resolveAuth(request);
    if (auth === null) {
      throw new SoolgyulHttpError(401, "authorization_required");
    }
    const body = await readJsonBody(request, LABEL_REQUEST_MAX_BODY_BYTES);
    const judgmentId = judgmentIdFrom(body);
    const lines = linesFrom(body);
    const kind = kindFrom(body);
    const bottle = bottleFrom(body, kind);
    const started = Date.now();
    // What the bottle's label read as, when the photo was found as a bottle.
    let labelAnswer: LabelFindAnswer | null = null;
    const reading = {
      source: SOURCE_OF[kind],
      lines,
      cut: bottle?.cut ?? false,
    };
    let found;
    try {
      found = await findAlbumDrinks(
        lines.length,
        () =>
          findPhotoDrinks(
            catalog ?? catalogFromEnv(),
            model ?? modelFromEnv(),
            lines,
            kind,
          ),
        bottle === null ? null : async () => {
          const parts = label ??
            { catalog: labelCatalogFromEnv(), check: photoCheckFromEnv() };
          labelAnswer = await findLabelDrinks(
            parts.catalog,
            bottle.photo === null ? null : parts.check,
            bottle,
          );
          // Only a drink the server is sure of is shown, as on the camera.
          return labelAnswer.state === "sure"
            ? labelAnswer.drinks[0]?.id ?? null
            : null;
        },
      );
    } catch (error) {
      await keepScanPhoto(body, auth.user_id, {
        ...reading,
        state: "error",
        drinkIds: [],
        model: null,
      }, saveScan);
      if (error instanceof PhotoDrinkModelUnavailable) {
        throw new SoolgyulHttpError(503, "photo_drinks_unavailable");
      }
      throw error;
    }
    await keepScanPhoto(body, auth.user_id, {
      ...reading,
      state: found.drink_ids.length ? "sure" : "none",
      drinkIds: found.drink_ids,
      model: found.way !== "list" && bottle?.photo && label?.check !== null
        ? LABEL_MODEL
        : found.list?.names_a_drink
        ? LIST_MODEL
        : null,
    }, saveScan);
    console.log(JSON.stringify({
      event: "photo_drinks",
      kind,
      way: found.way,
      ms: Date.now() - started,
      lines: lines.length,
      ...found.list,
      drinks: found.drink_ids.length,
    }));
    const parts = fitList ?? fitListPartsFromEnv();
    const [list]: [FitList, void] = await Promise.all([
      fitListAdding(
        parts.judge(auth.user_id),
        parts.store,
        auth.user_id,
        judgmentId,
        SOURCE_OF[kind],
        found.drink_ids,
      ),
      labelCounted(parts.store, auth.user_id, labelAnswer),
    ]);
    return jsonResponse(request, 200, list);
  } catch (error) {
    return errorResponse(request, error);
  }
}

/**
 * Counts the find or the miss of a bottle's label, as the camera's list
 * does; nothing for a photo that was not found as a bottle.
 */
function labelCounted(
  store: FitListStore,
  userId: string,
  answer: LabelFindAnswer | null,
): Promise<void> {
  if (answer === null) return Promise.resolve();
  const sure = answer.state === "sure" ? answer.drinks[0] ?? null : null;
  const query = answer.queries.join(" ");
  if (sure !== null) return store.record(userId, "label_match", sure.id, query);
  return query === ""
    ? Promise.resolve()
    : store.record(userId, "label_miss", null, query);
}

if (import.meta.main) {
  Deno.serve((request) => handlePhotoDrinksRequest(request));
}
