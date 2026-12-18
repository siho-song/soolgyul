// The dictionary's files as they are written (catalog/dictionary): one file
// per drink, holding all about that drink (its kinds, styles, grapes,
// label words, places and making; its producers are in the database), and the words for what is
// sensed, which every drink shares. A row holds values and links to other
// rows by key. A place or a making row two drinks share sits in both files
// under one key, with the same names; what it says of each drink is that
// drink's own.
//
// Only the dictionary folder reads the files. Everything else asks
// dictionary.ts, aromas.ts and term_help.ts, which find every row by its key;
// the card's evidence reads a drink's rows in full through dictionary.ts too.
// causes.json holds the research of what a row does to a taste.
import wine from "../../../../../catalog/dictionary/wine.json" with {
  type: "json",
};
import whisky from "../../../../../catalog/dictionary/whisky.json" with {
  type: "json",
};
import sake from "../../../../../catalog/dictionary/sake.json" with {
  type: "json",
};
import koreanTraditional from "../../../../../catalog/dictionary/korean_traditional.json" with {
  type: "json",
};
import sensesFile from "../../../../../catalog/dictionary/senses.json" with {
  type: "json",
};
import causesFile from "../../../../../catalog/dictionary/causes.json" with {
  type: "json",
};

export type Level = number | string | null;
export type Taste = Record<string, Level>;
export type Aromas = Record<string, string[]>;

/**
 * How the aromas of one origin come about, as the words stand before
 * 향이에요: one phrase for the origin, or one for each aroma where the reason
 * differs (호두 is of the air, 향신료 of the years). Of a grape, a place, a
 * kind or a house, what follows its name (**샤르도네** 와인이 + 유산균 발효를
 * 거치면서 우유나 버터처럼 고소해진); of a cask, a way of making or a label
 * word, the whole of it. The wording is the user's (2026-11-26).
 *
 * Where the phrases are one for each aroma, a key is the row's word or the
 * wider aroma a reader picks (미네랄 for the row's 요오드), and the picked
 * one is read first. An empty phrase tells nothing of the aroma. `{술}` in a
 * phrase is where the name stands, for words that do not follow 와인이
 * (… 포도로 빚은 {술}의).
 */
export type AromasHow = Record<string, string | Record<string, string>>;

/**
 * What an aroma of a kind usually comes from, before 향이에요 (res/1_341.md,
 * 2_214.md, 3_151.md, 2026-11-28): said of a bottle whose own rows tell
 * nothing of the aroma, as {종류}의 ○○ 향은 보통 … 향이에요. Beside the words
 * stands what a bottle's own facts may say against them.
 */
export type UsualAroma = {
  from: string;
  /** The casks the words name: not said of a bottle that names casks of its own and none of these. */
  casks?: string[];
  /** The place the words are of: not said of a bottle from elsewhere. */
  under?: string;
  /** Facts that make the words untrue: a process, an ingredient, or a climate as climate:cool. */
  unless?: string[];
};

export type Axis = {
  key: string;
  ko: string;
  asked_as?: string;
  only_for?: Record<string, string[]>;
  steps: string[];
};

export type Abv = { bounds?: number[]; range?: number[]; bounds_from?: string };

export type StyleNode = {
  key: string;
  ko: string;
  label?: string;
  place: string | null;
  find?: string[];
  find_not?: string[];
  find_in_places?: string[];
  color?: string;
  also_of_kinds?: string[];
  grapes: string[];
  grapes_by_rule?: boolean;
  making: string[];
  /** The making the style's own rules require of every bottle (Champagne's second fermentation in the bottle); the rest is what its wines usually have. */
  making_by_rule?: string[];
  taste?: Taste;
  aroma_strength?: Level;
  aromas?: Aromas;
  aromas_how?: AromasHow;
  /** The grapes its fruit aromas are of, where they are one grape's (아콩카구아's are its Sauvignon Blanc's). */
  aromas_of?: string[];
  replaces_aromas?: string[];
};

export type KindNode = {
  key: string;
  ko: string;
  en?: string;
  /** The kind of the same drink the rules place it inside: port in fortified wine, Tennessee whiskey in bourbon. */
  parent?: string;
  label?: string;
  /** Other names it goes by. */
  find?: string[];
  /** Words its bottles print that are not its name (demi-sec on a sparkling wine). */
  on_labels?: string[];
  abv?: Abv;
  taste?: Taste;
  aroma_strength?: Level;
  aromas?: Aromas;
  aromas_how?: AromasHow;
  /** What each aroma usually comes from in a bottle of the kind, by the aroma a reader picks. */
  aromas_usually?: Record<string, UsualAroma>;
  /** Why it tastes so, in a sentence or two. */
  why?: string;
  styles: StyleNode[];
};

export type GrapeNode = {
  key: string;
  ko: string;
  /** Other keys the catalog writes the same grape with (touriga, macabeu). */
  also_keys?: string[];
  label?: string;
  find?: string[];
  on_labels?: string[];
  colors?: string[];
  styles?: string[];
  abv?: Abv;
  taste?: Taste;
  aroma_strength?: Level;
  aromas?: Aromas;
  aromas_how?: AromasHow;
  replaces_aromas?: string[];
  /** Why it tastes so, in a sentence or two. */
  why?: string;
  /** What it is like from a cooler and from a warmer place. */
  by_climate?: {
    cooler: string;
    warmer: string;
    strength: Strength;
    line: string;
    /** The climate its warmer side begins at; "warm" unless said. */
    warmer_from?: string;
  };
};

export type Strength = "strong" | "mid" | "weak";

/**
 * What two things a bottle has do together (two casks, two grapes of a
 * blend, a kind and what it is made of), or what one thing does past an age
 * or a strength, or on some kinds.
 */
export type Relation = {
  /** The rows it is of, by key: making rows, grapes, kinds. */
  of: string[];
  /** support, mask, oppose, contrast. */
  how: string[];
  /** The axes it speaks of. */
  on: string[];
  strength: Strength;
  effect: string;
  when?: string;
  age_from?: number;
  abv_from?: number;
  kinds?: string[];
  line: string;
};

export type ProducerNode = {
  key: string;
  ko: string;
  en?: string;
  kind?: string;
  country?: string;
  region?: string;
  summary: string | null;
  peat?: string | null;
  /** An independent bottler or a blending house: not a cause of a taste. */
  bottler?: boolean;
  house_casks?: string[];
  taste?: Taste;
  aroma_strength?: Level;
  aromas?: Aromas;
  aromas_how?: AromasHow;
  /** Why the maker's bottles taste so: its house style. */
  why?: string;
};

export type LabelWordNode = {
  key: string;
  ko: string;
  label?: string;
  find?: string[];
  explained_by?: string;
  /** The kinds the word means this in (섹 is dry on a still wine, off-dry on a sparkling one). */
  kinds?: string[];
  /** A grade of the grapes' ripeness at harvest (Kabinett), not of the wine's sugar. */
  ripeness_grade?: boolean;
  /** Names the word stands inside without meaning it: a place, a winery or a brand (드라이 크릭, 돌체 & 가바나). */
  not_in?: string[];
  /**
   * Where the sweetness a wine's word tells of comes from: the grapes' sugar
   * was concentrated (late harvest, noble rot, frozen or dried grapes), the
   * word is a term for how much sugar is left, sugar was added at bottling
   * (a sparkling wine's dosage), or spirit stopped the fermentation.
   */
  sweetness_from?: "concentration" | "term" | "dosage" | "fortification";
  taste?: Taste;
  aromas?: Aromas;
  aromas_how?: AromasHow;
  /** Why a bottle with the word tastes so. */
  why?: string;
};

/** A whisky's age band and what the years change against its kind. */
export type AgeNode = {
  key: string;
  ko: string;
  kinds: string[];
  years: [number | null, number | null];
  taste_change?: Record<string, "up" | "down" | "same">;
  aromas_more?: string[];
  aromas_less?: string[];
};

/**
 * The grain recipe of a maker's bottles: what stands beside the corn in a
 * bourbon (밀, 호밀 조금, 호밀 많이). One maker may make more than one, so a
 * row can ask for a word of the brand line in the bottle's name. The rows
 * are read in order and the first that fits a bottle speaks of it; a bottle
 * no row fits has no recipe written.
 */
export type GrainRecipeNode = {
  /** The makers whose bottles it is of, by the key the catalog links a bottle to. */
  makers: string[];
  kinds: string[];
  /** Words of a bottle's name that tell the brand line; none where every bottle of the makers is made so. */
  find?: string[];
  /** Words of a name that take the bottle out of the row (another recipe, or one nobody stated). */
  not?: string[];
  recipe: "wheated" | "traditional" | "high_rye";
  /** The share of rye, or of wheat, in percent as it was researched: one number, or the range it is believed to lie in. */
  rye?: number | [number, number];
  wheat?: number;
};

export type DrinkFile = {
  key: string;
  ko: string;
  en: string;
  abv: Abv;
  kinds: KindNode[];
  grapes?: GrapeNode[];
  label_words: LabelWordNode[];
  ages?: AgeNode[];
  grain_recipes?: GrainRecipeNode[];
  /** The places its bottles come from, with the places above them. */
  places: PlaceNode[];
  /** Its ingredients, processes and maturations, by part. */
  making: Record<string, TagGroup[]>;
  relations?: Relation[];
};

export type PlaceNode = {
  key: string;
  ko: string;
  en?: string;
  aliases?: string[];
  climate?: string | null;
  places?: PlaceNode[];
};

export type TagNode = {
  key: string;
  ko: string;
  en?: string;
  label?: string;
  find?: string[];
  on_labels?: string[];
  stage?: string;
  /** What it does to this drink. */
  taste?: Taste;
  aroma_strength?: Level;
  aromas?: Aromas;
  aromas_how?: AromasHow;
  /** The aromas the making always leaves, among its aromas. */
  always?: string[];
  /** Every bottle of the drink is made so: it tells no bottle from another. */
  given?: boolean;
  /** Why it tastes so, in a sentence or two. */
  why?: string;
  /**
   * The tastes (gauge axes) and aromas a card may name this row as giving,
   * beyond what `why` says. The row's help text is in the database
   * (help_texts.ts) and decides nothing on a card.
   */
  card_may_say?: CardMaySay;
};

export type CardMaySay = { tastes?: string[]; aromas?: string[] };

export type TagGroup = {
  key: string;
  ko: string;
  en?: string;
  find?: string[];
  items: TagNode[];
};

export type Pending = { label: string; reason: string };

export type Choice = {
  order: number;
  group: string;
  said_of?: string[];
  found_by?: string[];
};

export type WordNode = {
  key: string;
  ko: string;
  en?: string;
  aliases?: string[];
  traits?: string[];
  said_of?: string[];
  choice?: Choice;
  search?: string[];
  search_related?: string[];
  shown_as?: string | null;
  pending?: Pending;
  old_keys?: string[];
  meaning_only?: boolean;
  words?: WordNode[];
};

export type FamilyNode = {
  key: string;
  ko: string;
  of: "descriptor" | "texture" | "finish_character";
  kind?: string;
  /** The word a card's name calls an aroma family by (프루티, 우디). */
  name_word?: string;
  traits?: string[];
  pending?: Pending;
  words: WordNode[];
};

export type SensesFile = {
  choice: {
    version: string;
    taxonomy_version: string;
    groups: { key: string; ko: string }[];
  };
  /** The senses a drink's taste axes are of: their own name and what they are. */
  axes: {
    key: string;
    ko: string;
    en?: string;
    traits?: string[];
  }[];
  families: FamilyNode[];
  words_of_no_family: Record<string, WordNode[]>;
  traits: { key: string; ko: string }[];
};

export const DRINKS = [
  wine,
  whisky,
  sake,
  koreanTraditional,
] as unknown as DrinkFile[];
export const SENSES = sensesFile as unknown as SensesFile;
export const CAUSES = causesFile as unknown as {
  made: unknown;
  denied: unknown;
};

/** A drink's file as it is, for the tests that check the files themselves. */
export function drinkFile(key: string): DrinkFile | null {
  return DRINKS.find((d) => d.key === key) ?? null;
}
