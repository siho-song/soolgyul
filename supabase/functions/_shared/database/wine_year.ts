import { isJsonObject, stringsOf } from "../json.ts";
import { regionsUpFrom } from "../record_reading/dictionary/dictionary.ts";
import { catalogLevels } from "../record_reading/facts/level_sources.ts";
import type { BottleRows } from "./bottles.ts";

/** A broad annual label cannot erase a known subregion. For two different
 * branches, retain only an explicitly shared region below country level. */
function wineRegion(common: unknown, annual: unknown) {
  const base = typeof common === "string" ? common : null;
  const year = typeof annual === "string" ? annual : null;
  if (!base || !year || base === year) return year ?? base;
  const a = regionsUpFrom(base);
  const b = regionsUpFrom(year);
  if (a.some((r) => r.key === year)) return base;
  if (b.some((r) => r.key === base)) return year;
  return a.find((r) => r.parent && b.some((t) => t.key === r.key))?.key ?? null;
}

function sameProducerOrReviewed(
  wine: BottleRows["item"],
  row: BottleRows["item"],
) {
  if (!wine.producer_id || !row.producer_id) return false;
  if (wine.producer_id === row.producer_id) return true;
  const proof = row.wine_vintage_links;
  if (!isJsonObject(proof)) return false;
  const pair = proof.identity_pair;
  const keys = [
    "id",
    "producer_id",
    "style_key",
    "vintage_year",
    "name_ko",
    "name_en",
  ];
  return Array.isArray(pair) && pair.length === 2 &&
    [row, wine].every((item, i) => {
      const identity = pair[i];
      return !!item.name_ko && Array.isArray(identity) &&
        identity.length === keys.length &&
        keys.every((key, j) => key in item && identity[j] === item[key]);
    });
}

/** A year qualifies details of a published wine. It cannot change the identity
 * shown to the member, or supply evidence to another year or to the parent. */
export function forWineYear(
  base: BottleRows,
  year: number | null,
  vintage?: BottleRows | null,
  requireLink = false,
): BottleRows | undefined {
  const wine = base.item;
  if (
    year === null || !Number.isInteger(year) ||
    !isJsonObject(wine.category) || wine.category.category_key !== "wine"
  ) return requireLink ? undefined : base;
  // A legacy dated product is not a yearless parent. Keep the member's
  // year and product identity, without attributing the wrong release's facts.
  if (wine.vintage_year != null) {
    if (requireLink) return undefined;
    if (wine.vintage_year === year) return base;
    const {
      id,
      name_ko,
      name_en,
      category,
      style_key,
      producer,
      producer_id,
      fit_review_fields,
    } = wine;
    return {
      item: {
        id,
        name_ko,
        name_en,
        category,
        style_key,
        producer,
        producer_id,
        fit_review_fields,
        vintage_year: year,
      },
      profile: null,
    };
  }
  const item = { ...wine, vintage_year: year };
  const row = vintage?.item;
  if (
    !row || row.wine_item_id !== wine.id || row.vintage_year !== year ||
    !isJsonObject(row.category) || row.category.category_key !== "wine" ||
    !sameProducerOrReviewed(wine, row) ||
    !wine.style_key || row.style_key !== wine.style_key
  ) {
    return requireLink ? undefined : { item, profile: base.profile };
  }
  const held = new Set([
    ...stringsOf(wine.fit_review_fields),
    ...stringsOf(row.fit_review_fields),
  ]);
  if (held.has("producer_key") || held.has("style_key")) {
    return requireLink ? undefined : { item, profile: base.profile };
  }
  const result: Record<string, unknown> = {
    ...item,
    fit_review_fields: [...held],
  };
  if (
    row.abv_percent != null || row.abv_min_percent != null ||
    row.abv_max_percent != null || row.abv_needs_review
  ) {
    result.abv_percent = row.abv_percent ?? null;
    result.abv_min_percent = row.abv_min_percent ?? null;
    result.abv_max_percent = row.abv_max_percent ?? null;
    result.abv_needs_review = row.abv_needs_review ?? false;
  }
  // A different list with no proportions must not inherit the parent blend.
  if (
    stringsOf(row.grape_variety_keys).length ||
    (isJsonObject(row.grape_shares) && Object.keys(row.grape_shares).length)
  ) {
    result.grape_variety_keys = row.grape_variety_keys ?? [];
    result.grape_shares = row.grape_shares ?? {};
  }
  result.region_key = wineRegion(wine.region_key, row.region_key);
  for (const key of ["ingredient_keys", "production_process_keys"]) {
    if (stringsOf(row[key]).length) result[key] = row[key];
  }

  if (!vintage?.profile) return { item: result, profile: base.profile };
  const annual = vintage.profile;
  const profile: Record<string, unknown> = { ...base.profile };
  const { observed, levelSources } = catalogLevels(annual, [...held]);
  const original = profile.level_sources;
  profile.level_sources = {
    ...(isJsonObject(original) ? original : {}),
    ...levelSources,
  };
  Object.assign(profile, observed);
  for (const key of ["aroma_tags", "palate_tags", "finish_tags"]) {
    if (stringsOf(annual[key]).length) profile[key] = annual[key];
  }
  return { item: result, profile };
}
