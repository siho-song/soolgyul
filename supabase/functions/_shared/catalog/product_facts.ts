/** The same catalog fields feed individual bottles and the population they are compared with. */
import { AssignmentTarget, catalogAssignments } from "./assignment.ts";
import { productRules } from "./product_rules.g.ts";
import { stringsOf } from "../json.ts";
import { wineComposition } from "../record_reading/wine_composition.ts";

type Row = Record<string, unknown>;
export type Strength =
  | { kind: "point"; percent: number }
  | { kind: "range"; low: number; high: number };

function percent(value: unknown): number | null {
  const n = typeof value === "string" && /^\d+(?:\.\d+)?$/.test(value)
    ? Number(value)
    : value;
  return typeof n === "number" && n >= 0 && n <= 100 ? n : null;
}

/** A range is evidence in its own right. It never supplies a fictitious point. */
export function catalogStrength(row: Row): Strength | null {
  if (row.abv_needs_review !== undefined && row.abv_needs_review !== false) {
    return null;
  }
  if (row.upper_exclusive !== undefined && row.upper_exclusive !== false) {
    return null;
  }
  const max = productRules.abvReviewMax;
  if (row.abv_min_percent != null || row.abv_max_percent != null) {
    const low = percent(row.abv_min_percent);
    const high = percent(row.abv_max_percent);
    return row.abv_percent == null && low !== null && high !== null &&
        low < high && high <= max
      ? { kind: "range", low, high }
      : null;
  }
  const point = percent(row.abv_percent);
  return point !== null && point <= max
    ? { kind: "point", percent: point }
    : null;
}

const processFields = new Map<string, string>(
  Object.entries(productRules.processFields),
);
const riceVarieties = new Set<string>(productRules.riceVarieties);

export function catalogFacts(item: Row, category: string | null) {
  const held = stringsOf(item.fit_review_fields);
  const style =
    !held.includes("style_key") && typeof item.style_key === "string"
      ? item.style_key.trim() || null
      : null;
  const context = {
    category_key: category,
    style_key: style,
    target: AssignmentTarget.Product,
  };
  const ingredients = item.ingredient_keys === undefined
    ? []
    : item.ingredient_keys;
  const processes = item.production_process_keys === undefined
    ? []
    : item.production_process_keys;
  // A defect in one list should not erase the other. Keep the registry's checks on each list.
  const validate = (
    ingredient_keys: unknown,
    production_process_keys: unknown,
  ) =>
    catalogAssignments.validate({
      ...context,
      ingredient_keys,
      production_process_keys,
    }).value?.values;
  const both = validate(ingredients, processes);
  const grains = (both ?? validate(ingredients, []))?.ingredient_keys ?? [];
  const methods = (both ?? validate([], processes))?.production_process_keys ??
    [];
  const inherited = new Set(stringsOf(item.producer_process_keys));
  const allowed = held.includes("production_process_keys")
    ? []
    : methods.filter(
      (k) =>
        !held.includes(processFields.get(k) ?? "") &&
        !(held.includes("producer_key") && inherited.has(k)),
    );
  const wine = category === "wine"
    ? wineComposition(
      item.grape_variety_keys,
      item.grape_shares,
      held,
    )
    : undefined;
  const polish = item.rice_polishing_percent;
  return {
    style,
    held,
    wine,
    strength: catalogStrength(item),
    ricePolishingPercent:
      category === "sake" && !held.includes("rice_polishing_percent") &&
        typeof polish === "number" && polish > 0 && polish <= 100 &&
        Number.isInteger(polish * 10)
        ? polish
        : null,
    ingredients: held.includes("ingredient_keys") ? [] : grains.filter(
      (k) => !held.includes("rice_varieties") || !riceVarieties.has(k),
    ),
    processes: allowed,
    producerProcesses: allowed.filter((k) => inherited.has(k)),
  };
}

/** The strings of a list column in the order the catalog keeps them: a share is never inferred from order. */
export function stringArray(value: unknown): string[] {
  return Array.isArray(value)
    ? [
      ...new Set(value.flatMap((item) => {
        if (typeof item !== "string") return [];
        const normalized = item.normalize("NFC").trim().toLowerCase();
        return normalized.length > 0 && normalized.length <= 120
          ? [normalized]
          : [];
      })),
    ].slice(0, productRules.maxKeys)
    : [];
}
