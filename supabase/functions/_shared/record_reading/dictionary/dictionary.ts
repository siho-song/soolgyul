import { productRules } from "../../catalog/product_rules.g.ts";
// The dictionary, as the code outside this folder asks it: one row (a term)
// for each kind of drink, style, grape, producer, label word, place, way of
// making and word for what is sensed, and the questions asked of them (a
// grape by its key, a place's path, the bands of a kind's strength).
//
// The files themselves are read in files.ts, and only by this folder. A place
// or a making row two drinks share appears here once, as the first drink
// file holds it; placeOf and makingOf give it as one drink's file says it.
import {
  SENSE_AXES,
  SENSE_FAMILIES,
  SENSE_ROWS,
  SENSE_TRAITS,
} from "./aromas.ts";
import {
  type Abv,
  type AgeNode,
  type Aromas,
  CAUSES,
  type DrinkFile,
  DRINKS,
  type GrainRecipeNode,
  type GrapeNode,
  type KindNode,
  type LabelWordNode,
  type Level,
  type PlaceNode,
  type ProducerNode,
  type Relation,
  type StyleNode,
  type TagGroup,
  type TagNode,
  type Taste,
  type UsualAroma,
} from "./files.ts";

/* ------------------------------------------------------------- the terms */

type TermTrait = {
  /** low, mid or high (none for a drink with no bubbles): the word the file's level stands under. */
  level: string;
  /** The file's level where it states a step from 1 to 5. */
  step?: number;
};

type TermAroma = {
  key: string;
  /** "production": the making always leaves it (피트 처리 맥아 -> 연기), not only often. */
  basis?: "production";
  /** Where the aroma comes from, in the words the card was written with (원료, 통 ...). */
  source_kind?: string;
};

/** A drink's or a kind's five bands of strength: the four edges between them, and where they are from. */
export type AbvBands = { bounds: number[]; source: string };

/**
 * One row of the dictionary. Every row has a key, a type and its names; the
 * rest is there where the row states it, and the fields after `traits` only
 * on the type named beside each.
 */
export type Term = {
  key: string;
  /**
   * category, kind, regional_style, grape, producer, label_word, region,
   * ingredient, process, maturation (and the group each of those three sits
   * in: ingredient_type, process_kind, maturation_kind), axis, aroma_family,
   * aroma, texture, finish_character, trait.
   */
  type: string;
  /**
   * The row above it: a place's wider place (null for a country), a word's
   * wider word, a making row's group, a kind's drink or the kind the rules
   * place it inside (port in fortified wine).
   */
  parent?: string | null;
  /** The drinks it belongs to (wine, whisky, sake, korean_traditional). */
  categories?: string[];
  names: {
    ko: string;
    en?: string;
    /** The spelling a bottle label prints (Merlot, 純米大吟醸); a term printed in Korean has none. */
    label?: string;
    aliases?: string[];
    label_patterns?: string[];
  };
  /** A producer: what its house style (producer_styles) says it is. Every other row's help is in help_texts.ts. */
  summary?: string;
  taste?: Record<string, TermTrait>;
  aromas?: TermAroma[];
  /** The impressions a word for what is sensed gives. */
  traits?: string[];
  /** A category or a kind: its bands of strength. */
  abv_bands?: AbvBands;
  /** A kind, a grape, a cask or a method: other words a label prints for it. */
  label_words?: string[];
  /** A grape: the colours of wine it makes. */
  colors?: string[];
  /** A regional style: its colour (red, white, rose, sparkling, orange, any). */
  color?: string;
  /** A regional style: the kind it is filed under (red_wine). */
  kind_key?: string;
  /** A regional style whose colour does not say its kind: the kinds its bottles are, the narrowest last. */
  kind_keys?: string[];
  /** A regional style: the place it is of. */
  region_key?: string;
  /**
   * A regional style: the places whose bottles are read as it, where that is
   * not simply its own place. An empty list says it is read from the name on
   * the label alone.
   */
  read_in_regions?: string[];
  /** A regional style: words on a label that say the bottle is another style of the same place. */
  not_named?: string[];
  /** A regional style: the grapes it is made of. */
  grape_keys?: string[];
  /** A producer: what it is (distillery, winery, blend_brand …). */
  house?: string;
  /** A label word: the row that explains it (생막걸리 → 비살균). */
  explained_by?: string;
  /** A place: its climate. */
  climate?: string;
};

const ORIGIN_WORD: Record<string, string> = {
  material: "원료",
  ripeness: "익힘",
  cask: "통",
  yeast: "효모",
  process: "공정",
  ageing: "숙성",
  added: "첨가",
  nuruk: "누룩",
  surroundings: "환경",
  soil: "땅",
};

/**
 * A level is a step from 1 to 5 where it was collected, and the word for
 * where it stands where it was not. What reads the lines compares by word,
 * so a step is read as its word and kept beside it. Sweetness counts from
 * none (1 is dry), so its second step already says some sweetness is there;
 * every other axis has little of itself at 2.
 */
function levelWord(axis: string, step: number): string {
  if (axis === "sweetness") {
    return step === 1 ? "low" : step <= 3 ? "mid" : "high";
  }
  return step <= 2 ? "low" : step === 3 ? "mid" : "high";
}

function lineOf(axis: string, level: Level): TermTrait | null {
  if (level === null || level === undefined) return null;
  return typeof level === "number"
    ? { level: levelWord(axis, level), step: level }
    : { level };
}

/** A row's taste: its stated levels, its aroma strength among them. */
function tasteOf(
  row: { taste?: Taste; aroma_strength?: Level },
): Record<string, TermTrait> | undefined {
  const out: Record<string, TermTrait> = {};
  for (const [axis, level] of Object.entries(row.taste ?? {})) {
    const line = lineOf(axis, level);
    if (line) out[axis] = line;
  }
  const strength = lineOf("aroma_intensity", row.aroma_strength ?? null);
  if (strength) out.aroma_intensity = strength;
  return Object.keys(out).length ? out : undefined;
}

function aromasOf(
  row: { aromas?: Aromas; always?: string[] },
): TermAroma[] | undefined {
  const out: TermAroma[] = [];
  for (const [origin, keys] of Object.entries(row.aromas ?? {})) {
    for (const key of keys) {
      const aroma: TermAroma = { key };
      if (ORIGIN_WORD[origin]) aroma.source_kind = ORIGIN_WORD[origin];
      if (row.always?.includes(key)) aroma.basis = "production";
      out.push(aroma);
    }
  }
  return out.length ? out : undefined;
}

/** Drops the fields with no value, so a term carries only what it states. */
function stated<T extends Record<string, unknown>>(obj: T): T {
  return Object.fromEntries(
    Object.entries(obj).filter(([, v]) =>
      v !== undefined && v !== null &&
      !(Array.isArray(v) && v.length === 0) &&
      !(typeof v === "object" && !Array.isArray(v) &&
        Object.keys(v as object).length === 0)
    ),
  ) as T;
}

/** The colour of a wine of each kind, which its grapes and its styles are matched by. */
export const COLOR_OF_KIND: Readonly<Record<string, string>> = {
  red_wine: "red",
  white_wine: "white",
  rose_wine: "rose",
  sparkling_wine: "sparkling",
  orange_wine: "orange",
  sweet_white_wine: "white",
  sweet_red_wine: "red",
};

/**
 * Kinds whose regional styles are only their own: a sweet white is no dry
 * Mosel white, and a dry Tokaji Furmint is no 토카이 아수.
 */
export const KINDS_MATCHED_BY_KIND: ReadonlySet<string> = new Set([
  "fortified_wine",
  "sweet_white_wine",
  "sweet_red_wine",
]);

function abvBands(abv: Abv | undefined): AbvBands | undefined {
  return abv?.bounds?.length
    ? { bounds: abv.bounds, source: abv.bounds_from as string }
    : undefined;
}

function drinkTerms(drink: DrinkFile): Term[] {
  const out: Term[] = [];
  const of = [drink.key];
  out.push(stated({
    key: drink.key,
    type: "category",
    names: { ko: drink.ko, en: drink.en },
    abv_bands: abvBands(drink.abv),
  }) as Term);
  for (const kind of drink.kinds) {
    out.push(stated({
      key: kind.key,
      type: "kind",
      parent: kind.parent ?? drink.key,
      categories: of,
      names: stated({
        ko: kind.ko,
        en: kind.en,
        label: kind.label,
        aliases: kind.find,
      }),
      taste: tasteOf(kind),
      aromas: aromasOf(kind),
      label_words: kind.on_labels,
      abv_bands: abvBands(kind.abv),
    }) as Term);
    for (const style of kind.styles) {
      out.push({
        ...stated({
          key: style.key,
          type: "regional_style",
          categories: of,
          names: stated({
            ko: style.ko,
            label: style.label,
            label_patterns: style.find,
          }),
          taste: tasteOf(style),
          aromas: aromasOf(style),
          color: style.color ?? COLOR_OF_KIND[kind.key],
          // The kind the style is a drink of: a place makes a red and a white
          // under one name, and a card's help opens the one it is about.
          kind_key: kind.key,
          // A fortified or sweet wine is matched by its kind, not its colour.
          kind_keys: style.also_of_kinds
            ? [kind.key, ...style.also_of_kinds]
            : KINDS_MATCHED_BY_KIND.has(kind.key)
            ? [kind.key]
            : undefined,
          region_key: style.place ?? undefined,
          not_named: style.find_not,
          grape_keys: style.grapes,
        }) as Term,
        // An empty list is a statement: the style is read from its name alone.
        ...(style.find_in_places
          ? { read_in_regions: style.find_in_places }
          : {}),
      });
    }
  }
  for (const grape of drink.grapes ?? []) {
    out.push(stated({
      key: grape.key,
      type: "grape",
      categories: of,
      names: stated({
        ko: grape.ko,
        label: grape.label,
        label_patterns: grape.find,
      }),
      taste: tasteOf(grape),
      aromas: aromasOf(grape),
      colors: grape.colors,
      label_words: grape.on_labels,
    }) as Term);
  }
  for (const word of drink.label_words) {
    out.push(stated({
      key: word.key,
      type: "label_word",
      categories: of,
      names: stated({ ko: word.ko, label: word.label, aliases: word.find }),
      explained_by: word.explained_by,
    }) as Term);
  }
  return out;
}

const MAKING_PARTS = [
  ["ingredients", "ingredient_type", "ingredient"],
  ["processes", "process_kind", "process"],
  ["maturations", "maturation_kind", "maturation"],
] as const;

function hasEffect(item: TagNode): boolean {
  return item.taste !== undefined || item.aromas !== undefined ||
    item.aroma_strength !== undefined || item.always !== undefined;
}

function makingTerm(
  item: TagNode,
  group: TagGroup,
  itemType: string,
  categories: string[],
  effect: TagNode | undefined,
): Term {
  return stated({
    key: item.key,
    type: itemType,
    parent: group.key,
    categories,
    names: stated({
      ko: item.ko,
      en: item.en,
      label: item.label,
      aliases: item.find,
    }),
    taste: effect ? tasteOf(effect) : undefined,
    aromas: effect ? aromasOf(effect) : undefined,
    label_words: item.on_labels,
  }) as Term;
}

function groupTerm(group: TagGroup, groupType: string): Term {
  return stated({
    key: group.key,
    type: groupType,
    names: stated({ ko: group.ko, en: group.en, aliases: group.find }),
  }) as Term;
}

/**
 * Each making row once: names as the first drink file holds it,
 * what it does as the first drink file that says. The flat list the older
 * card code reads.
 */
function tagTerms(part: string, groupType: string, itemType: string): Term[] {
  const groups = new Map<string, TagGroup>();
  const items = new Map<string, { item: TagNode; group: TagGroup }>();
  const drinksOf = new Map<string, string[]>();
  const effectOf = new Map<string, TagNode>();
  for (const drink of DRINKS) {
    for (const group of drink.making[part] ?? []) {
      if (!groups.has(group.key)) groups.set(group.key, group);
      for (const item of group.items) {
        if (!items.has(item.key)) items.set(item.key, { item, group });
        drinksOf.set(item.key, [...(drinksOf.get(item.key) ?? []), drink.key]);
        if (!effectOf.has(item.key) && hasEffect(item)) {
          effectOf.set(item.key, item);
        }
      }
    }
  }
  const out: Term[] = [];
  for (const group of groups.values()) {
    out.push(groupTerm(group, groupType));
    for (const { item, group: home } of items.values()) {
      if (home.key !== group.key) continue;
      out.push(makingTerm(
        item,
        home,
        itemType,
        drinksOf.get(item.key)!,
        effectOf.get(item.key),
      ));
    }
  }
  return out;
}

function placeTerm(
  node: PlaceNode,
  above: string | null,
  categories: string[],
): Term {
  const term = stated({
    key: node.key,
    type: "region",
    parent: above,
    categories,
    names: stated({ ko: node.ko, en: node.en, aliases: node.aliases }),
    climate: node.climate ?? undefined,
  }) as Term;
  // A country's parent is stated as none, the way every reader expects it.
  if (term.parent === undefined) term.parent = null;
  return term;
}

/** Every place of a drink with the key of the place above it. */
function walkPlaces(
  nodes: PlaceNode[],
  above: string | null,
  visit: (node: PlaceNode, above: string | null) => void,
) {
  for (const node of nodes) {
    visit(node, above);
    walkPlaces(node.places ?? [], node.key, visit);
  }
}

/** Each place once, as the first drink file holds it: the flat list. */
function placeTerms(): Term[] {
  const first = new Map<string, { node: PlaceNode; above: string | null }>();
  const drinksOf = new Map<string, string[]>();
  for (const drink of DRINKS) {
    walkPlaces(drink.places, null, (node, above) => {
      if (!first.has(node.key)) first.set(node.key, { node, above });
      drinksOf.set(node.key, [...(drinksOf.get(node.key) ?? []), drink.key]);
    });
  }
  return [...first.values()].map(({ node, above }) =>
    placeTerm(node, above, drinksOf.get(node.key)!)
  );
}

/** One drink's places and making rows by key, as its file holds them. */
const DRINK_ROWS: ReadonlyMap<
  string,
  { places: Map<string, Term>; making: Map<string, Term> }
> = new Map(DRINKS.map((drink) => {
  const places = new Map<string, Term>();
  walkPlaces(drink.places, null, (node, above) => {
    places.set(node.key, placeTerm(node, above, [drink.key]));
  });
  const making = new Map<string, Term>();
  for (const [part, , itemType] of MAKING_PARTS) {
    for (const group of drink.making[part] ?? []) {
      for (const item of group.items) {
        making.set(
          item.key,
          makingTerm(
            item,
            group,
            itemType,
            [drink.key],
            hasEffect(item) ? item : undefined,
          ),
        );
      }
    }
  }
  return [drink.key, { places, making }];
}));

/**
 * A place as a drink's file holds it: its names, the place above it, and
 * what it says of this drink. Null when the drink has no such place.
 */
export function placeOf(drink: string, key: string): Term | null {
  return DRINK_ROWS.get(drink)?.places.get(key) ?? null;
}

/**
 * An ingredient, process or maturation as a drink's file holds it, with what
 * it does to this drink. Null when the drink has no such row.
 */
export function makingOf(drink: string, key: string): Term | null {
  return DRINK_ROWS.get(drink)?.making.get(key) ?? null;
}

function senseTerms(): Term[] {
  const out: Term[] = [];
  for (const family of SENSE_FAMILIES) {
    out.push(stated({
      key: family.key,
      type: "aroma_family",
      names: { ko: family.ko },
      traits: family.traits,
    }) as Term);
  }
  for (const { word, type, above } of SENSE_ROWS) {
    out.push(stated({
      key: word.key,
      type,
      parent: above ?? undefined,
      names: stated({ ko: word.ko, en: word.en, aliases: word.aliases }),
      traits: word.traits,
    }) as Term);
  }
  for (const trait of SENSE_TRAITS) {
    out.push({
      key: trait.key,
      type: "trait",
      names: { ko: trait.ko },
    });
  }
  return out;
}

/** The senses the taste axes are of. */
function axisTerms(): Term[] {
  return SENSE_AXES.map((axis) =>
    stated({
      key: axis.key,
      type: "axis",
      names: stated({ ko: axis.ko, en: axis.en }),
      traits: axis.traits,
    }) as Term
  );
}

const TERMS: Term[] = [
  ...DRINKS.flatMap(drinkTerms),
  ...placeTerms(),
  ...MAKING_PARTS.flatMap(([part, groupType, itemType]) =>
    tagTerms(part, groupType, itemType)
  ),
  ...axisTerms(),
  ...senseTerms(),
];

/** Every row of the given types, in the dictionary's order; producers are those read so far. */
export function terms(...types: string[]): Term[] {
  const out = TERMS.filter((t) => types.includes(t.type));
  return types.includes("producer")
    ? [...out, ...PRODUCER_TERMS.values()]
    : out;
}

/** A row's name across the dictionary: its type and its key (grape:merlot). */
export const termKey = (term: Pick<Term, "type" | "key">): string =>
  `${term.type}:${term.key}`;

/** Where two rows of one type share a key, the later one is the row. */
const TERM_BY_KEY: ReadonlyMap<string, Term> = new Map(
  TERMS.map((term) => [termKey(term), term]),
);

/** The row of a type and a key, or null. */
export function termByKey(
  type: string,
  key: string | null | undefined,
): Term | null {
  if (type === "producer") return producerByKey(key);
  return (key && TERM_BY_KEY.get(`${type}:${key}`)) || null;
}

/** A kind of drink by its key (red_wine, junmai). */
export function kindByKey(key: string | null | undefined): Term | null {
  return termByKey("kind", key);
}

/** A place's style of a drink by its key (barolo_red). */
export function regionalStyleByKey(
  key: string | null | undefined,
): Term | null {
  return termByKey("regional_style", key);
}

/** A broader search group never supplies the member's identity or sensory profile. */
const GRAPE_GROUPS = new Map<string, string>(
  Object.entries(productRules.grapeGroups),
);

export function grapeGroupOf(key: string): string | null {
  return GRAPE_GROUPS.get(grapeKeyOf(key)) ?? null;
}

/** Only spellings that are interchangeable without knowing the country. */
const GRAPE_OF_OTHER_KEY = new Map<string, string>(
  Object.entries(productRules.grapeAliases),
);

/** A grape by its key (merlot), or by another key the catalog writes it with (shiraz). */
export function grapeByKey(key: string | null | undefined): Term | null {
  return key ? termByKey("grape", grapeKeyOf(key)) : null;
}

/* ------------------------------------------------------------- producers */

// A producer's house style is kept in the database (producer_styles), not in
// the files: there is one for every producer, and it changes with the
// catalog. Whatever reads bottles reads their producers' rows with them and
// hands them here; the lookups below answer from what was handed over.

/** One producer_styles row, with the producer's key. */
export type ProducerStyleRow = {
  producer_key: string;
  category_key: string;
  name_ko: string;
  name_en: string | null;
  style: Omit<ProducerNode, "key" | "ko" | "en">;
};

const PRODUCER_ROWS = new Map<string, ProducerNode>();
const PRODUCER_TERMS = new Map<string, Term>();
const DRINK_ORDER = DRINKS.map((drink) => drink.key);

function producerTerm(node: ProducerNode, drink: string): Term {
  return stated({
    key: node.key,
    type: "producer",
    categories: [drink],
    names: stated({ ko: node.ko, en: node.en }),
    summary: node.summary ?? undefined,
    taste: tasteOf(node),
    aromas: aromasOf(node),
    house: node.kind,
  }) as Term;
}

/**
 * Takes in one producer's rows as read from the database, in place of what
 * was read of it before (none: it has no house style now). A producer of two
 * drinks is one term, as the later drink in the dictionary's order states it.
 */
export function setProducerStyles(
  producerKey: string,
  rows: readonly Omit<ProducerStyleRow, "producer_key">[],
) {
  for (const drink of DRINK_ORDER) {
    PRODUCER_ROWS.delete(`${drink}:${producerKey}`);
  }
  PRODUCER_TERMS.delete(producerKey);
  for (const row of rows) {
    PRODUCER_ROWS.set(`${row.category_key}:${producerKey}`, {
      ...row.style,
      key: producerKey,
      ko: row.name_ko,
      ...(row.name_en ? { en: row.name_en } : {}),
      summary: row.style.summary ?? null,
    });
  }
  const drinks = DRINK_ORDER.filter((d) =>
    PRODUCER_ROWS.has(`${d}:${producerKey}`)
  );
  const last = drinks[drinks.length - 1];
  if (last) {
    PRODUCER_TERMS.set(
      producerKey,
      producerTerm(PRODUCER_ROWS.get(`${last}:${producerKey}`)!, last),
    );
  }
}

/** A producer by its key (laphroaig), among those read. */
export function producerByKey(key: string | null | undefined): Term | null {
  return (key && PRODUCER_TERMS.get(key)) || null;
}

/** A place by its key (fr_bourgogne). */
export function regionByKey(key: string | null | undefined): Term | null {
  return termByKey("region", key);
}

/** An ingredient by its key (glutinous_rice). */
export function ingredientByKey(key: string | null | undefined): Term | null {
  return termByKey("ingredient", key);
}

/** A cask or a way of making by its key (sherry_cask, pot_still). */
export function caskOrMethodByKey(
  key: string | null | undefined,
): Term | null {
  return termByKey("maturation", key) ?? termByKey("process", key);
}

/** The drinks the dictionary has a file for, in its own order: wine, whisky, sake, korean_traditional. */
export function drinkKeys(): string[] {
  return DRINKS.map((drink) => drink.key);
}

/** The Korean name of a drink (와인, 한국 전통주). */
export function drinkName(key: string): string | null {
  return fileOf(key)?.ko ?? null;
}

/** A name without what the dictionary adds in brackets: 산지오베제(키안티·브루넬로) is 산지오베제. */
export function plainName(name: string): string {
  return name.replace(/\s*\([^)]*\)/g, "").trim();
}

const KIND_KEY_BY_NAME: ReadonlyMap<string, string> = new Map(
  terms("kind").map((t) => [t.names.ko, t.key]),
);

/** The key of the kind a Korean name names (레드 와인 → red_wine), or null. */
export function kindKeyByName(name: string | null | undefined): string | null {
  return (name && KIND_KEY_BY_NAME.get(name)) || null;
}

/** The aromas a cask or a way of making always leaves (피트 처리 맥아 → 연기), not only often. */
export function sureAromasOf(caskOrMethodKey: string): string[] {
  return (caskOrMethodByKey(caskOrMethodKey)?.aromas ?? [])
    .filter((aroma) => aroma.basis === "production").map((aroma) => aroma.key);
}

/* ---------------------------------------------------------------- places */

/** A place, then each place above it, up to its country. Empty for an unknown key. */
export function regionsUpFrom(key: string | null | undefined): Term[] {
  const out: Term[] = [];
  for (
    let term = regionByKey(key);
    term && !out.includes(term);
    term = regionByKey(term.parent)
  ) out.push(term);
  return out;
}

/** A drink's place as its own file holds it, then each place above it, up to its country. */
export function placesUpFrom(drink: string, key: string | null): Term[] {
  const out: Term[] = [];
  for (
    let term = key ? placeOf(drink, key) : null;
    term && !out.includes(term);
    term = term.parent ? placeOf(drink, term.parent) : null
  ) out.push(term);
  return out;
}

const nameWithLatin = ({ ko, en }: Term["names"]) => en ? `${ko}(${en})` : ko;

/**
 * A bottle's region line, from below its country down to the place:
 * '부르고뉴(Bourgogne) > 샤블리(Chablis)'. The country is left out, as the
 * bottle carries its country code; a country's own key has no line.
 */
export function regionPath(key: unknown): string | null {
  if (typeof key !== "string") return null;
  const below = regionsUpFrom(key).filter((term) => term.parent);
  return below.length
    ? below.reverse().map((term) => nameWithLatin(term.names)).join(" > ")
    : null;
}

const REGION_NAMES: ReadonlySet<string> = new Set(
  terms("region").map((t) => plainName(t.names.ko)),
);

/** Whether the dictionary keeps a place of that name (보르도, 스페이사이드). */
export function isRegionName(name: string): boolean {
  return REGION_NAMES.has(name);
}

/* ---------------------------------------------------------- usual aromas */

/** What an aroma usually comes from in a kind of drink, with the kind's name; null where the dictionary says none. */
export function usualAromaOf(
  kindKey: string | null | undefined,
  aroma: string,
): (UsualAroma & { kind: string }) | null {
  for (const file of DRINKS) {
    const kind = kindRow(file.key, kindKey ?? null);
    const usual = kind?.aromas_usually?.[aroma];
    if (kind) return usual ? { ...usual, kind: kind.ko } : null;
  }
  return null;
}

/* ------------------------------------------------- a drink's rows in full */

// The card's evidence weighs a bottle against its own drink's file and reads
// what a term leaves out (how a grape is in a warmer place, a distillery's
// peat, what two rows do together). These give those rows, found by key the
// same way the terms above are.

export type {
  AgeNode,
  Aromas,
  AromasHow,
  CardMaySay,
  GrainRecipeNode,
  GrapeNode,
  KindNode,
  LabelWordNode,
  Level,
  ProducerNode,
  Relation,
  Strength,
  StyleNode,
  TagNode,
} from "./files.ts";

const fileOf = (drink: string | null | undefined): DrinkFile | null =>
  DRINKS.find((d) => d.key === drink) ?? null;

/** Resolve an exact synonym while preserving a named cultivar and unresolved raw keys. */
export function grapeKeyOf(key: string): string {
  return GRAPE_OF_OTHER_KEY.get(key) ?? key;
}

/** A kind of a drink as its file holds it (red_wine of wine). */
export function kindRow(drink: string, key: string | null): KindNode | null {
  return fileOf(drink)?.kinds.find((k) => k.key === key) ?? null;
}

/** A regional style of a drink as its file holds it (barolo_red of wine). */
export function styleRow(drink: string, key: string | null): StyleNode | null {
  if (!key) return null;
  for (const kind of fileOf(drink)?.kinds ?? []) {
    const style = kind.styles.find((s) => s.key === key);
    if (style) return style;
  }
  return null;
}

/** A grape of a drink as its file holds it, by its key or another the catalog writes it with. */
export function grapeRow(drink: string, key: string | null): GrapeNode | null {
  if (!key) return null;
  const own = grapeKeyOf(key);
  return (fileOf(drink)?.grapes ?? []).find((g) => g.key === own) ?? null;
}

/** A producer of a drink as its database row holds it, by the key the catalog links the bottle to. */
export function producerRow(
  drink: string,
  key: string | null,
): ProducerNode | null {
  if (!key) return null;
  return PRODUCER_ROWS.get(`${drink}:${key}`) ?? null;
}

/** Of a drink's producers that state a level on an axis, how many stand high (4–5), low (1–2) and in all. */
export type HouseSpread = {
  category_key: string;
  axis: string;
  high: number;
  low: number;
  all_count: number;
};

let HOUSE_SPREADS: readonly HouseSpread[] = [];

/** Takes in the counts of house styles across all producers, as the database keeps them. */
export function rememberHouseSpreads(rows: readonly HouseSpread[]) {
  HOUSE_SPREADS = rows;
}

/** The counts of house styles last read. */
export function houseSpreads(): readonly HouseSpread[] {
  return HOUSE_SPREADS;
}

/** An ingredient, process or maturation of a drink as its file holds it, with the part it is of (maturations). */
export function makingRow(
  drink: string,
  key: string,
): { item: TagNode; part: string } | null {
  for (const [part, groups] of Object.entries(fileOf(drink)?.making ?? {})) {
    for (const group of groups) {
      const item = group.items.find((i) => i.key === key);
      if (item) return { item, part };
    }
  }
  return null;
}

/** The group a making row of a drink is in (maturation_vessel, wood_species). */
export function makingGroupOf(drink: string, key: string): string | null {
  for (const groups of Object.values(fileOf(drink)?.making ?? {})) {
    for (const group of groups) {
      if (group.items.some((i) => i.key === key)) return group.key;
    }
  }
  return null;
}

/** The age band of a drink's kind that the years fall in (a whisky of 12 years). */
export function ageRow(
  drink: string,
  kind: string | null,
  years: number | null,
): AgeNode | null {
  if (years === null || !kind) return null;
  return (fileOf(drink)?.ages ?? []).find((a) =>
    a.kinds.includes(kind) &&
    (a.years[0] === null || years >= a.years[0]) &&
    (a.years[1] === null || years <= a.years[1])
  ) ?? null;
}

/** A name as a row's words are looked for in it: in lower case, without spaces. */
const folded = (text: string) => text.toLowerCase().replace(/\s+/g, "");

/**
 * The grain recipe of a bottle's brand line: the first row of the drink's
 * file that names the bottle's maker and kind and fits its name.
 */
export function grainRecipeRow(
  drink: string,
  bottle: { name: string; kind: string | null; maker: string | null },
): GrainRecipeNode | null {
  const { kind, maker } = bottle;
  if (!kind || !maker) return null;
  const name = folded(bottle.name);
  const named = (word: string) => name.includes(folded(word));
  return (fileOf(drink)?.grain_recipes ?? []).find((row) =>
    row.makers.includes(maker) && row.kinds.includes(kind) &&
    (!row.find || row.find.some(named)) && !(row.not ?? []).some(named)
  ) ?? null;
}

/** Every label word of a drink, as its file holds them. */
export function labelWordRows(drink: string): readonly LabelWordNode[] {
  return fileOf(drink)?.label_words ?? [];
}

/** Every grape of a drink, as its file holds them. */
export function grapeRows(drink: string): readonly GrapeNode[] {
  return fileOf(drink)?.grapes ?? [];
}

/** What two rows of a drink do together, or one past an age or a strength. */
export function relationRows(drink: string): readonly Relation[] {
  return fileOf(drink)?.relations ?? [];
}

/* -------------------------------------------------- research of a cause */

type Researched = {
  how: string;
  process?: string;
  why?: string;
  reason?: string;
  side?: "high" | "low" | "mid";
};

const MADE = CAUSES.made as unknown as Readonly<
  Record<string, Record<string, Record<string, Researched>>>
>;
const DENIED = CAUSES.denied as unknown as Readonly<
  Record<string, Record<string, Record<string, string>>>
>;

/** What the research found a row (a table and a key) does to one taste, or null where it found nothing. */
export function researchedMaking(
  table: string,
  key: string,
  axis: string,
): Researched | null {
  return MADE[table]?.[key]?.[axis] ?? null;
}

/** Whether the research found that a row does not make one taste. */
export function researchedNotMaking(
  table: string,
  key: string,
  axis: string,
): boolean {
  return DENIED[table]?.[key]?.[axis] !== undefined;
}

/* -------------------------------------------------------------- strength */

/** The usual strength of a kind, lowest to highest, or of its drink where the kind states none. */
export function usualAbvRange(
  drink: string,
  kindKey: string | null,
): number[] | null {
  return kindRow(drink, kindKey)?.abv?.range ?? fileOf(drink)?.abv?.range ??
    null;
}

/* ------------------------------------------------- rows a label names */

/** The drink a kind is of (red_wine → wine), or null for no kind of the four. */
export function drinkOfKind(kind: string): string | null {
  return DRINKS.find((d) => d.kinds.some((k) => k.key === kind))?.key ?? null;
}

/**
 * A name as label words are compared with it: a name in Latin letters as its
 * run of plain lower-case words (accents dropped), at least three letters
 * long; a name in another script as it is written.
 */
function labelKey(name: string | null | undefined): string | null {
  const text = (name ?? "").trim();
  if (!text) return null;
  const plain = text.normalize("NFKD").replace(/\p{M}/gu, "");
  if (/\P{ASCII}/u.test(plain)) return text;
  const words = plain.toLowerCase().replace(/[^a-z0-9]+/g, " ").trim();
  return words.length >= 3 ? words : null;
}

type NamedRow = {
  field: "region" | "grape" | "ingredient" | "process";
  key: string;
  depth: number;
};

/** Every row of a drink a label can name, by each of its names. */
const LABEL_NAMES = new Map<string, Map<string, NamedRow[]>>(
  DRINKS.map((drink) => {
    const names = new Map<string, NamedRow[]>();
    const add = (name: string | null | undefined, row: NamedRow) => {
      const key = labelKey(name);
      if (key) names.set(key, [...(names.get(key) ?? []), row]);
    };
    const visit = (nodes: PlaceNode[], depth: number) => {
      for (const node of nodes) {
        for (const name of [node.en, node.ko, ...(node.aliases ?? [])]) {
          add(name, { field: "region", key: node.key, depth });
        }
        visit(node.places ?? [], depth + 1);
      }
    };
    visit(drink.places, 0);
    for (const grape of drink.grapes ?? []) {
      for (
        const name of [
          grape.label,
          grape.ko,
          ...(grape.find ?? []),
          ...(grape.on_labels ?? []),
        ]
      ) {
        add(name, { field: "grape", key: grape.key, depth: 0 });
      }
    }
    if (drink.key === "wine") {
      for (
        const [spelling, member] of Object.entries(productRules.grapeLabelKeys)
      ) {
        const key = labelKey(spelling)!;
        const other = (names.get(key) ?? []).filter((row) =>
          row.field !== "grape"
        );
        // A bare appellation (Lambrusco di Sorbara) does not state the grape.
        if (member && !other.some((row) => row.field === "region")) {
          other.push({ field: "grape", key: member, depth: 0 });
        }
        // An empty match consumes an unresolved name, including its shorter hints.
        names.set(key, other);
      }
    }
    for (const [part, groups] of Object.entries(drink.making ?? {})) {
      const field = part === "ingredients" ? "ingredient" : "process";
      for (const item of groups.flatMap((g) => g.items)) {
        const ex = item.en?.match(/^ex-(.+)$/i)?.[1];
        for (
          const name of [
            item.en,
            item.label,
            ...(item.find ?? []),
            ...(item.on_labels ?? []),
            ex,
          ]
        ) {
          add(name, { field, key: item.key, depth: 0 });
        }
      }
    }
    return [drink.key, names];
  }),
);

const wineNames = LABEL_NAMES.get("wine")!;
const longestWineName = Math.max(
  ...Array.from(wineNames.keys(), (key) => key.split(" ").length),
);

/** Read each wine phrase once so a shorter sibling can follow a longer name. */
function winePhrases(key: string) {
  const parts = key.split(" ");
  const hits: NamedRow[] = [];
  for (let start = 0; start < parts.length; start++) {
    for (
      let end = Math.min(parts.length, start + longestWineName);
      end > start;
      end--
    ) {
      const rows = wineNames.get(parts.slice(start, end).join(" "));
      if (rows) {
        hits.push(...rows);
        start = end - 1;
        break;
      }
    }
  }
  return hits;
}

/** Wine names may contain both Korean text and Latin grape spellings. */
function latinWineRows(name: string): NamedRow[] {
  const latin = name.normalize("NFKD").replace(/\p{M}/gu, "").replace(
    /\P{ASCII}+/gu,
    " ",
  );
  const key = labelKey(latin);
  return key ? winePhrases(key) : [];
}

export function latinWineGrapes(name: string): Set<string> {
  return new Set(
    latinWineRows(name).filter((r) => r.field === "grape").map((r) => r.key),
  );
}

/** A translated group name on a label is not a second grape. Never filter a stated blend here. */
export function labelGrapes(keys: string[]): string[] {
  const parents = new Set(keys.map(grapeGroupOf));
  return keys.filter((key) => !parents.has(key));
}

/** The making rows every bottle of a drink is made with, which tell no bottle apart. */
export function givenMaking(
  drink: string,
): { ingredients: string[]; processes: string[] } {
  const out = { ingredients: [] as string[], processes: [] as string[] };
  for (const [part, groups] of Object.entries(fileOf(drink)?.making ?? {})) {
    for (const item of groups.flatMap((g) => g.items)) {
      if (item.given) {
        (part === "ingredients" ? out.ingredients : out.processes).push(
          item.key,
        );
      }
    }
  }
  return out;
}

/**
 * The rows of a drink that words printed on a label name: the narrowest
 * place among them, the grapes and the making, each in the order printed.
 * In each word the longest runs of words that are a name count.
 */
export function rowsNamedOnLabel(drink: string, words: readonly string[]): {
  region_key: string | null;
  grape_keys: string[];
  ingredient_keys: string[];
  process_keys: string[];
} {
  const names = LABEL_NAMES.get(drink) ?? new Map<string, NamedRow[]>();
  const found: NamedRow[] = [];
  for (const word of words) {
    const key = labelKey(word);
    if (!key) continue;
    if (!/^[a-z0-9 ]+$/.test(key)) {
      const exact = names.get(key);
      if (exact) found.push(...exact);
      else if (drink === "wine") found.push(...latinWineRows(word));
      continue;
    }
    if (drink === "wine") {
      found.push(...winePhrases(key));
      continue;
    }
    const parts = key.split(" ");
    for (let n = parts.length; n > 0; n--) {
      const hits = [];
      for (let start = 0; start + n <= parts.length; start++) {
        hits.push(
          ...(names.get(parts.slice(start, start + n).join(" ")) ?? []),
        );
      }
      if (hits.length) {
        found.push(...hits);
        break;
      }
    }
  }
  const keys = (
    field: NamedRow["field"],
  ) => [...new Set(found.filter((r) => r.field === field).map((r) => r.key))];
  const places = found.filter((r) => r.field === "region");
  const deepest = places.reduce<NamedRow | null>(
    (best, r) => !best || r.depth > best.depth ? r : best,
    null,
  );
  return {
    region_key: deepest?.key ?? null,
    grape_keys: drink === "wine" ? labelGrapes(keys("grape")) : keys("grape"),
    ingredient_keys: keys("ingredient"),
    process_keys: keys("process"),
  };
}
