import type { SensoryScore } from "../record/sensory_record.ts";
import { productRules } from "../../catalog/product_rules.g.ts";

export const TASTING_LEVEL_COLUMNS = productRules.levels;

/** True when the number was copied from the kind, not read for the bottle. */
export function isEstimatedLevelSource(
  grade: unknown,
): boolean {
  return grade === productRules.kindGrade;
}

/** Unlabelled or malformed grades cannot establish a population baseline. */
export function isBottleLevelSource(grade: unknown): boolean {
  return productRules.bottleGrades.some((g) => g === grade);
}

type Dimension = typeof TASTING_LEVEL_COLUMNS[number];

function scoreOf(value: unknown): SensoryScore | undefined {
  const n = typeof value === "string" && /^[1-5]$/.test(value)
    ? Number(value)
    : value;
  return typeof n === "number" && Number.isInteger(n) && n >= 1 && n <= 5
    ? n as SensoryScore
    : undefined;
}

function fields(value: unknown): Record<string, unknown> {
  return value && typeof value === "object" && !Array.isArray(value)
    ? value as Record<string, unknown>
    : {};
}

/** Only the detail screen may use these. Older exports still store them with grade 4. */
export function displayLevelEstimates(
  profile: Record<string, unknown> | null,
  held: readonly string[],
) {
  const display: Partial<Record<Dimension, SensoryScore>> = {};
  const saved = fields(profile?.display_level_estimates);
  const sources = fields(profile?.level_sources);
  for (const key of TASTING_LEVEL_COLUMNS) {
    if (held.includes(key)) continue;
    const n = isEstimatedLevelSource(sources[key])
      ? scoreOf(profile?.[key])
      : profile?.[key] == null && sources[key] === undefined
      ? scoreOf(saved[key])
      : undefined;
    if (n !== undefined) display[key] = n;
  }
  return display;
}

/** Only bottle readings flow into the product. Unlabelled legacy readings cannot train a baseline. */
export function catalogLevels(
  profile: Record<string, unknown> | null,
  held: readonly string[] = [],
) {
  const levels: Partial<Record<Dimension, SensoryScore>> = {};
  const levelSources: Partial<Record<Dimension, number>> = {};
  const observed: Partial<Record<Dimension, SensoryScore>> = {};
  const sources = fields(profile?.level_sources);
  for (const key of TASTING_LEVEL_COLUMNS) {
    if (held.includes(key)) continue;
    const score = scoreOf(profile?.[key]);
    if (score === undefined) continue;
    const grade = sources[key];
    if (isBottleLevelSource(grade)) {
      observed[key] = score;
    } else if (grade !== undefined) {
      continue;
    }
    levels[key] = score;
    if (typeof grade === "number") levelSources[key] = grade;
  }
  return { levels, levelSources, observed };
}
