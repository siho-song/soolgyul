// The label camera's one question to the server: which drink the lines read
// off a bottle name, checked against the bottle's photo when the phone sent
// it. With the photo as the phone's picture model read it, the drinks whose
// catalog photo looks like the bottle are checked too.
import { SoolgyulHttpError } from "../http.ts";
import type { LabelFindAnswer } from "../contract/api.g.ts";
import type { LabelCandidateRepository } from "../label_pick/candidates.ts";
import type { LabelJudge } from "../label_pick/judge.ts";
import { pickDrinkOfLabel } from "../label_pick/service.ts";
import {
  checkedByPhoto,
  findLabelDrink,
  labelFindAnswer,
  type PhotoCheck,
} from "./find.ts";
import type { ReadLine } from "./layout.ts";
import { type LabelCatalog, LabelSearchFailed } from "./line_search.ts";
import { alikeDrinks, type PhotoVector } from "./photo_alike.ts";
import type { UnfoundLabel } from "../label_read/service.ts";

export type LabelFindRequest = {
  lines: ReadLine[];
  /** The lines are of one bottle cut out of a photo of several. */
  cut: boolean;
  /** The bottle as a base64 JPEG, for the model's check; `null` without. */
  photo: string | null;
  /** That photo as the phone's picture model read it; `null` without. */
  photoVector: PhotoVector | null;
};

/**
 * The drink the label of [request] shows. Without a photo, or without a
 * [check] to put it to, the label match's answer stands; with them, the
 * model's check decides it, among the label match's drinks and the drinks
 * that look like the bottle. A front label no one is sure of goes to
 * [unfound], whose drink, when it settles one, is the answer.
 */
export async function findLabelDrinks(
  catalog: LabelCatalog,
  check: PhotoCheck | null,
  request: LabelFindRequest,
  unfound: UnfoundLabel | null = null,
): Promise<LabelFindAnswer> {
  const checked = request.photo !== null && check !== null;
  // The catalog's photos are compared while the label is searched.
  const alike = checked && request.photoVector !== null
    ? alikeDrinks(catalog, request.photoVector)
    : null;
  let found;
  try {
    found = await findLabelDrink(catalog, request.lines, request.cut);
  } catch (error) {
    if (error instanceof LabelSearchFailed) {
      console.error(JSON.stringify({
        event: "label_find_search_failed",
        reason: error.message,
      }));
      throw new SoolgyulHttpError(503, "label_search_unavailable");
    }
    throw error;
  }
  if (request.photo !== null && check !== null) {
    found = await checkedByPhoto(
      found,
      request.photo,
      check,
      alike === null ? [] : await alike,
    );
  }
  const answer = labelFindAnswer(found);
  if (
    answer.state === "sure" || answer.back_side || request.photo === null ||
    check === null || unfound === null
  ) return answer;
  const drink = await unfound(
    request.photo,
    request.lines.map((line) => line.text),
  )
    .catch(() => null);
  return drink === null
    ? answer
    : { ...answer, state: "sure", drinks: [drink] };
}

/**
 * How long the photo check may take before the label match's answer stands.
 * The model mostly answers in two seconds, and in five to eight when it also
 * looks at the catalog's photo, at times in more.
 */
const CHECK_WAIT_MS = 12_000;

/** The photo check by the label judge: the model reads the label, and the catalog's photo settles a guess. */
export function photoCheckOf(
  repository: LabelCandidateRepository,
  judge: LabelJudge,
  waitMs = CHECK_WAIT_MS,
): PhotoCheck {
  return async (photo, candidateIds, labelSure) => {
    const started = Date.now();
    let timer: ReturnType<typeof setTimeout> | undefined;
    const late = new Promise<never>((_, reject) => {
      timer = setTimeout(() => reject(new Error("label_pick_late")), waitMs);
    });
    try {
      const { drink_id, trace } = await Promise.race([
        pickDrinkOfLabel(repository, judge, {
          photo,
          candidateIds,
          labelSure,
        }),
        late,
      ]);
      console.log(JSON.stringify({
        event: "label_pick",
        shown: drink_id,
        ms: Date.now() - started,
        ...trace,
      }));
      return drink_id;
    } finally {
      clearTimeout(timer);
    }
  };
}
