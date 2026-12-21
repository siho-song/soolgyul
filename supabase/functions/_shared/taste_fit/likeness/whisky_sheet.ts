/**
 * A whisky's sheet.
 *
 *   frame     스카치식 (malt and blend) or 미국식 (bourbon, rye …)
 *   smoke     0 to 4: how smoky. The catalog has no number for it. A
 *             strength found for the bottle (약한, 중간, 강한 피트 맥아)
 *             says how strong; else the maker's house style does, and the
 *             bottle's own marks (a peated malt, a taster naming peat or
 *             smoke, the word on the label) say whether it is there.
 *   cask      what it aged in: 셰리 쪽, 와인 쪽, 버번 쪽, 새 오크, 그 밖. The
 *             bottle's own marks say it, else its maker's house casks. A
 *             스카치식 bottle neither speaks of is lent the casks most of
 *             its maker's other bottles state, else those of its kind and
 *             region, and is believed less for it.
 *   abv, age  as the catalog states them
 *   producer  스카치식: the distillery; an independent bottler is not a cause
 *             of taste
 *   kind      스카치식: single malt, blended …
 *   distillery, grain
 *             미국식: the kind is the grain by law (버번, 라이, 밀), and the
 *             distillery its yeast and house character
 *   recipe    미국식, the kinds made mostly of corn: what stands beside the
 *             corn. 밀 버번 (wheat in place of rye), 호밀이 많은 버번 (a
 *             fifth of rye or more) and the rest. Read from the bottle's own
 *             ingredients, or from its brand line in the dictionary; a
 *             bottle neither speaks of states none.
 *   families  the aroma families that repeat when the same whisky is
 *             written down twice (measured 2026-12-13); vanilla, honey and
 *             spice are on nearly every whisky and are not read
 *
 * The bottle's own sweetness, body and acidity numbers are not read: two
 * sources of the same whisky disagree on them as much as two whiskies do.
 */
import {
  grainRecipeRow,
  producerRow,
} from "../../record_reading/dictionary/dictionary.ts";
import {
  type AromaFamily,
  familiesOfBottle,
} from "../../record_reading/facts/kind_place.ts";
import { SURE } from "./numbers.ts";
import { WHISKY_REFERENCE } from "./reference.ts";
import type { Item, MakerFacts, Sheet, SheetBottle } from "./sheet.ts";

export const SCOTCH_TYPE = "scotch_type";
export const AMERICAN = "american";

const AMERICAN_KINDS: ReadonlySet<string> = new Set([
  "bourbon",
  "rye_whisky",
  "tennessee_whisky",
  "american_whisky",
  "wheat_whisky",
  "corn_whisky",
]);

/** The kinds made mostly of corn, where the grain beside it tells one bottle from another. */
const CORN_KINDS: ReadonlySet<string> = new Set([
  "bourbon",
  "tennessee_whisky",
  "corn_whisky",
]);

/** The kinds that age in new charred oak by law. A rye may be a Canadian one, aged in used casks. */
const NEW_OAK_BY_LAW: ReadonlySet<string> = new Set([
  "bourbon",
  "tennessee_whisky",
  "wheat_whisky",
]);

const ASKED: Readonly<Record<string, readonly string[]>> = {
  [SCOTCH_TYPE]: [
    "smoke",
    "cask",
    "abv",
    "age",
    "producer",
    "kind",
    "families",
  ],
  [AMERICAN]: [
    "smoke",
    "cask",
    "abv",
    "age",
    "distillery",
    "grain",
    "recipe",
    "families",
  ],
};

/** The maker's house style of peat, as a place on the smoke scale. */
const HOUSE_SMOKE: Readonly<Record<string, number>> = {
  none: 0,
  light: 1,
  medium: 2.5,
  heavy: 4,
};

type Marks = "peated" | "note" | "without";

/** The smoke of a bottle whose maker's level is known, by what the bottle's own marks say. */
const SMOKE_BY_HOUSE: Readonly<
  Record<number, Readonly<Record<Marks, number>>>
> = {
  0: { peated: 2, note: 0.7, without: 0 },
  1: { peated: 1.5, note: 1.2, without: 0.5 },
  2.5: { peated: 3, note: 2.5, without: 1.5 },
  4: { peated: 4, note: 4, without: 3 },
};
/** The same where the maker's level is unknown, or the maker makes both. */
const SMOKE_BY_MARKS: Readonly<Record<Marks, number>> = {
  peated: 2.5,
  note: 1.2,
  without: 0.3,
};

/**
 * How strongly a bottle's malt was found peated, as the house level it
 * stands for: the bottle is read as a peated bottle of such a house.
 */
const STATED_PEAT: Readonly<Record<string, number>> = {
  lightly_peated_malt: HOUSE_SMOKE.light,
  medium_peated_malt: HOUSE_SMOKE.medium,
  heavily_peated_malt: HOUSE_SMOKE.heavy,
};
/** The making terms that say how strongly the malt is peated; the 피트 gauge tells it, not a fact of its own. */
export const PEAT_STRENGTH_TERMS: ReadonlySet<string> = new Set(
  Object.keys(STATED_PEAT),
);

/** Tags a taster uses for a peated malt, and the one a touch of smoke also gets. */
const PEAT_TAGS: ReadonlySet<string> = new Set(["peat", "smoke_peat"]);
const SMOKE_NOTE = "smoke";
/** The label saying it: 피티드, Peated, Smoky. */
const PEAT_ON_LABEL = /피티드|스모키|스모크|peated|\bpeat\b|smok(e|y)/i;
/** Of an American whiskey only peat itself says it: 스모크 웨건 and 올 스모키 are brands. */
const PEAT_ON_AMERICAN_LABEL = /피티드|피트|peated|\bpeat\b/i;
/** The label saying there is none, which the words above are part of: 언피티드, 논 피티드, Unpeated. */
const NO_PEAT_ON_LABEL = /언피티드|논[ -]?피티드|unpeated|non[- ]?peated/i;
/** The label saying there is much: 헤빌리 피티드, Heavily Peated. Plainly smoky, whatever the house usually makes. */
const HEAVY_PEAT_ON_LABEL = /헤빌리 ?피티드|heavily[- ]peated/i;
const PLAINLY_SMOKY = 3;

function smokeOf(
  bottle: SheetBottle,
  maker: MakerFacts | null,
  american: boolean,
): Item | null {
  // A house that peats its malt names the bottle it did not; a bottle found
  // unpeated (its line or distillery uses no peat) is marked so.
  if (
    NO_PEAT_ON_LABEL.test(bottle.name) ||
    bottle.processes.includes("unpeated_malt")
  ) {
    return { scale: 0, sure: SURE.bottle };
  }
  // How strongly its malt is peated, found for the bottle, its line or its
  // distillery: an independent bottling and a house making both styles are
  // read by it, not by the bottler's or the house's level.
  const strengths = bottle.processes.flatMap((key) => STATED_PEAT[key] ?? []);
  if (strengths.length > 0) {
    return {
      scale: SMOKE_BY_HOUSE[Math.max(...strengths)].peated,
      sure: SURE.bottle,
    };
  }
  const written = maker && !maker.bottler && typeof maker.peat === "string"
    ? HOUSE_SMOKE[maker.peat]
    : undefined;
  if (HEAVY_PEAT_ON_LABEL.test(bottle.name)) {
    return { scale: Math.max(PLAINLY_SMOKY, written ?? 0), sure: SURE.bottle };
  }
  // An American whiskey is not peated unless the bottle says so: a maker
  // whose level nobody wrote is read as a house without peat.
  const house = written ?? (american ? 0 : undefined);
  const tags = bottle.tags.map((tag) => tag.key);
  // Its making or its label says it is peated, or a taster named peat. At
  // a house that does not peat, a taster's word alone names a touch of
  // smoke (탐두 12년, 글렌피딕 40년 carry it once among a dozen notes).
  const stated = bottle.processes.includes("peated_malt") ||
    (american ? PEAT_ON_AMERICAN_LABEL : PEAT_ON_LABEL).test(bottle.name);
  const named = tags.some((tag) => PEAT_TAGS.has(tag));
  const peated = stated || (named && house !== 0);
  const marks: Marks | null = peated
    ? "peated"
    : tags.length === 0
    ? null
    : named || tags.includes(SMOKE_NOTE)
    ? "note"
    : "without";
  if (house !== undefined) {
    if (marks === null) {
      // By the rule of its kind for an American whiskey, by its maker otherwise.
      return { scale: house, sure: american ? SURE.rule : SURE.maker };
    }
    const sure = marks === "peated"
      ? (house > 0 ? SURE.bottle : SURE.maker)
      : marks === "note"
      ? SURE.rule
      : (house <= 1 ? SURE.bottle : SURE.maker);
    return { scale: SMOKE_BY_HOUSE[house][marks], sure };
  }
  if (marks === null) return null;
  return {
    scale: SMOKE_BY_MARKS[marks],
    sure: marks === "without" ? SURE.rule : SURE.maker,
  };
}

/** The cask keys of the catalog by what they do to a whisky. */
const CASK_GROUP: Readonly<Record<string, string>> = {
  ex_sherry_cask: "sherry",
  european_oak: "sherry",
  ex_port_cask: "wine",
  ex_wine_cask: "wine",
  ex_brandy_cask: "wine",
  ex_bourbon_cask: "bourbon",
  american_oak: "bourbon",
  ex_rye_cask: "bourbon",
  new_oak_cask: "new_oak",
  charred_cask: "new_oak",
  ex_rum_cask: "other",
  ex_beer_cask: "other",
  mizunara_oak: "other",
};

const groupsOf = (keys: readonly string[]) =>
  [...new Set(keys.flatMap((key) => CASK_GROUP[key] ?? []))].sort();

/** A cask is lent only where at least this many bottles state theirs. */
const LENDERS_AT_LEAST = 3;

/** The casks at least half of the bottles carry; where none is, the one most of them carry. */
function mostCarried(stated: readonly (readonly string[])[]): string[] {
  const counts = new Map<string, number>();
  for (const casks of stated) {
    for (const cask of casks) counts.set(cask, (counts.get(cask) ?? 0) + 1);
  }
  const half = [...counts].filter(([, n]) => n * 2 >= stated.length)
    .map(([cask]) => cask);
  if (half.length > 0) return half.sort();
  return [
    [...counts].sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]))[0][0],
  ];
}

const kindAndRegion = (
  bottle: { style_key?: string | null; region_key?: string | null },
) =>
  bottle.style_key && bottle.region_key
    ? `${bottle.style_key}|${bottle.region_key}`
    : null;

type CaskLenders = {
  byMaker: ReadonlyMap<string, readonly string[]>;
  byKindAndRegion: ReadonlyMap<string, readonly string[]>;
};
let caskLenders: CaskLenders | null = null;

/**
 * What the 스카치식 bottles that state their casks lend one that states
 * none: by maker, and by kind and region. Read once from the group's
 * reference bottles (reference.ts). An independent bottler lends its own
 * bottles too: a bottler is no cause of taste, yet the casks it picks
 * repeat.
 */
function lendersOfCasks(): CaskLenders {
  if (caskLenders) return caskLenders;
  const byMaker = new Map<string, string[][]>();
  const byKindAndRegion = new Map<string, string[][]>();
  const add = (
    to: Map<string, string[][]>,
    key: string | null | undefined,
    casks: string[],
  ) => {
    if (!key) return;
    const stated = to.get(key);
    if (stated) stated.push(casks);
    else to.set(key, [casks]);
  };
  for (const row of WHISKY_REFERENCE.bottles) {
    if (AMERICAN_KINDS.has(row.style_key ?? "")) continue;
    const casks = groupsOf(row.processes ?? []);
    if (casks.length === 0) continue;
    add(byMaker, row.producer_key, casks);
    add(byKindAndRegion, kindAndRegion(row), casks);
  }
  const lent = (stated: Map<string, string[][]>) =>
    new Map(
      [...stated].filter(([, all]) => all.length >= LENDERS_AT_LEAST)
        .map(([key, all]) => [key, mostCarried(all)]),
    );
  return caskLenders = {
    byMaker: lent(byMaker),
    byKindAndRegion: lent(byKindAndRegion),
  };
}

/** The casks lent to a bottle that states none: its maker's other bottles speak first, then its kind and region. */
function lentCask(bottle: SheetBottle): readonly string[] | null {
  const { byMaker, byKindAndRegion } = lendersOfCasks();
  return (bottle.producer_key && byMaker.get(bottle.producer_key)) ||
    byKindAndRegion.get(kindAndRegion(bottle) ?? "") || null;
}

function caskOf(
  bottle: SheetBottle,
  maker: MakerFacts | null,
  american: boolean,
): Item | null {
  if (american) {
    // "American oak" written of an American whiskey is the new charred oak
    // it aged in, not a cask that held bourbon.
    const stated = groupsOf(
      bottle.processes.filter((key) => key !== "american_oak"),
    );
    // New charred oak by law, whatever cask finished it; for the other
    // kinds by rule, where no cask is written.
    if (NEW_OAK_BY_LAW.has(bottle.style_key ?? "")) {
      return {
        set: [...new Set(["new_oak", ...stated])].sort(),
        sure: stated.length > 0 ? SURE.bottle : SURE.rule,
      };
    }
    return stated.length > 0
      ? { set: stated, sure: SURE.bottle }
      : { set: ["new_oak"], sure: SURE.rule };
  }
  const own = groupsOf(bottle.processes);
  if (own.length > 0) return { set: own, sure: SURE.bottle };
  const house = maker && !maker.bottler
    ? groupsOf(maker.house_casks ?? [])
    : [];
  if (house.length > 0) return { set: house, sure: SURE.maker };
  // Nothing says it. A guess is good enough to weigh, at the least trust:
  // the catalog stays blank and no reason is spoken from it.
  const lent = lentCask(bottle);
  return lent ? { set: lent, sure: SURE.lent } : null;
}

/** The families that told one whisky from another when the same whisky was written twice. */
const TELLING: ReadonlySet<AromaFamily> = new Set<AromaFamily>([
  "effect_earth",
  "effect_savory",
  "effect_dairy",
  "effect_green",
  "effect_sour_fruit",
  "effect_aged",
  "effect_floral",
  "effect_roast",
  "effect_mineral",
]);

function familiesOf(bottle: SheetBottle): Item | null {
  const tags = bottle.tags.map((tag) => tag.key);
  if (tags.length === 0) return null;
  const families = [...familiesOfBottle(tags)].filter((family) =>
    TELLING.has(family)
  ).sort();
  // A taster's notes are weak evidence even where they repeat.
  return { set: families, sure: SURE.maker };
}

/** From here on the smoke scale a whisky carries smoke as an aroma: a peated house's malt. */
export const SMOKE_CARRIED = 2.5;

/** The cask of the dictionary that says what each cask group always leaves. */
const CASK_OF_GROUP: Readonly<Record<string, string>> = {
  sherry: "ex_sherry_cask",
  bourbon: "ex_bourbon_cask",
  new_oak: "new_oak_cask",
};

/**
 * The aroma families a whisky is surely of, for holding it against a bottle
 * of another kind (untried_side.ts): the ones that repeat between two
 * writings of the same whisky, the smoke of a peated malt, and what its
 * casks always leave (new oak its oak and vanilla, a sherry cask its dried
 * fruit; dictionary). A note of vanilla or spice one taster wrote is on any
 * whisky or none, and a cask only lent to the bottle is not read.
 */
export function whiskyNose(sheet: Sheet): ReadonlySet<AromaFamily> {
  const { families, smoke, cask } = sheet.items;
  const nose = new Set<AromaFamily>(
    families && "set" in families ? families.set as AromaFamily[] : [],
  );
  if (smoke && "scale" in smoke && smoke.scale >= SMOKE_CARRIED) {
    nose.add("effect_smoke");
  }
  if (cask && "set" in cask && cask.sure > SURE.lent) {
    const casks = cask.set.flatMap((group) => CASK_OF_GROUP[group] ?? []);
    for (const family of familiesOfBottle([], casks)) nose.add(family);
  }
  return nose;
}

/** The label naming its recipe: 하이 라이, High Rye; 위티드, Wheated. */
const HIGH_RYE_ON_LABEL = /하이 ?라이|high[- ]rye/i;
const WHEATED_ON_LABEL = /위티드|wheated/i;

/**
 * What stands beside the corn: the bottle's own label or ingredients say it
 * (하이 라이; wheat and no rye); otherwise its brand line in the dictionary
 * does.
 */
function recipeOf(bottle: SheetBottle): Item | null {
  if (!CORN_KINDS.has(bottle.style_key ?? "")) return null;
  if (HIGH_RYE_ON_LABEL.test(bottle.name)) {
    return { name: "high_rye", sure: SURE.bottle };
  }
  const made = bottle.ingredients;
  if (
    WHEATED_ON_LABEL.test(bottle.name) ||
    (made.includes("wheat") && !made.includes("rye"))
  ) {
    return { name: "wheated", sure: SURE.bottle };
  }
  const line = grainRecipeRow("whisky", {
    name: bottle.name,
    kind: bottle.style_key,
    maker: bottle.producer_key,
  });
  return line ? { name: line.recipe, sure: SURE.rule } : null;
}

/**
 * The maker's row is read from the dictionary unless it is handed in (a
 * reference bottle carries its own).
 */
export function whiskySheet(
  bottle: SheetBottle,
  maker: MakerFacts | null = producerRow("whisky", bottle.producer_key),
): Sheet {
  const american = AMERICAN_KINDS.has(bottle.style_key ?? "");
  const frame = american ? AMERICAN : SCOTCH_TYPE;
  const items: Record<string, Item> = {};
  const put = (item: string, value: Item | null) => {
    if (value) items[item] = value;
  };
  put("smoke", smokeOf(bottle, maker, american));
  put("cask", caskOf(bottle, maker, american));
  put(
    "abv",
    bottle.abv?.of === "bottle"
      ? { scale: bottle.abv.percent, sure: SURE.bottle }
      : null,
  );
  put(
    "age",
    typeof bottle.age_years === "number"
      ? { scale: bottle.age_years, sure: SURE.bottle }
      : null,
  );
  const producer = bottle.producer_key ?? bottle.producer;
  // 미국식 weighs its distillery more, so it is written as another item.
  put(
    american ? "distillery" : "producer",
    producer && !maker?.bottler ? { name: producer, sure: SURE.bottle } : null,
  );
  if (american) {
    put(
      "grain",
      bottle.style_key ? { name: bottle.style_key, sure: SURE.bottle } : null,
    );
    put("recipe", recipeOf(bottle));
  } else {
    put(
      "kind",
      bottle.style_key ? { name: bottle.style_key, sure: SURE.bottle } : null,
    );
  }
  put("families", familiesOf(bottle));
  // The recipe is asked only of the kinds it can be written of.
  const asked = american && !CORN_KINDS.has(bottle.style_key ?? "")
    ? ASKED[frame].filter((item) => item !== "recipe")
    : ASKED[frame];
  return { frame, asked, items };
}
