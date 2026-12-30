// Builds the record the card engine reads: the reader's answers, normalized,
// and the product as the catalog describes it.
import { isJsonObject } from "../../json.ts";
import { catalogFacts, stringArray } from "../../catalog/product_facts.ts";
import { catalogLevels } from "../facts/level_sources.ts";
import { type AlcoholCategory, isAlcoholCategory } from "../../contract.ts";
import { senseChoiceByKey, senseChoiceOfTag } from "../dictionary/aromas.ts";
import { drinkName } from "../dictionary/dictionary.ts";
import { groupOfAroma } from "../facts/aroma_groups.ts";
import { normalizeSensoryAnswers } from "./answer_normalization.ts";
import {
  gaugeSheet,
  type SensoryOption,
  sensoryOption,
} from "./questionnaire.ts";
import type {
  SensoryProduct,
  SensoryProductDescriptor,
  SensoryRecord,
} from "./sensory_record.ts";
import type { QuestionnaireAnswerInput } from "./questionnaire.ts";

/** Texture words the tags spell differently from the dictionary. */
const TEXTURE_ALIASES: Readonly<Record<string, string>> = {
  smooth: "soft_texture",
  tannin_smooth: "soft_texture",
};

const TAG_SECTIONS = [
  ["aroma_tags", "aroma"],
  ["palate_tags", "palate"],
  ["finish_tags", "finish"],
] as const;
/**
 * The product as one catalog item row and its tasting profile describe it.
 * Rows come straight from PostgREST (`alcohol_items` with its category,
 * `alcohol_tasting_profiles`).
 */
export function catalogProduct(
  item: Record<string, unknown>,
  profile: Record<string, unknown> | null,
): SensoryProduct {
  const category = alcoholCategory(relatedRecord(item.category).category_key);
  const {
    style,
    held,
    wine,
    strength,
    ricePolishingPercent,
    processes,
    producerProcesses,
    ingredients,
  } = catalogFacts(item, category);
  const grapeLabels = verifiedGrapeLabels(item, wine, held);
  const { levels, levelSources } = catalogLevels(profile, held);
  const maker = held.includes("producer_key") ? null : item.producer;
  return {
    name: firstNonEmptyString(item.name_ko, item.name_en),
    category,
    styleKey: style,
    regionKey: held.includes("region_key")
      ? null
      : optionalNonEmptyString(item.region_key),
    abv: strength?.kind === "point" ? strength.percent : null,
    ...(strength?.kind === "range" ? { abvRange: strength } : {}),
    ...(ricePolishingPercent !== null ? { ricePolishingPercent } : {}),
    ...(wine ? { wine } : {}),
    ingredients,
    grapeVarietyKeys: wine?.grapes ?? [],
    ...(grapeLabels ? { grapeLabels } : {}),
    processes,
    ...(producerProcesses.length ? { producerProcesses } : {}),
    producer: producerName(maker),
    producerKey: optionalNonEmptyString(relatedRecord(maker).producer_key),
    vintageYear: wholeNumber(item.vintage_year),
    ageStatementYears: held.includes("age_statement_or_nas")
      ? null
      : wholeNumber(item.age_statement_years),
    levels,
    levelSources,
    descriptors: profile ? profileDescriptors(profile, held) : [],
  };
}

function producerName(value: unknown): string | null {
  const producer = relatedRecord(value);
  return optionalNonEmptyString(producer.name_ko) ??
    optionalNonEmptyString(producer.name_en);
}

function wholeNumber(value: unknown): number | null {
  return typeof value === "number" && Number.isInteger(value) ? value : null;
}

/**
 * The reader's answers as the engine reads them, with the product they were
 * about: the card's input. An option the registry does not hold says nothing.
 */
export function buildSensoryRecord(
  recordRef: string,
  answers: readonly QuestionnaireAnswerInput[],
  product: SensoryProduct,
): SensoryRecord {
  const selected: SensoryOption[] = [];
  for (const answer of answers) {
    for (const key of answer.selected_option_keys) {
      const option = sensoryOption(key);
      // Two stored keys may read as one option (붉은 체리 and 체리).
      if (option && !selected.includes(option)) selected.push(option);
    }
  }
  const sheet = gaugeSheet(product.category, product.styleKey);
  const asked = new Set(
    [...sheet.palate, ...sheet.finish].map((row) => row.axis),
  );
  return {
    recordRef,
    product,
    ...normalizeSensoryAnswers(selected, asked),
  };
}

/** The category's Korean name for the card header. */
export function categoryLabel(category: AlcoholCategory | null): string | null {
  if (!category) return null;
  return drinkName(category);
}

function profileDescriptors(
  profile: Record<string, unknown>,
  held: readonly string[],
): SensoryProductDescriptor[] {
  const descriptors = new Map<string, SensoryProductDescriptor>();
  // A bottle's aromas are its tags alone; no note text is read for more.
  for (const [column, section] of TAG_SECTIONS) {
    if (held.includes(column)) continue;
    for (const tag of stringArray(profile[column])) {
      const choice = senseChoiceByKey(
        senseChoiceOfTag(tag) ?? TEXTURE_ALIASES[tag] ?? "",
      );
      if (!choice) continue;
      descriptors.set(`${section}:${choice.key}`, {
        key: choice.key,
        section,
        label: choice.label,
        family: groupOfAroma(choice.key) ?? choice.group,
        traits: choice.traits,
        evidenceRefs: [column],
      });
    }
  }
  return [...descriptors.values()].sort((a, b) =>
    `${a.section}:${a.key}`.localeCompare(`${b.section}:${b.key}`)
  );
}

// A parent bottle's ingredient observation cannot be inherited by a requested year.
function verifiedGrapeLabels(
  item: Record<string, unknown>,
  wine: SensoryProduct["wine"],
  held: readonly string[],
) {
  const labels = item.soolgyul_grape_labels;
  if (
    !wine || !isJsonObject(labels) || item.vintage_year != null ||
    item.wine_item_id != null ||
    held.some((field) =>
      ["grape_variety_keys", "style_key", "producer_key"].includes(field)
    ) ||
    wine.issues.length !== 1 || wine.issues[0] !== "unknown_grape"
  ) return;
  const result: Record<string, string> = {};
  for (const key of wine.listed) {
    const label = optionalNonEmptyString(labels[key]);
    if (label && !wine.grapes.includes(key)) result[key] = label;
  }
  return Object.keys(result).length ? result : undefined;
}

function relatedRecord(value: unknown): Record<string, unknown> {
  const record = Array.isArray(value) ? value[0] : value;
  return record !== null && typeof record === "object"
    ? record as Record<string, unknown>
    : {};
}

function optionalNonEmptyString(value: unknown): string | null {
  return typeof value === "string" && value.trim().length > 0
    ? value.trim()
    : null;
}

function firstNonEmptyString(...values: readonly unknown[]): string {
  for (const value of values) {
    const text = optionalNonEmptyString(value);
    if (text !== null) return text;
  }
  return "";
}

function alcoholCategory(value: unknown): AlcoholCategory | null {
  return isAlcoholCategory(value) ? value : null;
}
