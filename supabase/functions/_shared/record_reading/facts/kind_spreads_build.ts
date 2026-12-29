/**
 * What the published catalog holds, counted by kind of drink: how many
 * bottles sit on each level, the spread of their ABV, how sweet the still
 * wines feel, what part of them carries each aroma family, and how many of
 * them carry each cask or method, ingredient, grape and regional style (what
 * a shelf of the kind holds, for the card to name), and what the bottles of
 * each such name are themselves like (their levels and aromas, so that a
 * name is said to have a taste by its bottles and not by its one row of the
 * dictionary). ./kind_place.ts reads the result.
 *
 * A bottle is one object with
 *   style_key, category_key, abv_percent, sweetness, acidity, bitterness,
 *   astringency, body, carbonation, finish_length, finish_character,
 *   aroma_intensity, aroma_tags, processes (production_process_keys),
 *   grapes (grape_variety_keys), ingredients (ingredient_keys), region_key,
 *   name_ko, level_sources, grape_shares, fit_review_fields
 * read from alcohol_items joined to alcohol_tasting_profiles where
 * publish_status = 'published'.
 *
 * A kind is written when it has MIN_BOTTLES bottles, and a dimension when
 * MIN_BOTTLES of them and MIN_COVERAGE of the kind carry it; below that the
 * reader borrows the kind's pool or category, so a dimension only a handful
 * of bottles carry never decides anything.
 *
 * The count runs every night against the catalog itself
 * (catalog-kind-spreads) and is kept in catalog_kind_spreads, so a place the
 * dictionary came to tell apart, or a batch of new bottles, is counted by the
 * next morning. tools/catalog/build_kind_spreads.ts writes the same count to
 * catalog/dictionary/kind_spreads.json, the copy a function starts with.
 */
import { stringsOf } from "../../json.ts";
import { catalogFacts } from "../../catalog/product_facts.ts";
import { catalogLevels } from "./level_sources.ts";
import { wineRegionKey } from "../bottle.ts";
import type { SensoryProduct } from "../record/sensory_record.ts";
import { feltSweetness, hasFeltSweetness } from "./felt_sweetness.ts";
import {
  familiesOfBottle,
  MIN_GRAPE_BOTTLES,
  MIN_NAMED_BOTTLES,
  type NamedTaste,
  PLACE_DIMENSIONS,
  POOL_MEMBERS,
} from "./kind_place.ts";

const MIN_BOTTLES = 100;
const MIN_COVERAGE = 0.3;
const QUANTILES = 101;

export type CountedBottle = Record<string, unknown> & {
  style_key: string | null;
  category_key: string | null;
};

/** Exclude copied or ungraded axes before any group, name or derived sweetness is counted. */
export function spreadBottle(row: CountedBottle): CountedBottle {
  const {
    held,
    style,
    ingredients,
    processes,
    producerProcesses,
    wine,
    strength,
  } = catalogFacts({
    ...row,
    ingredient_keys: row.ingredients,
    production_process_keys: row.processes,
    grape_variety_keys: row.grapes,
  }, row.category_key);
  const { observed } = catalogLevels(row, held);
  return {
    style_key: style,
    category_key: row.category_key,
    name_ko: row.name_ko,
    region_key: held.includes("region_key") ? null : row.region_key,
    ingredients,
    processes: processes.filter((k) => !producerProcesses.includes(k)),
    grapes: wine?.grapes ?? [],
    leadingGrape: wine?.leadingGrape ?? null,
    singleGrape: wine?.listed.length === 1 &&
        (wine.status === "complete" || wine.status === "unreported")
      ? wine.leadingGrape
      : null,
    abv_percent: strength?.kind === "point" ? strength.percent : null,
    aroma_tags: held.includes("aroma_tags") ? [] : row.aroma_tags,
    ...observed,
  };
}

function quantiles(values: number[]): number[] {
  const sorted = [...values].sort((a, b) => a - b);
  return Array.from({ length: QUANTILES }, (_, i) => {
    const at = sorted[Math.round(i * (sorted.length - 1) / (QUANTILES - 1))];
    return Math.round(at * 1000) / 1000;
  });
}

/** How many of the bottles carry each key; a key under [floor] bottles is left out. */
function carriedBy(
  set: readonly CountedBottle[],
  keysOf: (bottle: CountedBottle) => readonly string[],
  floor = 1,
): Record<string, number> {
  const counts: Record<string, number> = {};
  for (const bottle of set) {
    for (const key of new Set(keysOf(bottle))) {
      counts[key] = (counts[key] ?? 0) + 1;
    }
  }
  return Object.fromEntries(
    Object.entries(counts).filter(([, count]) => count >= floor).sort(),
  );
}

/** The regional style a wine falls in, read as the card engine reads it. */
function regionalStyleOf(bottle: CountedBottle): string[] {
  if (bottle.category_key !== "wine") return [];
  const style = wineRegionKey({
    name: typeof bottle.name_ko === "string" ? bottle.name_ko : "",
    styleKey: bottle.style_key,
    regionKey: typeof bottle.region_key === "string" ? bottle.region_key : null,
  } as SensoryProduct);
  return style ? [style] : [];
}

/** An aroma is listed for a name or a kind from this part of its bottles. */
const MIN_AROMA_SHARE = 0.05;
/** At most this many aromas a name, the commonest first. */
const MOST_AROMAS = 16;

/** How many of the bottles sit on each step of each dimension that enough of them carry. */
function levelsOf(
  set: readonly CountedBottle[],
  enough: (carried: number) => boolean,
): Record<string, number[]> {
  const levels: Record<string, number[]> = {};
  for (const dimension of PLACE_DIMENSIONS) {
    const counts = [0, 0, 0, 0, 0];
    let carried = 0;
    for (const bottle of set) {
      const level = bottle[dimension];
      if (typeof level === "number") {
        counts[level - 1]++;
        carried++;
      }
    }
    if (enough(carried)) levels[dimension] = counts;
  }
  return levels;
}

/** How many of the bottles carry each aroma tag, the commonest first. */
function aromasOf(set: readonly CountedBottle[]): Record<string, number> {
  const counts = carriedBy(set, (bottle) => stringsOf(bottle.aroma_tags));
  return Object.fromEntries(
    Object.entries(counts)
      .filter(([, count]) => count >= MIN_AROMA_SHARE * set.length)
      .sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]))
      .slice(0, MOST_AROMAS),
  );
}

/**
 * What the bottles of each name are like, for a name MIN_NAMED_BOTTLES of
 * the set carry: their levels and their aromas.
 */
function namedTastes(
  set: readonly CountedBottle[],
  keysOf: (bottle: CountedBottle) => readonly string[],
): Record<string, NamedTaste> {
  const byKey = new Map<string, CountedBottle[]>();
  for (const bottle of set) {
    for (const key of new Set(keysOf(bottle))) {
      if (!byKey.has(key)) byKey.set(key, []);
      byKey.get(key)!.push(bottle);
    }
  }
  return Object.fromEntries(
    [...byKey].filter(([, own]) => own.length >= MIN_NAMED_BOTTLES).sort((
      a,
      b,
    ) => a[0].localeCompare(b[0])).map(([key, own]) => [key, {
      bottles: own.length,
      levels: levelsOf(own, (carried) => carried >= MIN_NAMED_BOTTLES),
      aromas: aromasOf(own),
    }]),
  );
}

export type KindSpreads = {
  read_on: string;
  bottles: number;
  kinds: Record<string, unknown>;
};

/** The count of [bottles], read on [readOn] (YYYY-MM-DD). */
export function buildKindSpreads(
  bottles: readonly CountedBottle[],
  readOn: string,
): KindSpreads {
  const sets = new Map<string, CountedBottle[]>();
  const add = (key: string | null | undefined, bottle: CountedBottle) => {
    if (!key) return;
    if (!sets.has(key)) sets.set(key, []);
    sets.get(key)!.push(bottle);
  };
  const poolOf = new Map(
    Object.entries(POOL_MEMBERS).flatMap(([pool, styles]) =>
      styles.map((style) => [style, pool] as const)
    ),
  );
  if (
    bottles.length &&
    !bottles.some((row) =>
      row.level_sources && typeof row.level_sources === "object"
    )
  ) {
    throw new Error("Missing level_sources in catalog export");
  }
  for (const row of bottles) {
    const bottle = spreadBottle(row);
    add(bottle.style_key, bottle);
    add(bottle.style_key ? poolOf.get(bottle.style_key) : null, bottle);
    add(bottle.category_key, bottle);
  }

  // A bottle's regional style is read once: it is asked of every set the bottle is in.
  const styles = new Map<CountedBottle, string[]>();
  const styleOf = (bottle: CountedBottle) => {
    if (!styles.has(bottle)) styles.set(bottle, regionalStyleOf(bottle));
    return styles.get(bottle)!;
  };
  const kindOf = (bottle: CountedBottle) =>
    bottle.style_key ? [bottle.style_key] : [];

  const kinds: Record<string, unknown> = {};
  for (const key of [...sets.keys()].sort()) {
    const set = sets.get(key)!;
    if (set.length < MIN_BOTTLES) continue;
    const levels = levelsOf(
      set,
      (carried) =>
        carried >= MIN_BOTTLES && carried >= MIN_COVERAGE * set.length,
    );
    const abv = set.flatMap((bottle) => {
      return typeof bottle.abv_percent === "number" ? [bottle.abv_percent] : [];
    });
    const byGrape = new Map<string, number[]>();
    const felt = set.flatMap((bottle) => {
      const value = feltSweetness({
        style_key: bottle.style_key,
        levels: Object.fromEntries(
          PLACE_DIMENSIONS.map((d) => [d, bottle[d] as number | undefined]),
        ),
        aroma_tags: stringsOf(bottle.aroma_tags),
      });
      if (value === null) return [];
      const key = bottle.singleGrape;
      if (typeof key === "string") {
        if (!byGrape.has(key)) byGrape.set(key, []);
        byGrape.get(key)!.push(value);
      }
      return [value];
    });
    const families: Record<string, number> = {};
    for (const bottle of set) {
      for (
        const family of familiesOfBottle(
          stringsOf(bottle.aroma_tags),
          stringsOf(bottle.processes),
        )
      ) families[family] = (families[family] ?? 0) + 1;
    }
    // For a still wine: of each grape's single-variety bottles, the part in
    // the sweeter-feeling third of the kind and the part in the drier third.
    const grapes: Record<string, [number, number, number]> = {};
    const measuredStill = felt.length >= MIN_BOTTLES &&
      felt.length >= MIN_COVERAGE * set.length &&
      set.every((b) => hasFeltSweetness(b.style_key));
    if (measuredStill && !POOL_MEMBERS[key]) {
      const sorted = quantiles(felt);
      const [low, high] = [sorted[33], sorted[67]];
      for (const [grape, values] of [...byGrape].sort()) {
        if (values.length < MIN_GRAPE_BOTTLES) continue;
        const part = (test: (v: number) => boolean) =>
          Math.round(1000 * values.filter(test).length / values.length) / 1000;
        grapes[grape] = [
          values.length,
          part((v) => v > high),
          part((v) => v < low),
        ];
      }
    }
    const wholeCategory = set.every((bottle) => bottle.category_key === key);
    kinds[key] = {
      bottles: set.length,
      levels,
      ...(abv.length >= MIN_BOTTLES ? { abv: quantiles(abv) } : {}),
      // Only where every bottle of the set is a still wine.
      ...(measuredStill ? { felt_sweetness: quantiles(felt) } : {}),
      ...(Object.keys(grapes).length > 0 ? { grapes } : {}),
      families: Object.fromEntries(
        Object.entries(families).sort().map((
          [family, count],
        ) => [family, Math.round(1000 * count / set.length) / 1000]),
      ),
      // What a shelf of the kind holds. A grape is listed from the same count
      // as above; a category also lists its kinds, however few bottles.
      carried: {
        made: carriedBy(set, (bottle) => stringsOf(bottle.processes)),
        ingredients: carriedBy(set, (bottle) => stringsOf(bottle.ingredients)),
        grapes: carriedBy(
          set,
          (bottle) => stringsOf(bottle.grapes),
          MIN_GRAPE_BOTTLES,
        ),
        styles: carriedBy(set, styleOf),
        ...(wholeCategory ? { kinds: carriedBy(set, kindOf) } : {}),
      },
      // The aromas of the kind's own bottles, and what the bottles of each
      // name on its shelf are like. Only a supported leading grape contributes.
      aromas: aromasOf(set),
      named: {
        made: namedTastes(set, (bottle) => stringsOf(bottle.processes)),
        ingredients: namedTastes(
          set,
          (bottle) => stringsOf(bottle.ingredients),
        ),
        grapes: namedTastes(
          set,
          (bottle) =>
            typeof bottle.leadingGrape === "string"
              ? [bottle.leadingGrape]
              : [],
        ),
        styles: namedTastes(set, styleOf),
        ...(wholeCategory ? { kinds: namedTastes(set, kindOf) } : {}),
      },
    };
  }

  return { read_on: readOn, bottles: bottles.length, kinds };
}
