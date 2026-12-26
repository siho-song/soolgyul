/**
 * Where a bottle stands among the bottles of its own kind.
 *
 * The same number says different things in different kinds: sweetness 4 is
 * the commonest single malt and the middle of port, and 93 of 100 red wines
 * sit on sweetness 1. So every feature that compares bottles (the fit check,
 * the guide, the card text) reads a level here, as a
 * place between 0 and 1 among the kind's own bottles and as how common that
 * value is there. A value nearly every bottle of the kind has says little
 * about a drinker who met it; a rare one says a lot.
 *
 * The counts are the published catalog's (./kind_spreads_build.ts). A
 * function starts with the copy shipped with it,
 * catalog/dictionary/kind_spreads.json, and takes the night's count from the
 * database when it can (./kind_spreads_live.ts). A kind with too few bottles
 * on a dimension borrows the pool named below, then its category
 * ([levelCounts] for the one case a category is not borrowed first).
 */
import { isJsonObject } from "../../json.ts";
import spreads from "../../../../../catalog/dictionary/kind_spreads.json" with {
  type: "json",
};
import { aromaLine } from "../dictionary/aromas.ts";
import { sureAromasOf } from "../dictionary/dictionary.ts";
import { AROMA_EFFECTS } from "./aroma_effects.ts";
import { alcoholLevelFromAbv } from "./abv_levels.ts";
import { feltSweetness, hasFeltSweetness } from "./felt_sweetness.ts";
import { kindOfStyle } from "./kind_of_style.ts";

/** Level dimensions a place can be read on. */
export const PLACE_DIMENSIONS = [
  "sweetness",
  "acidity",
  "bitterness",
  "astringency",
  "body",
  "carbonation",
  "finish_length",
  "finish_character",
  "aroma_intensity",
] as const;
export type PlaceDimension = typeof PLACE_DIMENSIONS[number];
/** A level dimension, or the strength read from the ABV. */
export type PlaceAxis = PlaceDimension | "alcohol";

/**
 * Small kinds and the larger set they are read among. A large kind stands
 * alone: port is not pooled with sherry (86 of 100 ports sit on sweetness 4
 * or 5, half of sherries on 1 or 2), nor bourbon with rye.
 */
export const POOL_MEMBERS: Readonly<Record<string, readonly string[]>> = {
  wine_still: ["red_wine", "white_wine", "rose_wine", "orange_wine"],
  wine_sweet: ["sweet_white_wine", "sweet_red_wine"],
  wine_fortified_other: [
    "fortified_wine",
    "sherry_wine",
    "madeira_wine",
    "vermouth",
  ],
  whisky_malt_blend: [
    "single_malt_whisky",
    "blended_whisky",
    "blended_malt_whisky",
    "grain_whisky",
    "single_pot_still_whisky",
  ],
  whisky_american: [
    "bourbon",
    "rye_whisky",
    "tennessee_whisky",
    "american_whisky",
    "wheat_whisky",
    "corn_whisky",
  ],
  yakju_family: ["yakju", "korean_cheongju", "gwahaju"],
};

const POOL_OF: ReadonlyMap<string, string> = new Map(
  Object.entries(POOL_MEMBERS).flatMap(([pool, styles]) =>
    styles.map((style) => [style, pool] as const)
  ),
);

/**
 * The kinds a drinker's records carry over between. A record of one says
 * nothing checkable about a bottle of another, so the fit check answers only
 * inside a group the drinker has recorded.
 *
 * Inside a group with `sides` that holds only for the kinds the drinker has
 * recorded (a red wine for reds). A kind of the group they have no record of
 * is guessed at, as a bottle of another group is: the same number says other
 * things there (half the whites sit on acidity 4, half the reds on 3; 96 of
 * 100 whites have no tannin to speak of).
 *
 * A wine of a kind no group names (a flavoured wine, a bottle whose kind is
 * blank) is a side of 와인 of its own: a bottle is of a group by its kind,
 * else by its category.
 */
const GROUPS: readonly {
  key: string;
  name: string;
  styles?: readonly string[];
  category?: string;
  sides?: true;
}[] = [
  {
    key: "wine",
    name: "와인",
    styles: POOL_MEMBERS.wine_still,
    category: "wine",
    sides: true,
  },
  { key: "sweet_wine", name: "스위트 와인", styles: POOL_MEMBERS.wine_sweet },
  { key: "sparkling_wine", name: "스파클링 와인", styles: ["sparkling_wine"] },
  {
    key: "fortified_wine",
    name: "주정강화 와인",
    styles: ["port_wine", ...POOL_MEMBERS.wine_fortified_other],
  },
  { key: "takju", name: "탁주", styles: ["takju"] },
  { key: "yakju", name: "약주·청주", styles: POOL_MEMBERS.yakju_family },
  { key: "korean_fruit_wine", name: "과실주", styles: ["korean_fruit_wine"] },
  {
    key: "distilled_soju",
    name: "증류식 소주",
    styles: ["distilled_soju", "diluted_soju"],
  },
  { key: "whisky", name: "위스키", category: "whisky" },
  { key: "sake", name: "사케", category: "sake" },
];

export type KindGroup = {
  key: string;
  name: string;
  /** What a record of the bottle speaks for: its colour inside 와인, the whole group elsewhere. */
  side: string;
};

export function kindGroup(
  styleKey: string | null | undefined,
  category: string | null | undefined,
): KindGroup | null {
  styleKey = kindOfStyle(styleKey);
  const found =
    GROUPS.find((group) => styleKey && group.styles?.includes(styleKey)) ??
      GROUPS.find((group) => category && group.category === category);
  if (!found) return null;
  return {
    key: found.key,
    name: found.name,
    side: found.sides && styleKey ? styleKey : found.key,
  };
}

type Spread = {
  bottles: number;
  levels: Record<string, number[]>;
  abv?: number[];
  felt_sweetness?: number[];
  /** Per grape: single-variety bottles, the part that feels sweeter than two thirds of the kind, the part drier than two thirds. */
  grapes?: Record<string, [number, number, number]>;
  families: Record<string, number>;
  /** How many bottles carry each cask or method, ingredient, grape (from MIN_GRAPE_BOTTLES) and regional style; a category, each kind too. */
  carried?: Partial<Record<Carried, Record<string, number>>>;
  /** How many of the kind's bottles carry each aroma tag, from one in twenty. */
  aromas?: Record<string, number>;
  /** What the bottles of each name on the shelf are like (from MIN_NAMED_BOTTLES); a grape is its bottles' first one. */
  named?: Partial<Record<Carried, Record<string, NamedTaste>>>;
};

/** What the catalog's bottles of one name are like: how many, where they sit on each level, which aromas they carry. */
export type NamedTaste = {
  bottles: number;
  levels: Record<string, number[]>;
  aromas: Record<string, number>;
};

/** A name's own bottles are counted from this many: fewer say nothing countable. */
export const MIN_NAMED_BOTTLES = 30;
const SHIPPED = spreads as unknown as {
  bottles: number;
  kinds: Record<string, Spread>;
};
let KINDS = SHIPPED.kinds;

const isCounts = (value: unknown): value is Record<string, number> =>
  isJsonObject(value) &&
  Object.values(value).every((n) => typeof n === "number");

const isSteps = (steps: unknown): steps is number[] =>
  Array.isArray(steps) && steps.length === 5 &&
  steps.every((n) => typeof n === "number");

/**
 * Takes a newer count of the catalog in place of the shipped one, and says
 * whether it did. A count that is not one (a kind without its bottles, a
 * level without its five steps), or of fewer than half the shipped bottles,
 * is left aside: a card is better written from an older count than a broken
 * one. Null goes back to the shipped count.
 */
export function useKindSpreads(value: unknown): boolean {
  if (value === null) {
    KINDS = SHIPPED.kinds;
    return true;
  }
  const { bottles, kinds } = (value ?? {}) as {
    bottles?: unknown;
    kinds?: Record<string, Partial<Spread>>;
  };
  const whole = typeof bottles === "number" &&
    bottles * 2 >= SHIPPED.bottles && !!kinds && typeof kinds === "object" &&
    Object.keys(kinds).length > 0 &&
    Object.values(kinds).every((kind) =>
      !!kind && typeof kind.bottles === "number" && kind.bottles > 0 &&
      !!kind.levels && typeof kind.levels === "object" &&
      Object.values(kind.levels).every(isSteps) && isCounts(kind.families) &&
      (kind.abv === undefined || Array.isArray(kind.abv)) &&
      (kind.felt_sweetness === undefined ||
        Array.isArray(kind.felt_sweetness)) &&
      Object.values(kind.carried ?? {}).every(isCounts) &&
      (kind.aromas === undefined || isCounts(kind.aromas)) &&
      Object.values(kind.named ?? {}).every((names) =>
        !!names && typeof names === "object" &&
        Object.values(names).every((taste) =>
          !!taste && typeof taste.bottles === "number" &&
          isCounts(taste.aromas) && !!taste.levels &&
          Object.values(taste.levels).every(isSteps)
        )
      )
    );
  if (whole) KINDS = kinds as Record<string, Spread>;
  return whole;
}

/** The kind itself, then the pool it borrows from, then its category. */
function scopes(
  styleKey: string | null | undefined,
  category: string | null | undefined,
): string[] {
  const chain: string[] = [];
  styleKey = kindOfStyle(styleKey);
  if (styleKey) {
    chain.push(styleKey);
    const pool = POOL_OF.get(styleKey);
    if (pool) chain.push(pool);
  }
  if (category) chain.push(category);
  return chain.filter((key) => KINDS[key]);
}

export type Place = {
  /** 0 at the kind's lowest bottle, 1 at its highest; the middle of the bottles that share the value. */
  position: number;
  /** The part of the kind's bottles that share the value. */
  share: number;
  /**
   * Where the bottle stands for comparing it with another, 0 to 1: half its
   * place among the kind and half the number on the 1 to 5 scale. Place
   * alone overstates a step between two crowded neighbours (single malts on
   * sweetness 3 and 4 hold three quarters of the kind, so they sit 40 places
   * in 100 apart), and the number alone ignores the kind.
   */
  standing: number;
  /** The number on the 1 to 5 scale: the stored level, a still wine's felt sweetness, the ABV's band. Null where an ABV has no band. */
  level: number | null;
  /** The kind, pool or category the bottle was read among. */
  scope: string;
};

const standing = (position: number, level: number) =>
  (position + Math.min(1, Math.max(0, (level - 1) / 4))) / 2;

function placeInCounts(counts: readonly number[], level: number) {
  const same = counts[level - 1];
  if (same === undefined) return null;
  const total = counts.reduce((sum, count) => sum + count, 0);
  const below = counts.slice(0, level - 1).reduce((sum, c) => sum + c, 0);
  return { position: (below + same / 2) / total, share: same / total };
}

/** `sorted` holds evenly spaced quantiles of the kind's values. */
function placeInQuantiles(sorted: readonly number[], value: number) {
  let below = 0;
  let upTo = 0;
  for (const edge of sorted) {
    if (edge < value - 1e-9) below++;
    if (edge <= value + 1e-9) upTo++;
  }
  return {
    position: (below + upTo) / 2 / sorted.length,
    share: (upTo - below) / sorted.length,
  };
}

/**
 * The counts a level of the kind is placed among, nearest first: the kind's
 * own, its pool's, its category's.
 *
 * A category is the last thing a kind borrows, and where its kinds are
 * nothing alike (wine holds a red, a port and a sangria) it is no reference:
 * 43 of 49 flavoured wines sit on sweetness 3 or more, where 7 wines in 100
 * do, so among wines each of them is a sweet wine and nothing more. A kind
 * with neither a count of its own nor a pool is placed there among its own
 * bottles first, as the category names them (from MIN_NAMED_BOTTLES). A
 * category that is one family of drinks ([ABV_SCOPE_OF_CATEGORY]: a ginjo
 * among sake) stays what its small kinds are placed among.
 */
function levelCounts(
  dimension: PlaceDimension,
  styleKey: string | null | undefined,
  category: string | null | undefined,
): { scope: string; counts: readonly number[] | undefined }[] {
  const chain = scopes(styleKey, category).map((scope) => ({
    scope,
    counts: KINDS[scope].levels[dimension],
  }));
  const kind = kindOfStyle(styleKey);
  if (
    !kind || !category || chain[0]?.scope !== category ||
    category in ABV_SCOPE_OF_CATEGORY
  ) return chain;
  const own = KINDS[category].named?.kinds?.[kind];
  return own
    ? [{ scope: kind, counts: own.levels[dimension] }, ...chain]
    : chain;
}

/** The level the kind's bottles have on average, or null where it is not counted. */
export function usualLevel(
  dimension: PlaceDimension,
  styleKey: string | null | undefined,
  category: string | null | undefined,
): number | null {
  for (const { counts } of levelCounts(dimension, styleKey, category)) {
    const bottles = counts?.reduce((sum, count) => sum + count, 0);
    if (!counts || !bottles) continue;
    return counts.reduce((sum, count, i) => sum + count * (i + 1), 0) / bottles;
  }
  return null;
}

/** The place of a 1 to 5 level, or null where the kind keeps no counts for the dimension. */
export function placeOfLevel(
  dimension: PlaceDimension,
  styleKey: string | null | undefined,
  category: string | null | undefined,
  level: number,
): Place | null {
  for (const { scope, counts } of levelCounts(dimension, styleKey, category)) {
    const found = counts && placeInCounts(counts, Math.round(level));
    if (found) {
      return {
        ...found,
        standing: standing(found.position, level),
        level,
        scope,
      };
    }
  }
  return null;
}

/**
 * Strength is the same quantity across the kinds one group compares, so an
 * ABV is placed among the whole group where the group is one family of
 * drinks: 40% is the floor of single malts and the commonest blend, and it
 * is the same 40% in both.
 */
const ABV_SCOPE_OF_CATEGORY: Readonly<Record<string, string>> = {
  whisky: "whisky",
  sake: "sake",
};

/** The place of an ABV among the kind's bottles; its number is the kind's ABV band (abv_levels.ts). */
export function placeOfAbv(
  styleKey: string | null | undefined,
  category: string | null | undefined,
  abv: number | null | undefined,
): Place | null {
  if (typeof abv !== "number" || !Number.isFinite(abv)) return null;
  const wide = category ? ABV_SCOPE_OF_CATEGORY[category] : undefined;
  const chain = wide && KINDS[wide] ? [wide] : scopes(styleKey, category);
  for (const scope of chain) {
    const sorted = KINDS[scope].abv;
    if (!sorted) continue;
    const found = placeInQuantiles(sorted, abv);
    const band = alcoholLevelFromAbv(abv, kindOfStyle(styleKey), category);
    return {
      ...found,
      standing: band ? standing(found.position, band.level) : found.position,
      level: band ? band.level : null,
      scope,
    };
  }
  return null;
}

/**
 * Whether an ABV is high or low for its kind, as the catalog counts it:
 * above seven in ten of the kind's bottles, or below three in ten. 13.5% is
 * the middle of white wines and 14.5% the top of reds (the user's choice,
 * 2026-12-01: one rule from the catalog's own numbers, not two from the
 * dictionary's ranges).
 */
export function abvSideOf(
  styleKey: string | null | undefined,
  category: string | null | undefined,
  abv: number | null | undefined,
): "high" | "low" | null {
  const place = placeOfAbv(styleKey, category, abv);
  if (!place) return null;
  // Bottles strictly lower and strictly higher: a value many bottles share
  // (13.5% white) is high only where seven in ten are below it.
  const lower = place.position - place.share / 2;
  const higher = 1 - place.position - place.share / 2;
  return lower >= 0.7 ? "high" : higher >= 0.7 ? "low" : null;
}

export type PlacedBottle = {
  style_key: string | null | undefined;
  category_key: string | null | undefined;
  abv_percent?: number | null;
  /** Levels read off the bottle, 1 to 5. A kind's usual value copied in is not one. */
  levels: Readonly<Record<string, number | undefined>>;
  aroma_tags: readonly string[];
  production_process_keys?: readonly string[];
};

/**
 * The bottle's sweetness among its kind. A still wine is placed by how sweet
 * it feels (felt_sweetness.ts), every other drink by the stored level.
 */
export function placeOfSweetness(bottle: PlacedBottle): Place | null {
  const stored = bottle.levels.sweetness;
  if (typeof stored !== "number") return null;
  if (hasFeltSweetness(bottle.style_key)) {
    const felt = feltSweetness(bottle);
    for (const scope of scopes(bottle.style_key, bottle.category_key)) {
      const sorted = KINDS[scope].felt_sweetness;
      if (felt !== null && sorted) {
        const found = placeInQuantiles(sorted, felt);
        return {
          ...found,
          standing: standing(found.position, felt),
          level: felt,
          scope,
        };
      }
    }
  }
  return placeOfLevel(
    "sweetness",
    bottle.style_key,
    bottle.category_key,
    stored,
  );
}

/** Every axis the bottle can be placed on. */
export function placesOf(
  bottle: PlacedBottle,
): Partial<Record<PlaceAxis, Place>> {
  const places: Partial<Record<PlaceAxis, Place>> = {};
  for (const dimension of PLACE_DIMENSIONS) {
    const level = bottle.levels[dimension];
    if (typeof level !== "number") continue;
    const place = dimension === "sweetness"
      ? placeOfSweetness(bottle)
      : placeOfLevel(dimension, bottle.style_key, bottle.category_key, level);
    if (place) places[dimension] = place;
  }
  const alcohol = placeOfAbv(
    bottle.style_key,
    bottle.category_key,
    bottle.abv_percent,
  );
  if (alcohol) places.alcohol = alcohol;
  return places;
}

/* ------------------------------------------------------- aroma families */

export type AromaFamily = keyof typeof AROMA_EFFECTS;
const FAMILIES = Object.entries(AROMA_EFFECTS) as [
  AromaFamily,
  { nodes: readonly string[] },
][];

/** The families one aroma name belongs to: the name or any ancestor is a family node. */
export function familiesOfAroma(key: string): AromaFamily[] {
  const line = aromaLine(key);
  return FAMILIES.filter(([, row]) =>
    line.some((name) => row.nodes.includes(name))
  ).map(([family]) => family);
}

/**
 * The aroma families a bottle carries: its aroma tags, and the aromas its
 * making is sure to leave (a peated malt smells of smoke whether or not a
 * taster's note said so). Only the dictionary's production-based aromas of a
 * process count; its typical ones are not certain for this bottle.
 */
export function familiesOfBottle(
  aromaTags: readonly string[],
  processKeys: readonly string[] = [],
): Set<AromaFamily> {
  const names = [
    ...aromaTags,
    ...processKeys.flatMap(sureAromasOf),
  ];
  return new Set(names.flatMap(familiesOfAroma));
}

/** The part of the kind's bottles that carry the family, or null for an unknown kind. */
export function shareOfFamily(
  family: AromaFamily,
  styleKey: string | null | undefined,
  category: string | null | undefined,
): number | null {
  const scope = scopes(styleKey, category)[0];
  return scope ? KINDS[scope].families[family] ?? 0 : null;
}

/* ----------------------------------------------------- what a shelf holds */

/** made: a cask or method (the bottle's production keys). kinds: only a category lists them. */
export type Carried = "made" | "ingredients" | "grapes" | "styles" | "kinds";

/**
 * The shelf a kind's bottles are counted on: the kind itself, or the pool or
 * category a kind of too few bottles borrows. Null for an unknown kind.
 */
export function shelfOfKind(
  styleKey: string | null | undefined,
  category: string | null | undefined,
): string | null {
  return scopes(styleKey, category)[0] ?? null;
}

/**
 * How many bottles of one kind, pool or category carry the key, and how many
 * bottles that shelf has; null for a shelf the catalog counts do not hold.
 * A key the shelf does not list is on no bottle (a grape: on fewer than
 * MIN_GRAPE_BOTTLES).
 */
export function bottlesCarrying(
  what: Carried,
  key: string,
  shelf: string | null | undefined,
): { bottles: number; of: number } | null {
  const spread = shelf ? KINDS[shelf] : undefined;
  const counts = spread?.carried?.[what];
  return spread && counts
    ? { bottles: counts[key] ?? 0, of: spread.bottles }
    : null;
}

/**
 * What the bottles of one name on a shelf are like, or null when fewer than
 * MIN_NAMED_BOTTLES carry it. A night's count made before names were counted
 * has none: the shipped count answers for it.
 */
export function tasteOfName(
  what: Carried,
  key: string,
  shelf: string | null | undefined,
): NamedTaste | null {
  if (!shelf) return null;
  const named = KINDS[shelf]?.named ?? SHIPPED.kinds[shelf]?.named;
  return named?.[what]?.[key] ?? null;
}

/** How many of a kind's own bottles carry each aroma tag, and how many bottles that is of. */
export function aromasOfKind(
  shelf: string | null | undefined,
): { bottles: number; aromas: Record<string, number> } | null {
  const spread = shelf ? KINDS[shelf] : undefined;
  const aromas = spread?.aromas ??
    (shelf ? SHIPPED.kinds[shelf]?.aromas : undefined);
  return spread && aromas ? { bottles: spread.bottles, aromas } : null;
}

/** The five steps of a kind's own bottles on a dimension, or null where it is not counted. */
export function levelsOfKind(
  dimension: string,
  kind: string,
): readonly number[] | null {
  return KINDS[kind]?.levels[dimension] ?? null;
}

/* ----------------------------------------------------------------- grapes */

/** A grape is listed for a wine kind from this many bottles: fewer say nothing countable. */
export const MIN_GRAPE_BOTTLES = 30;

export type GrapeLean = {
  grape: string;
  /** Single-variety bottles of the grape in the kind. */
  bottles: number;
  /** The part of them that feels sweeter than two thirds of the kind. */
  sweeter: number;
  /** The part of them that feels drier than two thirds of the kind. */
  drier: number;
};

/**
 * How a still wine kind's grapes lean in felt sweetness, counted from the
 * catalog's single-variety bottles. A guide that names grapes ranks by these
 * parts, never by how many bottles a grape has: Cabernet Sauvignon has the
 * most bottles on either side simply because it has the most bottles.
 */
export function grapeLeans(styleKey: string | null | undefined): GrapeLean[] {
  const kind = kindOfStyle(styleKey);
  const grapes = kind ? KINDS[kind]?.grapes : undefined;
  return Object.entries(grapes ?? {}).map((
    [grape, [bottles, sweeter, drier]],
  ) => ({
    grape,
    bottles,
    sweeter,
    drier,
  }));
}
