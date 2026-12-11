// Which catalog drinks a photo of a list of them names (a menu, a shopping
// app's cart): the model lists the drinks from the lines the phone read,
// each is looked up by name, and the model picks among the candidates. A
// drink one candidate alone goes by the printed name of is taken without
// asking; so is, on a cart, a drink the name search alone names exactly and
// as the only answer: on the test menus and carts that search was right 133
// of 142 times, more often than the model on the same drinks.
import type { CatalogRow, PhotoDrinkCatalog } from "./catalog.ts";
import {
  type DrinkToPick,
  type ModelUsage,
  type NamedDrink,
  type PhotoDrinkModel,
  PhotoDrinkModelUnavailable,
  type PhotoKind,
  type ReadLine,
} from "./model.ts";

/** The most drinks of one photo looked up; a longer list is cut. */
export const PHOTO_DRINKS_MAX = 40;

/** Candidates the model is shown for one drink. */
const CANDIDATES = 6;

/** Drinks one picking question asks about; the questions run side by side. */
const DRINKS_A_PICK = 4;

/** Catalog searches running at once for one photo. */
const SEARCHES_AT_ONCE = 12;

export type PhotoDrink = {
  /** The name as the photo prints it, without a shop's tags and the volume. */
  name: string;
  /** The catalog drink it is; `null` when the catalog holds none sure to be it. */
  drink: CatalogRow | null;
};

/** How the answer came about, for the function's log; never sent to the app. */
export type PhotoDrinksTrace = {
  lines: number;
  /** Whether a line said a catalog drink's name, or the lines are in a script no catalog name is written in: what lets the model be asked. */
  names_a_drink: boolean;
  listed: number;
  /** Drinks taken as the one candidate that goes by the printed name, without the model. */
  by_name: number;
  /** Drinks the name search settled without the model. */
  by_search: number;
  /** Drinks the model was asked to pick for. */
  asked: number;
  found: number;
  input_tokens: number;
  output_tokens: number;
};

/** A name as a list prints it, without what a list adds: tags, volume, marks; the age as a bare number. */
export function nameToSearch(name: string, keepYear = true): string {
  let text = name.replace(/\([^)]*\)|\[[^\]]*\]/g, " ")
    .replace(/\b\d+(?:\.\d+)?\s*(?:cl|ml|l)\b/gi, " ")
    .split(/\s\/\s/)[0]
    .replace(
      /(\d+)\s*(?:years?\s+old|yrs?\s+old|years?|yrs?|y\.?o\.?|y)\b/gi,
      "$1",
    );
  if (!keepYear) text = text.replace(/\b(?:19|20)\d\d\b/g, " ");
  return text.replace(/[,;:·•]+/g, " ").replace(/\s+/g, " ").trim();
}

/** A name as the member is shown it: without a shop's tags, the volume and a mark standing alone ("# 39"). */
export function shownName(name: string): string {
  return name.replace(/\[[^\]]*\]/g, " ")
    .replace(/\b\d+(?:\.\d+)?\s*(?:cl|ml|l)\b/gi, " ")
    .replace(/(^|\s)[^\p{L}\p{N}\s]+(?=\s|$)/gu, " ")
    .replace(/\s+/g, " ").trim() || name.trim();
}

/** A name with what a list and the catalog write differently taken out: the article, the age's word, spaces and marks. */
function wholeName(name: string): string {
  return nameToSearch(name).toLowerCase()
    .replace(/(\d+)\s*(?:년산|년|年)/g, "$1")
    .replace(/^the\s+/, "")
    .replace(/[^\p{L}\p{N}]+/gu, "");
}

/**
 * The one of [candidates] a drink printed as [printed] is by its name
 * alone, or `null`: the one named exactly so; else the one that goes by it
 * as another name ("山崎", of the bottle its own market sells under the
 * brand's bare name), unless a candidate's own name begins with it. Such a
 * name is a brand's ("아란"), kept on a bottle as a word to search by, and
 * says no one bottle.
 */
export function drinkByName(
  printed: string,
  candidates: readonly CatalogRow[],
  otherNames: ReadonlyMap<string, readonly string[]>,
): CatalogRow | null {
  const said = wholeName(printed);
  if (said === "") return null;
  const own = (row: CatalogRow) =>
    [row.name_ko, row.name_en].map((name) => wholeName(name ?? ""));
  const named = candidates.filter((row) => own(row).includes(said));
  if (named.length > 0) return named.length === 1 ? named[0] : null;
  if (
    candidates.some((row) => own(row).some((name) => name.startsWith(said)))
  ) return null;
  const going = candidates.filter((row) =>
    (otherNames.get(row.id) ?? []).some((name) => wholeName(name) === said)
  );
  return going.length === 1 ? going[0] : null;
}

/** A candidate as the picking question shows it. */
function candidateLine(row: CatalogRow): string {
  return `${row.name_ko ?? ""} | ${row.name_en ?? ""} | ${
    row.style_label ?? ""
  } | ${row.abv_percent ?? ""}%`;
}

/** Runs at most [most] of the calls given to it at once. */
function limited(most: number) {
  let running = 0;
  const waiting: Array<() => void> = [];
  return async <T>(call: () => Promise<T>): Promise<T> => {
    if (running >= most) {
      await new Promise<void>((start) => waiting.push(start));
    }
    running += 1;
    try {
      return await call();
    } finally {
      running -= 1;
      waiting.shift()?.();
    }
  };
}

type Looked = {
  candidates: CatalogRow[];
  /** The drink the name search alone settles. */
  settled: CatalogRow | null;
};

/**
 * The drink's candidates: what the name search answers its printed name
 * with (with and without a year, in both of its languages) and what the
 * search by words answers, one from each in turn.
 */
async function lookUp(
  catalog: PhotoDrinkCatalog,
  search: ReturnType<typeof limited>,
  drink: NamedDrink,
): Promise<Looked> {
  const queries: string[] = [];
  for (const text of [drink.name, drink.other]) {
    for (const query of [nameToSearch(text), nameToSearch(text, false)]) {
      if (query && !queries.includes(query)) queries.push(query);
    }
  }
  const words = `${nameToSearch(drink.name)} ${nameToSearch(drink.other)}`
    .trim();
  const [answers, byWords] = await Promise.all([
    Promise.all(
      queries.map((query) => search(() => catalog.byName(query, 5))),
    ),
    words
      ? search(() => catalog.byWords(words, CANDIDATES))
      : Promise.resolve<CatalogRow[]>([]),
  ]);
  const lists = [...answers.map((answer) => answer.rows), byWords];
  const seen = new Set<string>();
  const candidates: CatalogRow[] = [];
  const longest = Math.max(...lists.map((list) => list.length));
  for (let place = 0; place < longest; place++) {
    for (const list of lists) {
      const row = list[place];
      if (row && !seen.has(row.id)) {
        seen.add(row.id);
        candidates.push(row);
      }
    }
  }
  // The printed name as it is, asked first.
  const named = answers[0];
  const settled = named?.exact && named.rows.length === 1
    ? named.rows[0]
    : null;
  return { candidates: candidates.slice(0, CANDIDATES), settled };
}

/** How far apart two lines of one wrapped name start, at most (0 to 1 of the photo). */
const WRAP_LEFT = 0.01;
const WRAP_GAP = 0.035;

/**
 * Whether [text] reads as the end of a shop's product name cut onto its own
 * line: numbers and marks, perhaps one short word in front (the cut word's
 * last syllable, often misread as a mark: "다이긴" above "# 39 720ml"),
 * and the volume. A price or a line of words is not.
 */
function isNameEnd(text: string): boolean {
  const rest = text.replace(/\b\d+(?:\.\d+)?\s*(?:cl|ml|l)\b/gi, " ").trim();
  if (!rest) return true;
  if (/원|₩|\$|\d,\d{3}|%/.test(text)) return false;
  // A word alone continues a name only with the volume after it ("쥬 720ml").
  if (!/[\d#]/.test(rest) && rest === text.trim()) return false;
  const words = rest.split(/\s+/).filter((word) => /\p{L}/u.test(word));
  return words.length === 0 ||
    (words.length === 1 && rest.startsWith(words[0]) && words[0].length <= 2);
}

/**
 * A shopping app's lines with each product name it cut in two joined back:
 * a line that ends a name ([isNameEnd]) and starts right under another, at
 * the same left, goes on the end of that one. The model, told to join them,
 * left the number off when the cut syllable was misread as a mark.
 */
export function wrappedNamesJoined(lines: readonly ReadLine[]): ReadLine[] {
  const order = [...lines].sort((a, b) => a.top - b.top || a.left - b.left);
  const joined: ReadLine[] = [];
  const used = new Set<ReadLine>();
  for (const line of order) {
    if (used.has(line)) continue;
    let text = line.text;
    let last = line;
    for (;;) {
      const below = order.find((other) =>
        !used.has(other) && other !== last && other.top > last.top &&
        other.top - last.top <= WRAP_GAP &&
        Math.abs(other.left - line.left) <= WRAP_LEFT
      );
      if (!below || !isNameEnd(below.text)) break;
      used.add(below);
      text = `${text} ${below.text}`;
      last = below;
    }
    joined.push({ ...line, text });
  }
  return joined;
}

/** Lower case, letters and digits only. */
function folded(text: string): string {
  return text.toLowerCase().replace(/[^\p{L}\p{N}]+/gu, " ").trim();
}

/**
 * How many words of [row]'s name, on its side that has the most, [line]
 * holds: a Latin word as a word of three letters or more, any other
 * anywhere (spaces aside, so "몽키숄더" holds both of "몽키 숄더"); a
 * number by its digits ("12" for "12년").
 */
export function nameWordsSaid(line: string, row: CatalogRow): number {
  const words = new Set(folded(line).split(" "));
  const run = folded(line).replace(/ /g, "");
  // "12" says "12년", and "12y" "12".
  const numbers = new Set(
    [...words].flatMap((word) => word.match(/^\d+/) ?? []),
  );
  return Math.max(
    ...[row.name_ko, row.name_en].map((name) =>
      folded(name ?? "").split(" ").filter((word) =>
        /^\d/.test(word)
          ? numbers.has(word.match(/^\d+/)![0])
          : /^[a-z]+$/.test(word)
          ? word.length >= 3 && words.has(word)
          : word.length >= 2 && run.includes(word)
      ).length
    ),
  );
}

/** Rows of the word search one line's check looks at. */
const CHECKED_ROWS = 3;

/**
 * Whether one of [lines] names a catalog drink: says at least half of its
 * name (the word search, from the name's front) in two of its words or
 * more. One word is not enough: an app's "카테고리" says half of 홀스
 * 카테고리; nor is a sentence that holds a name's words in its middle
 * ("… All You Need" for Love All You Need Is Love). Lines are asked until
 * one does. A photo none of whose lines does (a chat, a receipt, a
 * page of a book) is not put to the model: whatever it lists could not be
 * found.
 */
async function namesADrink(
  catalog: PhotoDrinkCatalog,
  search: ReturnType<typeof limited>,
  lines: readonly ReadLine[],
): Promise<boolean> {
  const queries = [
    ...new Set(lines.map((line) => nameToSearch(line.text))),
  ].filter((query) => (query.match(/\p{L}/gu)?.length ?? 0) >= 2);
  let found = false;
  await Promise.all(queries.map((query) =>
    search(async () => {
      if (found) return;
      const rows = await catalog.byWords(query, CHECKED_ROWS, true);
      if (rows.some((row) => nameWordsSaid(query, row) >= 2)) found = true;
    })
  ));
  return found;
}

/**
 * Whether a third or more of the letters [lines] hold are of a script no
 * catalog name is written in (kana, kanji, Thai): a menu printed in
 * Japanese says no catalog name in its own letters, so the check above
 * cannot tell it from a chat, and the model is asked.
 */
export function inScriptCatalogLacks(lines: readonly ReadLine[]): boolean {
  const letters = lines.map((line) => line.text).join("").match(/\p{L}/gu) ??
    [];
  const foreign =
    letters.filter((letter) =>
      !/[\p{Script=Hangul}\p{Script=Latin}]/u.test(letter)
    ).length;
  return letters.length > 0 && foreign * 3 >= letters.length;
}

export async function findPhotoDrinks(
  catalog: PhotoDrinkCatalog,
  model: PhotoDrinkModel,
  read: readonly ReadLine[],
  kind: PhotoKind,
): Promise<{ drinks: PhotoDrink[]; trace: PhotoDrinksTrace }> {
  const lines = kind === "cart" ? wrappedNamesJoined(read) : read;
  const trace: PhotoDrinksTrace = {
    lines: read.length,
    names_a_drink: false,
    listed: 0,
    by_name: 0,
    by_search: 0,
    asked: 0,
    found: 0,
    input_tokens: 0,
    output_tokens: 0,
  };
  const spend = (usage: ModelUsage) => {
    trace.input_tokens += usage.input_tokens;
    trace.output_tokens += usage.output_tokens;
  };
  const search = limited(SEARCHES_AT_ONCE);
  trace.names_a_drink = inScriptCatalogLacks(lines) ||
    await namesADrink(catalog, search, lines);
  if (!trace.names_a_drink) return { drinks: [], trace };

  const listed = await model.listDrinks(lines, kind);
  spend(listed.usage);
  const named = listed.drinks.slice(0, PHOTO_DRINKS_MAX);
  trace.listed = named.length;

  const looked = await Promise.all(
    named.map((drink) => lookUp(catalog, search, drink)),
  );
  // Which bottle a bare name is ("山崎", "글렌피딕 12") the model answered
  // one way and then another; the catalog's names say it.
  const otherNames = await catalog.otherNames([
    ...new Set(looked.flatMap((one) => one.candidates.map((row) => row.id))),
  ]);
  const byName = named.map((drink, index) =>
    drinkByName(drink.name, looked[index].candidates, otherNames)
  );
  trace.by_name = byName.filter((row) => row !== null).length;
  // On a menu a short line can hold every word of one catalog name and be
  // another drink ("Riesling" for a bottle called 리슬링 트로켄): what the
  // search alone settles is taken on a cart only.
  const found: Array<CatalogRow | null> = looked.map((one, index) =>
    byName[index] ?? (kind === "cart" ? one.settled : null)
  );
  trace.by_search = found.filter((row) => row !== null).length - trace.by_name;

  const toAsk = named.flatMap((drink, index) =>
    found[index] === null && looked[index].candidates.length > 0
      ? [{ index, drink }]
      : []
  );
  trace.asked = toAsk.length;
  const questions: Array<typeof toAsk> = [];
  for (let start = 0; start < toAsk.length; start += DRINKS_A_PICK) {
    questions.push(toAsk.slice(start, start + DRINKS_A_PICK));
  }
  await Promise.all(questions.map(async (question) => {
    const asked: DrinkToPick[] = question.map(({ index, drink }) => ({
      name: drink.name,
      other: drink.other,
      candidates: looked[index].candidates.map(candidateLine),
    }));
    let answer;
    try {
      answer = await model.pickCandidates(asked);
    } catch (error) {
      // These drinks stay unfound; the rest of the list still stands.
      if (error instanceof PhotoDrinkModelUnavailable) return;
      throw error;
    }
    const { picks, usage } = answer;
    spend(usage);
    question.forEach(({ index }, place) => {
      const pick = picks[place];
      if (pick > 0) found[index] = looked[index].candidates[pick - 1] ?? null;
    });
  }));

  trace.found = found.filter((row) => row !== null).length;
  return {
    drinks: named.map((drink, index) => ({
      name: shownName(drink.name),
      drink: found[index],
    })),
    trace,
  };
}
