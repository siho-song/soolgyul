// What the phone read off a photo of a bottle, as a request carries it: the
// camera's own request, and the part of an album photo's that says how it
// reads as a bottle's.
import { SCAN_PHOTO_MAX_BASE64 } from "../scan_photo.ts";
import { SoolgyulHttpError } from "../http.ts";
import type { ReadLine } from "./layout.ts";
import { photoVectorFrom } from "./photo_alike.ts";
import type { LabelFindRequest } from "./service.ts";

/** The contract's limits: a shelf reads as 300 lines at most; a bottle cut out at 640 px is 30–90 kB, base64 a third more. */
const MAX_LINES = 400;
const MAX_LINE_LENGTH = 1000;
const MAX_PHOTO_BASE64_LENGTH = 280 * 1024;
/** Recognition data plus the optional full JPEG and its JSON fields. */
export const LABEL_REQUEST_MAX_BODY_BYTES = 800 * 1024 + SCAN_PHOTO_MAX_BASE64 +
  1024;
/** `/9j/` is how the base64 of every JPEG begins. */
const BASE64_JPEG = /^\/9j\/[A-Za-z0-9+/]+={0,2}$/;

/** The label read in [fields] (`lines`, `cut`, `photo`, `photo_vector`); throws what the camera's request is refused with. */
export function labelFindRequestFrom(fields: unknown): LabelFindRequest {
  const { lines, cut, photo, photo_vector } =
    (fields && typeof fields === "object" ? fields : {}) as Record<
      string,
      unknown
    >;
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
    photoVector: photoVectorFrom(photo_vector),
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
