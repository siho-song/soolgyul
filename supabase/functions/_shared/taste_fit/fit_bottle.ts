import { mainGrape } from "../record_reading/wine_composition.ts";
/**
 * A bottle as 나에게 맞는 술 찾기 compares it: what it is expected to taste
 * like, which aromas it carries, and the facts a drinker recognises it by.
 * The same reading is made of the bottle asked about and of every bottle the
 * reader recorded, so both sides stand on one scale.
 *
 * Expected taste. The dictionary states, step by step, what a regional style
 * (바롤로, 샴페인), a grape and a maker are usually like; that is the standard
 * every bottle of it is read on. A number read for the bottle itself (a
 * shop's scale, a tasting note) replaces it only where the two differ clearly,
 * by two steps or more: sources read their scales differently, and a step
 * apart is within that. A tendency from the kind's dictionary
 * table is used where nothing else says anything, and counts half,
 * because it says what the kind is like, not this bottle.
 *
 * Facts. What a drinker means by "a wine like that one" differs by drink:
 * the place and the grape for a wine, the distillery and the cask for a
 * whisky, the brewery and the grade for a sake, the brewery and what it is
 * made from for a Korean drink. Each fact carries how much sharing it says.
 */
import type { BottleFacts } from "../record_reading/bottle.ts";
import {
  caskOrMethodByKey,
  grapeByKey,
  ingredientByKey,
  kindByKey,
  producerByKey,
  regionalStyleByKey,
  type Term,
} from "../record_reading/dictionary/dictionary.ts";
import {
  type AromaFamily,
  familiesOfBottle,
  PLACE_DIMENSIONS,
  type PlaceDimension,
} from "../record_reading/facts/kind_place.ts";

/** The parts of a bottle's facts the fit check reads. */
export type FitBottle = Pick<
  BottleFacts,
  | "name"
  | "category"
  | "style_key"
  | "region_key"
  | "region_entry"
  | "grapes"
  | "wine"
  | "rice_polishing_percent"
  | "abv_range"
  | "ingredients"
  | "processes"
  | "producer_processes"
  | "producer"
  | "producer_key"
  | "age_years"
  | "abv"
  | "levels"
  | "tags"
>;

/**
 * Whose number a level is: the bottle's own, its style's (a regional style
 * or a grape), its maker's house style, or its kind's.
 */
export type LevelBasis = "bottle" | "facts" | "maker" | "kind";
export type ExpectedLevel = { level: number; of: LevelBasis };

/**
 * How far a number read for the bottle must lie from its style's to replace
 * it. Sweetness is the maker's choice of how much sugar to leave, not the
 * place's or the grape's, so the bottle's own reading of it always stands.
 */
const CLEAR_GAP = 2;

/**
 * What a number of each basis weighs in a verdict. A maker's house style and
 * a kind's usual value say what bottles like this one tend to be, not this
 * one, so they count half and never make a difference stark.
 */
export const BASIS_WEIGHT: Readonly<Record<LevelBasis, number>> = {
  bottle: 1,
  facts: 1,
  maker: 0.5,
  kind: 0.5,
};

/** Whether a number of this basis says something of this bottle, not only of bottles like it. */
export const isOwnLevel = (of: LevelBasis) => of === "bottle" || of === "facts";

const stepOf = (term: Term | null, dimension: string): number | null => {
  const step = term?.taste?.[dimension]?.step;
  return typeof step === "number" ? step : null;
};

/**
 * The bottle's expected number on each dimension anything states. A style
 * (the regional style, else the main grape) is the standard, replaced by the
 * bottle's own number only where the two differ clearly; a maker, whose
 * bottles range widely, and the kind fill only what nothing else says.
 *
 * With `asRead` a number read for the bottle itself always stands. A guess
 * for a side the reader has no record of reads a bottle so (untried_side.ts):
 * what carries a taste between a red and a white was measured on the numbers
 * read for each bottle, and a grape's usual number hides it.
 */
export function expectedLevels(
  bottle: FitBottle,
  { asRead = false } = {},
): Partial<Record<PlaceDimension, ExpectedLevel>> {
  const style = regionalStyleByKey(bottle.region_entry);
  const grape = grapeByKey(mainGrape(bottle));
  const maker = producerByKey(bottle.producer_key);
  const levels: Partial<Record<PlaceDimension, ExpectedLevel>> = {};
  for (const dimension of PLACE_DIMENSIONS) {
    const stored = bottle.levels[dimension];
    const read = stored?.of === "bottle" ? stored.level : null;
    const facts = stepOf(style, dimension) ?? stepOf(grape, dimension);
    const house = stepOf(maker, dimension);
    const gap = dimension === "sweetness" ? 1 : CLEAR_GAP;
    if (
      read !== null &&
      (asRead || facts === null || Math.abs(read - facts) >= gap)
    ) {
      levels[dimension] = { level: read, of: "bottle" };
    } else if (facts !== null) {
      levels[dimension] = { level: facts, of: "facts" };
    } else if (house !== null) {
      levels[dimension] = { level: house, of: "maker" };
    } else if (stored) {
      levels[dimension] = { level: stored.level, of: "kind" };
    }
  }
  return levels;
}

/** The bottle's aroma tags at each moment: by the nose, in the mouth, after swallowing. */
export function tagsOf(bottle: FitBottle) {
  const of = (section: string) =>
    [
      ...new Set(
        bottle.tags.filter((tag) => tag.section === section).map((tag) =>
          tag.key
        ),
      ),
    ].sort();
  return {
    nose: of("aroma"),
    palate: of("palate"),
    finish: of("finish"),
  };
}

/** A maker known for it: 피트 or 스파이시 at step 4 or 5. */
const MAKER_CARRIES: Readonly<Partial<Record<AromaFamily, string>>> = {
  effect_smoke: "peat",
  effect_spice: "spice",
};

/**
 * The aroma families the bottle carries: its tags, what its making is sure
 * to leave, and the 피트 or 스파이시 its maker is known for. A family nobody
 * named is not taken as absent here.
 */
export function familiesCarried(
  bottle: FitBottle,
  { byNose = false } = {},
): Set<AromaFamily> {
  const tags = tagsOf(bottle);
  const names = byNose
    ? tags.nose
    : [...tags.nose, ...tags.palate, ...tags.finish];
  const families = familiesOfBottle(names, bottle.processes);
  const maker = producerByKey(bottle.producer_key);
  for (const [family, axis] of Object.entries(MAKER_CARRIES)) {
    const step = maker?.taste?.[axis]?.step;
    if (typeof step === "number" && step >= 4) {
      families.add(family as AromaFamily);
    }
  }
  return families;
}

/**
 * Whether the bottle's smoke is its character and not a passing note: its
 * malt was peated, a taster named peat, or its maker is known for peat. A
 * wine's "smoke" among a dozen notes is a touch of toast, not a peated malt.
 */
export function smokyByCharacter(bottle: FitBottle): boolean {
  if (familiesOfBottle([], bottle.processes).has("effect_smoke")) return true;
  if (bottle.tags.some((tag) => tag.key === "peat")) return true;
  const step = producerByKey(bottle.producer_key)?.taste?.peat?.step;
  return typeof step === "number" && step >= 4;
}

/**
 * Whether the bottle is known not to carry the family: its tags name others
 * and not it, or its maker is known for little of it. Null when nothing says.
 */
export function lacksFamily(
  bottle: FitBottle,
  family: AromaFamily,
): boolean | null {
  if (familiesCarried(bottle).has(family)) return false;
  const tags = tagsOf(bottle);
  if (tags.nose.length + tags.palate.length + tags.finish.length > 0) {
    return true;
  }
  const axis = MAKER_CARRIES[family];
  const step = axis
    ? producerByKey(bottle.producer_key)?.taste?.[axis]?.step
    : undefined;
  return typeof step === "number" && step <= 2 ? true : null;
}

/* ----------------------------------------------------------------- facts */

export type FactKind =
  | "style"
  | "grape"
  | "producer"
  | "cask"
  | "grade"
  | "ingredient";

/** A fact the bottle is recognised by, how much sharing it says, and its name. */
export type Fact = {
  kind: FactKind;
  key: string;
  name: string;
  weight: number;
};

/** Casks a whisky is chosen by; a plain oak or a filtering says nothing of taste a drinker picks by. */
const TELLING_CASKS: ReadonlySet<string> = new Set([
  "ex_sherry_cask",
  "ex_bourbon_cask",
  "ex_wine_cask",
  "ex_port_cask",
  "ex_rum_cask",
  "ex_brandy_cask",
  "ex_rye_cask",
  "ex_beer_cask",
  "mizunara_oak",
]);

/** What nearly every Korean drink or sake is made from: no drinker picks by it. */
const PLAIN_INGREDIENTS: ReadonlySet<string> = new Set([
  "rice",
  "water_material",
  "yeast",
  "nuruk_starter",
  "koji_starter",
  "malted_barley",
]);

/** What sharing each fact says, by drink. */
const FACT_WEIGHT: Readonly<
  Record<string, Readonly<Partial<Record<FactKind, number>>>>
> = {
  wine: { style: 1, grape: 0.6, producer: 0.6 },
  whisky: { producer: 1, cask: 0.5 },
  sake: { producer: 1, grade: 0.4 },
  korean_traditional: { producer: 1, ingredient: 0.5 },
};

export function factsOf(bottle: FitBottle): Fact[] {
  const weights = FACT_WEIGHT[bottle.category ?? ""] ?? {};
  const facts: Fact[] = [];
  const add = (
    kind: FactKind,
    key: string | null | undefined,
    name?: string,
  ) => {
    const weight = weights[kind];
    if (key && weight && name) facts.push({ kind, key, name, weight });
  };
  const style = regionalStyleByKey(bottle.region_entry);
  add("style", style?.key, style?.names.ko);
  const grape = grapeByKey(mainGrape(bottle));
  add("grape", grape?.key, grape?.names.ko);
  add(
    "producer",
    bottle.producer_key ?? bottle.producer,
    producerByKey(bottle.producer_key)?.names.ko ?? bottle.producer ??
      undefined,
  );
  for (const key of bottle.processes) {
    if (TELLING_CASKS.has(key)) {
      add("cask", key, caskOrMethodByKey(key)?.names.ko);
    }
  }
  add("grade", bottle.style_key, kindByKey(bottle.style_key)?.names.ko);
  for (const key of bottle.ingredients) {
    if (!PLAIN_INGREDIENTS.has(key)) {
      add("ingredient", key, ingredientByKey(key)?.names.ko);
    }
  }
  return facts;
}

/** The place counts read a bottle by its expected numbers. */
export function placedBottle(bottle: FitBottle, { asRead = false } = {}) {
  const levels = expectedLevels(bottle, { asRead });
  return {
    style_key: bottle.style_key ?? bottle.region_entry,
    category_key: bottle.category,
    abv_percent: bottle.abv?.of === "bottle" ? bottle.abv.percent : null,
    levels: Object.fromEntries(
      Object.entries(levels).map((
        [dimension, { level }],
      ) => [dimension, level]),
    ) as Record<string, number>,
    aroma_tags: tagsOf(bottle).nose,
    production_process_keys: bottle.processes,
  };
}
