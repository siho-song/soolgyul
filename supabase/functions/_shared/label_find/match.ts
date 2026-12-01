// Ranks the drinks a label photo may show and says how sure the first is.
//
// The catalog answers the words read with the drinks whose name words look
// like them ([LabelCandidate]); the line search ([searchCatalogByPhoto])
// answers what it made of the label. For each drink this measures what the
// label shows of it (its rare name words read exactly or a few letters off,
// its producer, place, grapes, age, kind, what the line search made of it)
// and a learned ranker orders the drinks; a learned decision then says
// whether the first is sure, its brand alone is, or neither. Both were
// learned from labelled photos with these same measures
// (catalog/label_find/match_model.json, written by
// tools/label_bench/match/train.py).
import model from "../../../../catalog/label_find/match_model.json" with {
  type: "json",
};
import tables from "../../../../catalog/label_find/match_tables.json" with {
  type: "json",
};
import {
  compareNum,
  compareText,
  dartLower,
  dartRound,
  dartSort,
} from "./dart.ts";
import type { LabelCandidate, LabelDrink } from "./drink.ts";
import type { ReadLine } from "./layout.ts";
import {
  type LabelCatalog,
  type LabelFind,
  type PhotoSearch,
} from "./line_search.ts";

const CHAR_FOLDS = new Map<number, string>(
  Object.entries(tables.char_folds as Record<string, string>).map((
    [code, folded],
  ) => [Number(code), folded]),
);
const KIND_WORDS = new Set<string>(tables.kind_words);
const GRAPE_NAMES = new Map<string, string[]>(
  Object.entries(tables.grape_names as Record<string, string[]>),
);

const RANKER_FEATURES: string[] = model.ranker_features;
const RANKER_RELATIVE: string[] = model.ranker_relative;
const RANKER_BASELINE: number = model.ranker_baseline;
const RANKER_TREES: number[][] = model.ranker_trees;
const SURE_MEAN: number[] = model.sure_mean;
const SURE_SCALE: number[] = model.sure_scale;
const SURE_WEIGHTS: number[] = model.sure_weights;
const SURE_BIAS: number = model.sure_bias;
const SURE_THRESHOLD: number = model.sure_threshold;

/**
 * What the line search made of the label: the drinks one search found,
 * likeliest first, and whether it showed them first, called the first sure,
 * or found a brand without its bottle.
 */
export type LineFind = {
  /** The drinks' Korean names, years left off. */
  names: string[];
  first?: boolean;
  sure?: boolean;
  tied?: boolean;
};

export type LabelMatchState = "sure" | "brand" | "unsure" | "none";

export type LabelMatch = {
  /** One a drink (its years are one drink), likeliest first. */
  drinks: LabelDrink[];
  state: LabelMatchState;
  /** How likely the first drink is the one, 0 to 1. */
  sureness: number;
};

export const NO_MATCH: LabelMatch = { drinks: [], state: "none", sureness: 0 };

// --- folding -------------------------------------------------------------

const NOT_KEPT = /[^0-9a-z぀-ヿ㐀-鿿가-힣]+/g;
const YEAR_AT_END = /\s+(?:19|20)\d\d$/;

function isMark(rune: number): boolean {
  return (rune >= 0x300 && rune <= 0x36f) ||
    (rune >= 0x1ab0 && rune <= 0x1aff) ||
    (rune >= 0x1dc0 && rune <= 0x1dff) ||
    (rune >= 0x20d0 && rune <= 0x20ff) ||
    (rune >= 0xfe20 && rune <= 0xfe2f) ||
    rune === 0x3099 ||
    rune === 0x309a;
}

/**
 * [text] as the match compares it, as the catalog search folds it: lower
 * case, accents and voicing marks off, apostrophes dropped, anything but
 * letters and digits one space.
 */
export function labelMatchFold(text: string): string {
  let out = "";
  for (const char of text) {
    const rune = char.codePointAt(0)!;
    const folded = CHAR_FOLDS.get(rune);
    if (folded !== undefined) {
      out += folded;
    } else if (!isMark(rune)) {
      out += dartLower(char);
    }
  }
  return out.replaceAll("’", "").replaceAll("'", "").replace(NOT_KEPT, " ")
    .trim();
}

export function labelMatchWords(text: string): string[] {
  const folded = labelMatchFold(text);
  return folded === "" ? [] : folded.split(" ");
}

/** A drink's name as one drink: its years are the same drink. */
export const drinkOfName = (name: string) =>
  name.trim().replace(YEAR_AT_END, "");

// --- reading -------------------------------------------------------------

type Token = { word: string; height: number };

const heightKey = (height: number) => dartRound(height * 10000);

/** Each word read, and each two neighbouring words written as one, with the height of its line. */
function tokensOf(lines: readonly ReadLine[]): Token[] {
  const tokens: Token[] = [];
  for (const line of lines) {
    const words = labelMatchWords(line.text);
    const height = heightKey(line.height);
    for (let j = 0; j < words.length; j++) {
      tokens.push({ word: words[j], height });
      if (j + 1 < words.length) {
        tokens.push({ word: words[j] + words[j + 1], height });
      }
    }
  }
  return tokens;
}

const DIGITS = /^\d+$/;

/** The words to ask the catalog with: those of three letters or more that are not numbers, once each. */
export function labelMatchQueryWords(lines: readonly ReadLine[]): string[] {
  const out = new Set<string>();
  for (const token of tokensOf(lines)) {
    if (token.word.length < 3 || DIGITS.test(token.word)) continue;
    out.add(token.word);
    if (out.size === 120) break;
  }
  return [...out];
}

// --- comparing words -----------------------------------------------------

/** Letters a text reader takes for one another: compared after this, a swap between them costs nothing. */
const OCR_SAME = new Map<string, string>([
  ["0", "o"],
  ["q", "o"],
  ["d", "o"],
  ["1", "i"],
  ["l", "i"],
  ["j", "i"],
  ["!", "i"],
  ["|", "i"],
  ["5", "s"],
  ["8", "b"],
  ["6", "g"],
  ["c", "e"],
  ["u", "v"],
  ["y", "v"],
  ["k", "x"],
  ["h", "n"],
  ["f", "t"],
  ["z", "2"],
]);

function ocrCanon(word: string): string {
  const joined = word.replaceAll("rn", "m").replaceAll("vv", "w")
    .replaceAll("cl", "d");
  let out = "";
  for (const char of joined) out += OCR_SAME.get(char) ?? char;
  return out;
}

function levenshtein(a: string, b: string): number {
  if (a === b) return 0;
  if (a.length === 0) return b.length;
  if (b.length === 0) return a.length;
  let previous = Array.from({ length: b.length + 1 }, (_, i) => i);
  let current = new Array<number>(b.length + 1).fill(0);
  for (let i = 1; i <= a.length; i++) {
    current[0] = i;
    for (let j = 1; j <= b.length; j++) {
      const cost = a.charCodeAt(i - 1) === b.charCodeAt(j - 1) ? 0 : 1;
      current[j] = Math.min(
        Math.min(current[j - 1] + 1, previous[j] + 1),
        previous[j - 1] + cost,
      );
    }
    [previous, current] = [current, previous];
  }
  return previous[b.length];
}

function likeness(a: string, b: string): number {
  const longest = Math.max(a.length, b.length);
  return longest === 0 ? 1 : 1 - levenshtein(a, b) / longest;
}

/** The least likeness a read word must have to a name word to count as one a few letters off. */
const OCR_LEAST = 0.8;

/**
 * How a name word was read: letter for letter (1 or 0), a few letters off as
 * a reader misreads (0.8 to 1, else 0), and whether so in one of the label's
 * two largest sizes of letters.
 */
type WordRead = { exact: number; ocr: number; big: boolean };

// --- facts read off the label -------------------------------------------

const AGE_READ =
  /(?<!\d)(\d{1,2})\s*(?:years?|yrs?|yo|y o|ans|anos|anni|jahre|년)(?![0-9a-z぀-ヿ㐀-鿿가-힣])/g;
const STRENGTH_READ = /(?<![\d.])(\d{1,2}(?:[.,]\d{1,2})?)\s*%/g;

/**
 * Numbers as printed ("15", "101", "1847"), not a strength or a vintage: an
 * age or an edition the name carries is often printed without its unit.
 */
const NUMBER = /(?<![0-9.,])([0-9]{1,4})(?![0-9.,]| *%)/g;
const VINTAGE = /^(?:19|20)[0-9][0-9]$/;

function numbersIn(text: string): Set<number> {
  const out = new Set<number>();
  for (const match of text.matchAll(NUMBER)) {
    if (!VINTAGE.test(match[1])) out.add(parseInt(match[1], 10));
  }
  return out;
}

/** Words that say which kind of drink a label is on. */
const KIND_SAID: readonly [string, readonly string[]][] = [
  ["whisky", [
    "whisky",
    "whiskey",
    "scotch",
    "bourbon",
    "single malt",
    "blended malt",
    "rye whiskey",
    "distillery",
    "위스키",
  ]],
  ["wine", [
    "wine",
    "vin",
    "vino",
    "wein",
    "chateau",
    "domaine",
    "appellation",
    "cuvee",
    "vintage",
    "doc",
    "docg",
    "aoc",
    "reserva",
    "riserva",
    "grand cru",
    "champagne",
    "brut",
    "cabernet",
    "merlot",
    "chardonnay",
    "pinot",
    "sauvignon",
    "와인",
  ]],
  ["sake", [
    "sake",
    "junmai",
    "ginjo",
    "daiginjo",
    "純米",
    "吟醸",
    "日本酒",
    "清酒",
    "本醸造",
    "酒造",
    "사케",
  ]],
  ["korean_traditional", [
    "소주",
    "막걸리",
    "약주",
    "탁주",
    "증류주",
    "전통주",
    "청주",
    "soju",
    "makgeolli",
  ]],
];

/** A character past ASCII. */
const NOT_ASCII = /[\u0080-\uffff]/;

const GRAPE_PHRASES: string[] = [
  ...new Set([...GRAPE_NAMES.values()].flat()),
].filter((phrase) => phrase.length > 3);

/**
 * Whether [needle] stands in [text] as a whole or nearly so: rapidfuzz's
 * partial ratio, the best likeness of [needle] to a stretch of [text] its
 * length (or shorter at either end), at least [least] of 100.
 */
function nearlyIn(needle: string, text: string, least: number): boolean {
  if (needle.length === 0) return false;
  if (needle.length > text.length) return ratio(needle, text) >= least;
  const length = needle.length;
  const shortest = Math.ceil(length * least / (200 - least));
  const check = (window: string) => ratio(needle, window) >= least;
  for (let size = shortest; size < length; size++) {
    if (check(text.substring(0, size))) return true;
    if (check(text.substring(text.length - size))) return true;
  }
  const need = new Map<number, number>();
  for (let i = 0; i < needle.length; i++) {
    const unit = needle.charCodeAt(i);
    need.set(unit, (need.get(unit) ?? 0) + 1);
  }
  const have = new Map<number, number>();
  let shared = 0;
  const add = (unit: number, by: number) => {
    const before = Math.min(have.get(unit) ?? 0, need.get(unit) ?? 0);
    have.set(unit, (have.get(unit) ?? 0) + by);
    shared += Math.min(have.get(unit)!, need.get(unit) ?? 0) - before;
  };
  const least2 = least / 100 * length;
  for (let i = 0; i < text.length; i++) {
    add(text.charCodeAt(i), 1);
    if (i >= length) add(text.charCodeAt(i - length), -1);
    if (
      i >= length - 1 && shared >= least2 &&
      check(text.substring(i - length + 1, i + 1))
    ) {
      return true;
    }
  }
  return false;
}

/** Indel likeness, 0 to 100: twice the longest common subsequence over both lengths. */
function ratio(a: string, b: string): number {
  if (a.length === 0 && b.length === 0) return 100;
  let previous = new Array<number>(b.length + 1).fill(0);
  let current = new Array<number>(b.length + 1).fill(0);
  for (let i = 1; i <= a.length; i++) {
    for (let j = 1; j <= b.length; j++) {
      current[j] = a.charCodeAt(i - 1) === b.charCodeAt(j - 1)
        ? previous[j - 1] + 1
        : Math.max(previous[j], current[j - 1]);
    }
    [previous, current] = [current, previous];
  }
  return 200 * previous[b.length] / (a.length + b.length);
}

// --- the measures --------------------------------------------------------

type Measures = Map<string, number>;

class Row {
  readonly drink: string;
  producer: string[] = [];

  constructor(
    readonly candidate: LabelCandidate,
    readonly measures: Measures,
  ) {
    this.drink = drinkOfName(candidate.drink.drink.name);
  }

  m(name: string): number {
    return this.measures.get(name)!;
  }
}

/** The most a word says: a word of a name no other name holds. */
const RAREST = 10.81;

/** Measures every candidate against the label read as [lines]. */
function measure(
  lines: readonly ReadLine[],
  candidates: readonly LabelCandidate[],
  lineFinds: readonly LineFind[],
): Row[] {
  const tokens = tokensOf(lines);
  if (tokens.length === 0 || candidates.length === 0) return [];
  const text = ` ${lines.map((line) => labelMatchFold(line.text)).join(" ")} `;
  const heights = dartSort(
    [...new Set(lines.map((line) => heightKey(line.height)))],
    (a, b) => compareNum(b, a),
  );
  const bigLetters = new Set(heights.slice(0, 2));

  const readAges = new Set<number>();
  for (const match of text.matchAll(AGE_READ)) {
    readAges.add(parseInt(match[1], 10));
  }
  const readNumbers = new Set<number>();
  for (const line of lines) {
    for (const number of numbersIn(line.text)) readNumbers.add(number);
  }
  // read off the lines as printed: folding drops the "%"
  const readStrengths = [
    ...lines.map((line) => line.text).join(" ").matchAll(STRENGTH_READ),
  ].map((match) => parseFloat(match[1].replace(",", ".")));
  const readGrapes = new Set(
    GRAPE_PHRASES.filter((phrase) => text.includes(` ${phrase} `)),
  );
  const readKinds = new Set<string>();
  for (const [kind, words] of KIND_SAID) {
    if (
      words.some((word) =>
        text.includes(` ${word} `) ||
        (word.length > 1 && NOT_ASCII.test(word) && text.includes(word))
      )
    ) {
      readKinds.add(kind);
    }
  }

  // the line search's finds
  const lineRank = new Map<string, number>();
  const lineFirst = new Set<string>();
  const lineSure = new Set<string>();
  const lineTied = new Set<string>();
  for (const find of lineFinds) {
    find.names.forEach((name, rank) => {
      lineRank.set(name, Math.min(lineRank.get(name) ?? 9, rank));
    });
    if (find.names.length === 0) continue;
    if (find.first) lineFirst.add(find.names[0]);
    if (find.sure) lineSure.add(find.names[0]);
    if (find.tied) find.names.forEach((name) => lineTied.add(name));
  }

  // how each name word was read, once a word
  const canonTokens = tokens.map((token) => ocrCanon(token.word));
  const wordRead = new Map<string, WordRead>();
  const read = (word: string): WordRead => {
    const known = wordRead.get(word);
    if (known !== undefined) return known;
    let exact = 0;
    let ocr = 0;
    let big = false;
    const canon = ocrCanon(word);
    tokens.forEach((token, index) => {
      let seen: number;
      if (token.word === word) {
        exact = 1;
        seen = 1;
      } else if (word.length > 3 && token.word.length > 2) {
        const like = likeness(canon, canonTokens[index]);
        seen = like >= OCR_LEAST ? like : 0;
      } else {
        seen = 0;
      }
      if (seen > ocr) ocr = seen;
      if (seen > 0 && bigLetters.has(token.height)) big = true;
    });
    const result = { exact, ocr, big };
    wordRead.set(word, result);
    return result;
  };

  const rows: Row[] = [];
  for (const candidate of candidates) {
    const { drink: shown, facts } = candidate.drink;
    const m: Measures = new Map();
    let best: Measures | null = null;
    for (const name of [shown.name_en, shown.name]) {
      const words = labelMatchWords((name ?? "").replace(YEAR_AT_END, ""));
      if (words.length === 0) continue;
      const side = sideMeasures(words, candidate.nameRarity, read);
      if (best === null || side.get("mass_ocr")! > best.get("mass_ocr")!) {
        best = side;
      }
    }
    for (const [key, value] of best ?? EMPTY_SIDE) m.set(key, value);
    const producer = dartSort(
      [
        ...new Set(
          (facts?.producer ?? []).map(labelMatchFold).filter((name) =>
            name !== ""
          ),
        ),
      ],
      compareText,
    );
    m.set(
      "producer",
      producer.some((name) =>
          name.length > 3 &&
          (text.includes(` ${name} `) || nearlyIn(name, text, 92))
        )
        ? 1
        : 0,
    );
    let place = 0;
    (facts?.regions ?? []).forEach((names, depth) => {
      for (const raw of names) {
        const name = labelMatchFold(raw);
        if (name.length > 3 && text.includes(` ${name} `)) {
          place = Math.max(place, 0.5 ** depth);
        }
      }
    });
    m.set("place", place);
    const own = new Set(
      (facts?.grapes ?? []).flatMap((key) => GRAPE_NAMES.get(key) ?? []),
    );
    const grapeRead = [...own].some((name) => readGrapes.has(name));
    m.set("grape", grapeRead ? 1 : 0);
    m.set("grape_other", readGrapes.size > 0 && !grapeRead ? 1 : 0);
    const abv = shown.abv;
    const strengthRead = abv !== null &&
      readStrengths.some((stated) => Math.abs(stated - abv) <= 0.5);
    m.set("abv", strengthRead ? 1 : 0);
    m.set(
      "abv_other",
      abv !== null && readStrengths.length > 0 && !strengthRead ? 1 : 0,
    );
    const age = facts?.ageYears == null ? null : dartRound(facts.ageYears);
    m.set("age", age !== null && readAges.has(age) ? 1 : 0);
    m.set(
      "age_other",
      age !== null && readAges.size > 0 && !readAges.has(age) ? 1 : 0,
    );
    m.set("age_unread", age !== null && readAges.size === 0 ? 1 : 0);
    const named = new Set<number>([
      ...numbersIn((shown.name_en ?? "").replace(YEAR_AT_END, "")),
      ...numbersIn(shown.name.replace(YEAR_AT_END, "")),
      ...(age === null ? [] : [age]),
    ]);
    const numberRead = [...named].some((number) => readNumbers.has(number));
    m.set("num", numberRead ? 1 : 0);
    m.set(
      "num_other",
      named.size > 0 && readNumbers.size > 0 && !numberRead ? 1 : 0,
    );
    m.set("num_unread", named.size > 0 && readNumbers.size === 0 ? 1 : 0);
    const kind = candidate.kind;
    m.set("kind_read", readKinds.has(kind) ? 1 : 0);
    m.set("kind_other", readKinds.size > 0 && !readKinds.has(kind) ? 1 : 0);
    m.set("known", facts?.known === true ? 1 : 0);
    m.set("staple", facts?.staple === true ? 1 : 0);
    m.set("pool", candidate.found);
    const row = new Row(candidate, m);
    row.producer = producer;
    const name = row.drink;
    const rank = lineRank.get(name);
    m.set("app_in", rank !== undefined ? 1 : 0);
    m.set("app_rank", rank !== undefined ? 1 / (1 + rank) : 0);
    m.set("app_first", lineFirst.has(name) ? 1 : 0);
    m.set("app_sure", lineSure.has(name) ? 1 : 0);
    m.set("app_tied", lineTied.has(name) ? 1 : 0);
    rows.push(row);
  }
  return onePerDrink(rows);
}

const EMPTY_SIDE: Measures = new Map([
  ["mass_exact", 0],
  ["cov_exact", 0],
  ["miss_exact", 0],
  ["maxw_exact", 0],
  ["mass_ocr", 0],
  ["cov_ocr", 0],
  ["miss_ocr", 0],
  ["maxw_ocr", 0],
  ["big", 0],
]);

/**
 * What the label shows of one of a drink's names ([words]): the rare words
 * read, summed by how much each says, as a share of the name, what is left
 * unread, and the rarest word read.
 */
function sideMeasures(
  words: string[],
  rarity: ReadonlyMap<string, number>,
  read: (word: string) => WordRead,
): Measures {
  const weight = words.map((word) =>
    (rarity.get(word) ?? RAREST) * (KIND_WORDS.has(word) ? 0.25 : 1)
  );
  const total = weight.reduce((sum, w) => sum + w, 0);
  const out: Measures = new Map();
  for (const way of ["exact", "ocr"] as const) {
    let mass = 0;
    let most = 0;
    words.forEach((word, index) => {
      const seen = way === "exact" ? read(word).exact : read(word).ocr;
      mass += weight[index] * seen;
      if (seen > 0) most = Math.max(most, weight[index]);
    });
    out.set(`mass_${way}`, mass);
    out.set(`cov_${way}`, total > 0 ? mass / total : 0);
    out.set(`miss_${way}`, total - mass);
    out.set(`maxw_${way}`, most);
  }
  let big = 0;
  words.forEach((word, index) => {
    if (read(word).big) big += weight[index];
  });
  out.set("big", total > 0 ? big / total : 0);
  return out;
}

/** A drink's years are one drink: one row a drink, the one the label says most for. */
function onePerDrink(rows: Row[]): Row[] {
  const best = new Map<string, Row>();
  const say = (row: Row) => row.m("mass_ocr") + row.m("abv");
  for (const row of rows) {
    const kept = best.get(row.drink);
    if (kept === undefined || say(row) > say(kept)) best.set(row.drink, row);
  }
  return [...best.values()];
}

// --- the models ----------------------------------------------------------

function inputs(rows: Row[]): number[][] {
  const most = new Map(
    RANKER_RELATIVE.map((name) => [
      name,
      rows.map((row) => row.m(name)).reduce((a, b) => Math.max(a, b)),
    ]),
  );
  return rows.map((row) => [
    ...RANKER_FEATURES.map((name) => row.m(name)),
    ...RANKER_RELATIVE.map((name) => row.m(name) - most.get(name)!),
  ]);
}

/** The ranker's probability that the drink of [input] is the one. */
export function labelRankerScore(input: readonly number[]): number {
  let raw = RANKER_BASELINE;
  for (const tree of RANKER_TREES) {
    let node = 0;
    while (tree[node * 7 + 5] === 0) {
      const value = input[tree[node * 7]];
      const left = Number.isNaN(value)
        ? tree[node * 7 + 6] === 1
        : value <= tree[node * 7 + 1];
      node = left ? tree[node * 7 + 2] : tree[node * 7 + 3];
    }
    raw += tree[node * 7 + 4];
  }
  return 1 / (1 + Math.exp(-raw));
}

/** The decision's probability that the first drink is the one. */
export function labelSureScore(input: readonly number[]): number {
  let raw = SURE_BIAS;
  for (let i = 0; i < input.length; i++) {
    raw += SURE_WEIGHTS[i] * (input[i] - SURE_MEAN[i]) / SURE_SCALE[i];
  }
  return 1 / (1 + Math.exp(-raw));
}

/**
 * Ranks [candidates] for the label read as [lines] and decides how sure the
 * first is. [lineFinds] is what the line search made of the same label;
 * [cut] says the lines are of one bottle cut out of a photo of several.
 */
export function rankLabelMatch(
  lines: readonly ReadLine[],
  candidates: readonly LabelCandidate[],
  { lineFinds = [], cut = false }: {
    lineFinds?: readonly LineFind[];
    cut?: boolean;
  } = {},
): LabelMatch {
  const rows = measure(lines, candidates, lineFinds);
  if (rows.length === 0) return NO_MATCH;
  const scores = inputs(rows).map(labelRankerScore);
  const order = dartSort(rows.map((_, i) => i), (a, b) => {
    const by = compareNum(scores[b], scores[a]);
    return by !== 0 ? by : a - b;
  });
  const first = rows[order[0]];
  const sureness = labelSureScore([
    scores[order[0]],
    scores[order[0]] - (order.length > 1 ? scores[order[1]] : 0),
    rows.length,
    cut ? 1 : 0,
    first.m("app_sure"),
    first.m("app_first"),
    first.m("cov_ocr"),
    first.m("maxw_ocr"),
    first.m("producer"),
    first.m("kind_other"),
    first.m("age_other"),
  ]);
  const top = order.slice(0, 3).map((index) => rows[index]);
  const oneMaker = top[0].producer.length > 0 &&
    top.every((row) => row.producer.join("|") === top[0].producer.join("|"));
  const state: LabelMatchState = sureness >= SURE_THRESHOLD
    ? "sure"
    : oneMaker && first.m("producer") === 1
    ? "brand"
    : "unsure";
  return {
    drinks: order.map((index) => rows[index].candidate.drink),
    state,
    sureness,
  };
}

/** Every drink's measures, one a drink, for checking the port against the models' training. */
export function labelMatchMeasures(
  lines: readonly ReadLine[],
  candidates: readonly LabelCandidate[],
  lineFinds: readonly LineFind[] = [],
): Map<string, Measures> {
  return new Map(
    measure(lines, candidates, lineFinds).map((row) => [
      row.drink,
      row.measures,
    ]),
  );
}

/**
 * What the line search made of the photo, as the models learned it: for a
 * whole photo, the drinks it lists ([PhotoSearch.listed], the first of them
 * first) and those it found and does not list; for a bottle cut out of a
 * photo, every drink it found, the one nearest the middle first.
 */
export function lineFindsOf(photo: PhotoSearch, cut = false): LineFind[] {
  const names = (find: LabelFind) =>
    find.search.matches.slice(0, 5).map((drink) =>
      drinkOfName(drink.drink.name)
    );
  if (cut) {
    const main = photo.main;
    return photo.finds.map((find) => ({
      names: names(find),
      first: find === main,
      sure: find.search.sure,
      tied: find.search.tied,
    }));
  }
  const listed = photo.listed;
  return [
    ...listed.map((find, index) => ({
      names: names(find),
      first: index === 0,
      sure: find.search.sure,
      tied: find.search.tied,
    })),
    ...photo.finds.filter((find) => !listed.includes(find)).map((find) => ({
      names: names(find),
    })),
  ];
}

/** The most look-alike drinks one word search answers. */
export const MOST_FOUND = 300;

/**
 * The word search of the photo read as [lines], asked while its line search
 * is still out; `null` when the lines hold no word to ask with.
 */
export function labelWordsAhead(
  catalog: LabelCatalog,
  lines: readonly ReadLine[],
): Promise<LabelCandidate[]> | null {
  const words = labelMatchQueryWords(lines);
  return words.length === 0 ? null : catalog.byWords(words, [], MOST_FOUND);
}

/**
 * Ranks the drinks the photo read as [lines] may show, from the drinks the
 * catalog answers its words with and those [lineSearch] found, and says how
 * sure the first is. A bottle cut out of a photo of several ([cut]) is
 * matched by its words alone: the models learned cut-outs without the line
 * search.
 *
 * With [wordsAhead] the words were asked before the line search came back,
 * and only the drinks it found that the answer lacks are asked for now: the
 * same drinks as one search after the other gives, a line search sooner.
 */
export async function matchLabelPhoto(
  catalog: LabelCatalog,
  lines: readonly ReadLine[],
  { lineSearch = null, wordsAhead = null, cut = false }: {
    lineSearch?: PhotoSearch | null;
    wordsAhead?: Promise<LabelCandidate[]> | null;
    cut?: boolean;
  } = {},
): Promise<LabelMatch> {
  const words = labelMatchQueryWords(lines);
  const alsoIds = [
    ...new Set(
      (lineSearch?.finds ?? []).flatMap((find) =>
        find.search.matches.slice(0, 5).map((drink) => drink.drink.id)
      ),
    ),
  ].slice(0, 40);
  if (words.length === 0 && alsoIds.length === 0) return NO_MATCH;
  const candidates = wordsAhead === null
    ? await catalog.byWords(words, alsoIds, MOST_FOUND)
    : await withTheDrinksOf(alsoIds, await wordsAhead, catalog, words);
  return rankLabelMatch(lines, candidates, {
    lineFinds: lineSearch === null ? [] : lineFindsOf(lineSearch, cut),
    cut,
  });
}

/**
 * [found] with the drinks of [alsoIds] it lacks, asked of the catalog with
 * the same [words], in the catalog's own order: most found first, and by id
 * among equals.
 */
async function withTheDrinksOf(
  alsoIds: string[],
  found: LabelCandidate[],
  catalog: LabelCatalog,
  words: string[],
): Promise<LabelCandidate[]> {
  const held = new Set(found.map((candidate) => candidate.drink.drink.id));
  const lacking = alsoIds.filter((id) => !held.has(id));
  if (lacking.length === 0) return found;
  const more = await catalog.byWords(words, lacking, 1);
  const all = [...found];
  for (const candidate of more) {
    if (held.has(candidate.drink.drink.id)) continue;
    held.add(candidate.drink.drink.id);
    all.push(candidate);
  }
  return dartSort(all, (a, b) => {
    const byFound = compareNum(b.found, a.found);
    return byFound !== 0
      ? byFound
      : compareText(a.drink.drink.id, b.drink.drink.id);
  });
}
