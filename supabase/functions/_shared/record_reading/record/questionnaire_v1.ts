/**
 * The first questionnaire (sensory-questionnaire-v1, records up to
 * 2026-11-16), read into the record the engine takes today, so a record
 * answered under it still counts for the fit.
 *
 * It asked whether a taste or a mouthfeel was liked or minded, not its
 * step. A word that names a side is read as that side's step (은은하게 2,
 * 또렷하게 4, 너무 강해서 4, 더 느껴졌으면 2, 가벼웠어요 2, 묵직했어요 4,
 * 향이나 맛이 기분 좋게 이어졌어요 4, 너무 빨리 사라졌어요 2). An answer
 * without one is kept without a step ([SensoryGauge.stepless]): only the
 * bottle's own number places it, and on a bottle without one it says
 * nothing. Nothing is guessed.
 *
 * 쓴맛, 매끄러움, 열감 and the finishes other than its length have no gauge
 * today and are not read; 적당했어요 liked nothing and minded nothing.
 */
import { isAroma } from "../dictionary/aromas.ts";
import { GAUGE_AXES, type GaugeAxis } from "../facts/facts.ts";
import { gaugeSheet, type QuestionnaireAnswerInput } from "./questionnaire.ts";
import type {
  SensoryAroma,
  SensoryGauge,
  SensoryProduct,
  SensoryRecord,
  SensoryScore,
} from "./sensory_record.ts";

export const SENSORY_QUESTIONNAIRE_V1 = "sensory-questionnaire-v1";

type Reaction = "liked" | "burden";

const REACTIONS: Readonly<Record<string, Reaction>> = {
  liked: "liked",
  disliked: "burden",
};

const REVISIT_INTENTS: Readonly<
  Record<string, SensoryRecord["revisit"]["intent"]>
> = {
  wantAgain: "want_again",
  wouldAcceptAgain: "would_accept_again",
  doNotWantAgain: "do_not_want_again",
  unsure: "unknown",
  unknown: "unknown",
};

const TASTE_AXES: Readonly<Record<string, GaugeAxis>> = {
  sweetness: "sweetness",
  acidity: "acidity",
};

/** The step a taste's reason names, by its side. */
const REASON_STEPS: Readonly<Record<string, SensoryScore>> = {
  "liked:gentle": 2,
  "liked:pronounced": 4,
  "disliked:too_weak": 2,
  "disliked:too_strong": 4,
};

/** A mouthfeel's gauge, and the step its word names, if it names one. */
const MOUTHFEELS: Readonly<
  Record<string, { axis: GaugeAxis; level: SensoryScore | null }>
> = {
  light: { axis: "body", level: 2 },
  heavy: { axis: "body", level: 4 },
  drying: { axis: "tannin", level: null },
  bubbles: { axis: "sparkling", level: null },
};

/** The finishes that say how long it lasted. */
const FINISHES: Readonly<
  Record<string, { reaction: Reaction; level: SensoryScore }>
> = {
  pleasantLength: { reaction: "liked", level: 4 },
  tooShort: { reaction: "burden", level: 2 },
};

/** The record of a v1 [answers] about [product], as buildSensoryRecord makes a v2 one. */
export function buildV1SensoryRecord(
  recordRef: string,
  answers: readonly QuestionnaireAnswerInput[],
  product: SensoryProduct,
): SensoryRecord {
  const keys = answers.flatMap((answer) => answer.selected_option_keys);
  const sheet = gaugeSheet(product.category, product.styleKey);
  const asked = new Set(
    [...sheet.palate, ...sheet.finish].map((row) => row.axis),
  );
  let revisit: SensoryRecord["revisit"] = { intent: null, answerRefs: [] };
  const gauges: SensoryGauge[] = [];
  const aromas: SensoryAroma[] = [];
  const gauge = (
    axis: GaugeAxis,
    level: SensoryScore | null,
    reaction: Reaction,
    answerRef: string,
  ) => {
    if (!asked.has(axis) || gauges.some((g) => g.axis === axis)) return;
    gauges.push({
      axis,
      level: level ?? 3,
      reaction,
      answerRef,
      ...(level === null ? { stepless: true as const } : {}),
    });
  };
  for (const key of keys) {
    const [kind, section, subject, side] = key.split(":");
    if (kind === "revisit" && section in REVISIT_INTENTS) {
      revisit = { intent: REVISIT_INTENTS[section], answerRefs: [key] };
      continue;
    }
    if (kind === "finish" && section in FINISHES) {
      const { reaction, level } = FINISHES[section];
      gauge("finish_length", level, reaction, key);
      continue;
    }
    if (kind !== "reaction" || !(side in REACTIONS)) continue;
    const reaction = REACTIONS[side];
    if (section === "aroma" && isAroma(subject)) {
      aromas.push({ key: subject, reaction, answerRef: key });
    } else if (section === "taste" && subject in TASTE_AXES) {
      const reason = keys.find((other) =>
        other.startsWith(`reason:taste:${subject}:${side}:`)
      );
      const step = reason
        ? REASON_STEPS[`${side}:${reason.split(":")[4]}`]
        : undefined;
      gauge(TASTE_AXES[subject], step ?? null, reaction, key);
    } else if (section === "mouthfeel" && subject in MOUTHFEELS) {
      const { axis, level } = MOUTHFEELS[subject];
      gauge(axis, level, reaction, key);
    }
  }
  return {
    recordRef,
    explicitLikes: true,
    product,
    revisit,
    gauges: gauges.sort((a, b) =>
      GAUGE_AXES.indexOf(a.axis) - GAUGE_AXES.indexOf(b.axis)
    ),
    aromas: aromas.sort((a, b) => a.key.localeCompare(b.key)),
  };
}
