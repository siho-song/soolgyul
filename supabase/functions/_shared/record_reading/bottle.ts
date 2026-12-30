/**
 * 준비 · 조회: what the catalog and the dictionary say of the bottle (술의
 * 사실). Nothing is judged or calculated here, and the answers are not
 * looked at.
 *
 * The rows come from the catalog as the store read them (record_builder.ts);
 * the dictionary names the entries the bottle falls in (its grapes, its wine
 * region) and what each of its tags is. Facts are never guessed: a grape, a
 * region or a process the catalog does not state stays empty.
 *
 * Two values have a fallback, used only where the catalog holds none, and
 * marked as the kind's so that a card speaks of the kind (이런 종류는 보통 …)
 * and never of this bottle:
 *   a sensory level  the kind's usual one, as the dictionary states it
 *   the ABV          the kind's usual strength, its middle band
 */
import { grapesOfWine, regionalStyleOfWine } from "./dictionary/wine_label.ts";
import { abvBandsFor } from "./facts/abv_levels.ts";
import { LEVEL_DIMENSIONS, type LevelDimension } from "./facts/facts.ts";
import { type TableDimension, tableLevels } from "./facts/kind_table_levels.ts";
import { isEstimatedLevelSource } from "./facts/level_sources.ts";
import type {
  SensoryProduct,
  SensoryProductDescriptor,
  SensoryScore,
} from "./record/sensory_record.ts";

export type BottleLevel = {
  level: SensoryScore;
  /** Whose value it is: read for this bottle, or the kind's usual one. */
  of: "bottle" | "kind";
  /**
   * Where it came from: the catalog's source grade (1–3), `catalog` when the
   * catalog states the level without a grade, `kind_table` when the catalog
   * held none and the kind's table filled it.
   */
  source: number | "catalog" | "kind_table";
};

export type BottleAbv =
  | { of: "bottle"; percent: number }
  /** The kind's usual strength: from `low` up to, not including, `high`. */
  | { of: "kind"; low: number; high: number; scope: string };

/** 술의 사실: one bottle as the catalog and the dictionary describe it. */
export type BottleFacts = {
  name: string;
  category: SensoryProduct["category"];
  style_key: string | null;
  /** The catalog's region key, which the dictionary's places are matched by. */
  region_key: string | null;
  /** The dictionary's wine region entry the bottle falls in (샴페인, 보르도 좌안). */
  region_entry: string | null;
  wine?: SensoryProduct["wine"];
  grapeLabels?: SensoryProduct["grapeLabels"];
  rice_polishing_percent?: number;
  abv_range?: SensoryProduct["abvRange"];
  /** Dictionary entries for the stated grapes. The blend identifies the leader separately. */
  grapes: readonly string[];
  ingredients: readonly string[];
  processes: readonly string[];
  producer_processes?: readonly string[];
  producer: string | null;
  /** The maker's dictionary key, where the catalog links one. */
  producer_key: string | null;
  vintage_year: number | null;
  age_years: number | null;
  abv: BottleAbv | null;
  levels: Readonly<Partial<Record<LevelDimension, BottleLevel>>>;
  /** The catalog's tags by section, each with the dictionary's name, family and traits. */
  tags: readonly SensoryProductDescriptor[];
};

const unique = (values: readonly string[]) => [...new Set(values)].sort();

export function bottleFacts(product: SensoryProduct): BottleFacts {
  return {
    name: product.name,
    category: product.category,
    style_key: product.styleKey,
    region_key: product.regionKey ?? null,
    region_entry: wineRegionKey(product),
    grapes: product.wine?.listed.length ||
        (product.wine && product.wine.status !== "unreported")
      ? product.wine.grapes
      : grapesOfWine(wineOf(product)),
    ...(product.wine ? { wine: product.wine } : {}),
    ...(product.grapeLabels ? { grapeLabels: product.grapeLabels } : {}),
    ...(product.ricePolishingPercent != null
      ? { rice_polishing_percent: product.ricePolishingPercent }
      : {}),
    ...(product.abvRange ? { abv_range: product.abvRange } : {}),
    ingredients: unique(product.ingredients ?? []),
    processes: unique(product.processes ?? []),
    ...(product.producerProcesses
      ? { producer_processes: product.producerProcesses }
      : {}),
    producer: product.producer ?? null,
    producer_key: product.producerKey ?? null,
    vintage_year: product.vintageYear ?? null,
    age_years: product.ageStatementYears ?? null,
    abv: abvOf(product),
    levels: levelsOf(product),
    tags: product.descriptors,
  };
}

function levelsOf(product: SensoryProduct): BottleFacts["levels"] {
  const table = tableLevels(product.styleKey);
  const levels: Partial<Record<LevelDimension, BottleLevel>> = {};
  for (const dimension of LEVEL_DIMENSIONS) {
    const level = product.levels[dimension];
    const grade = product.levelSources?.[dimension];
    // Also protect callers replaying old serialized SensoryProducts.
    if (level && !isEstimatedLevelSource(grade)) {
      levels[dimension] = {
        level,
        of: "bottle",
        source: grade ?? "catalog",
      };
      continue;
    }
    const usual = table[dimension as TableDimension];
    if (usual) {
      levels[dimension] = { level: usual, of: "kind", source: "kind_table" };
    }
  }
  return levels;
}

function abvOf(product: SensoryProduct): BottleAbv | null {
  if (product.abvRange) return null;
  if (typeof product.abv === "number" && Number.isFinite(product.abv)) {
    return { of: "bottle", percent: product.abv };
  }
  const found = abvBandsFor(product.styleKey, product.category);
  if (!found) return null;
  // The middle band of the kind: what is neither weak nor strong for it.
  const { bounds } = found.bands;
  const middle = Math.floor(bounds.length / 2);
  const low = bounds[middle - 1];
  const high = bounds[middle];
  return low === undefined || high === undefined
    ? null
    : { of: "kind", low, high, scope: found.scope };
}

/** The wine as the dictionary's matching reads it. */
const wineOf = (product: SensoryProduct) => ({
  name: product.name,
  kind_key: product.styleKey ?? null,
  region_key: product.regionKey ?? null,
  grape_keys: product.grapeVarietyKeys,
});

/** The regional style a wine falls in (샴페인, 보르도 좌안), or null. */
export function wineRegionKey(product: SensoryProduct): string | null {
  return regionalStyleOfWine(wineOf(product));
}
