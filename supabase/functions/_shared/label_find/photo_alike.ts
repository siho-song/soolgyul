// The label find's second way to a bottle: how it looks. The phone reads
// the bottle's photo into 768 numbers with a picture model, the catalog
// photos read nearest are found here, and their drinks stand among the
// label match's for the model's check. A name the phone cannot read
// (script, kanji, no letters at all) is found this way.
import type { Drink } from "../contract/api.g.ts";
import { SoolgyulHttpError } from "../http.ts";
import type { LabelCatalog } from "./line_search.ts";

/** A bottle's photo as a picture model read it. */
export type PhotoVector = {
  /** The picture model's name; photos compare only when read by one model. */
  model: string;
  values: Float32Array;
};

/** The picture model the catalog's photos are read with (SigLIP 2 base, patch 16, 224 px). */
export const CATALOG_PHOTO_MODEL = "siglip2-base-patch16-224";
export const PHOTO_VECTOR_NUMBERS = 768;
/** The numbers as the phone sends them: four bytes each, low byte first, base64. */
const VALUES_BASE64_LENGTH = PHOTO_VECTOR_NUMBERS * 4 / 3 * 4;
const BASE64 = /^[A-Za-z0-9+/]+$/;
const MODEL_NAME = /^[a-z0-9][a-z0-9._-]{0,63}$/;

/**
 * The contract's `photo_vector`; `null` when the phone sent none. Throws
 * what a malformed one is refused with.
 */
export function photoVectorFrom(value: unknown): PhotoVector | null {
  if (value === undefined || value === null) return null;
  const { model, values } = (typeof value === "object" ? value : {}) as Record<
    string,
    unknown
  >;
  if (
    typeof model !== "string" || !MODEL_NAME.test(model) ||
    typeof values !== "string" || values.length !== VALUES_BASE64_LENGTH ||
    !BASE64.test(values)
  ) {
    throw new SoolgyulHttpError(400, "photo_vector_invalid");
  }
  const bytes = Uint8Array.from(atob(values), (letter) => letter.charCodeAt(0));
  const view = new DataView(bytes.buffer);
  const numbers = new Float32Array(PHOTO_VECTOR_NUMBERS);
  for (let n = 0; n < PHOTO_VECTOR_NUMBERS; n++) {
    numbers[n] = view.getFloat32(n * 4, true);
    if (!Number.isFinite(numbers[n])) {
      throw new SoolgyulHttpError(400, "photo_vector_invalid");
    }
  }
  return { model, values: numbers };
}

/** The most drinks the picture search answers. */
export const ALIKE_MOST = 20;
/**
 * How long the picture search may take before the label match goes on
 * without it. It compares every catalog photo in tens of milliseconds.
 */
const ALIKE_WAIT_MS = 2_000;

/**
 * The drinks whose catalog photo looks most like the bottle read as
 * [vector], nearest first; none when the phone's picture model is not the
 * catalog's, or the search fails or is late. Never throws: the label match
 * stands without it.
 */
export async function alikeDrinks(
  catalog: LabelCatalog,
  vector: PhotoVector,
  waitMs = ALIKE_WAIT_MS,
): Promise<Drink[]> {
  if (vector.model !== CATALOG_PHOTO_MODEL) return [];
  let timer: ReturnType<typeof setTimeout> | undefined;
  const late = new Promise<never>((_, reject) => {
    timer = setTimeout(() => reject(new Error("photo_search_late")), waitMs);
  });
  const search = catalog.byPhotoVector(vector, ALIKE_MOST);
  // Not awaited when it comes after the wait.
  search.catch(() => {});
  try {
    return await Promise.race([search, late]);
  } catch (error) {
    console.error(JSON.stringify({
      event: "label_find_photo_search_failed",
      reason: error instanceof Error ? error.message : String(error),
    }));
    return [];
  } finally {
    clearTimeout(timer);
  }
}

/**
 * How much a place counts in [oneOrder]: a drink scores 1 / (5 + its place)
 * in each order it stands in. With 5 the right drink stood first and among
 * the first ten most often on the test photos (against 20 and 60).
 */
const PLACES_AHEAD = 5;

/**
 * The label match's drinks ([byLabel]) and the picture search's ([byPhoto]),
 * each likeliest first, as one order: a drink both name goes ahead of a
 * drink one names at the same place. Between equals the label match's
 * drink goes first.
 */
export function oneOrder(
  byLabel: readonly string[],
  byPhoto: readonly string[],
): string[] {
  const scores = new Map<string, number>();
  for (const order of [byLabel, byPhoto]) {
    order.forEach((id, place) => {
      scores.set(id, (scores.get(id) ?? 0) + 1 / (PLACES_AHEAD + place + 1));
    });
  }
  // A stable sort: equals stay as they were put in, the label match's first.
  return [...scores].sort((a, b) => b[1] - a[1]).map(([id]) => id);
}
