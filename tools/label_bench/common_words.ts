// Writes catalog/label_find/common_words.json, what the label search knows
// of the words in the catalog's names:
//   - how many drinks hold each word, for the words in twenty names or more,
//     which is what reading the word is worth;
//   - the words that say which grape is in the bottle and so tell a
//     producer's bottles apart and name none: a word many producers put on
//     bottles of one grape ("merlot", "shiraz", "chablis", "쉬라즈"), or of
//     the grapes whose key holds it ("sauvignon"), and the Korean spelling of
//     such a word, read off the names that carry both spellings word for
//     word;
//   - the words many places share ("valley", "county", "밸리"), which name no
//     place by themselves.
//
// The catalog is read from two files with tabs between the fields. One
// drink a line: Korean name, English name, grape keys with spaces between,
// producer id. One place a line: the names it goes by.
//
//   psql "$DB" -At -F $'\t' -c "select name_ko, coalesce(name_en, ''),
//     array_to_string(grape_variety_keys, ' '), coalesce(producer_id::text, '')
//     from public.alcohol_items where publish_status = 'published'" > names.tsv
//   psql "$DB" -At -F $'\t' -c "select label_ko, coalesce(label_en, ''),
//     array_to_string(synonyms, ' ') from public.catalog_taxonomy
//     where term_type = 'region'" > places.tsv
//   bunx deno run --allow-read --allow-write tools/label_bench/common_words.ts \
//     names.tsv places.tsv
import {
  foldLabelText,
  isLatinWord,
  isNumberWord,
  isTooShortToRead,
  isVintageWord,
  labelWords,
  withoutVintage,
} from "../../supabase/functions/_shared/label_find/text.ts";

const FEWEST_NAMES = 20;
const TARGET = new URL(
  "../../catalog/label_find/common_words.json",
  import.meta.url,
);

/**
 * A word says the grape when this many producers use it and this share of
 * the drinks with it hold one same grape, or a grape whose key holds the
 * word.
 */
const FEWEST_PRODUCERS = 10;
const ONE_GRAPE_SHARE = 0.8;
const KEY_GRAPE_SHARE = 0.6;

/** A word names no place by itself when this many places hold it. */
const FEWEST_PLACES = 6;

/** A Korean word is a grape word's spelling when it stands where the Latin word stands this often. */
const FEWEST_PAIRS = 10;

const nameWords = (name: string) =>
  labelWords(withoutVintage(name)).filter((word) => !isVintageWord(word));

const byText = (a: string, b: string) => a < b ? -1 : a > b ? 1 : 0;

async function lines(path: string): Promise<string[]> {
  return (await Deno.readTextFile(path)).split("\n").filter((line) =>
    line !== ""
  );
}

const count = (tally: Map<string, number>, key: string) =>
  tally.set(key, (tally.get(key) ?? 0) + 1);

async function main([namesFile, placesFile]: string[]) {
  const rows = (await lines(namesFile)).map((line) => line.split("\t"));

  // A drink's years are one drink, and its words are counted once.
  const drinks = new Map<string, Set<string>>();
  for (const row of rows) {
    const key = foldLabelText(withoutVintage(row[0]));
    const words = drinks.get(key) ?? new Set<string>();
    for (const word of [...nameWords(row[0]), ...nameWords(row[1])]) {
      words.add(word);
    }
    drinks.set(key, words);
  }
  const counts = new Map<string, number>();
  for (const words of drinks.values()) {
    for (const word of words) count(counts, word);
  }
  const common = [...counts].filter(([, n]) => n >= FEWEST_NAMES).sort((
    a,
    b,
  ) => b[1] - a[1] || byText(a[0], b[0]));

  // What the drinks whose name holds a word are made of.
  const drinksWith = new Map<string, number>();
  const producersWith = new Map<string, Set<string>>();
  const grapesWith = new Map<string, Map<string, number>>();
  const ownKeyWith = new Map<string, number>();
  for (const row of rows) {
    const keys = row[2].split(" ").filter((key) => key !== "");
    if (keys.length === 0) continue;
    for (const word of new Set([...nameWords(row[0]), ...nameWords(row[1])])) {
      count(drinksWith, word);
      producersWith.set(
        word,
        (producersWith.get(word) ?? new Set()).add(row[3]),
      );
      const tally = grapesWith.get(word) ?? new Map<string, number>();
      grapesWith.set(word, tally);
      for (const key of keys) count(tally, key);
      if (keys.some((key) => key.split("_").includes(word))) {
        count(ownKeyWith, word);
      }
    }
  }
  const saysTheGrape = (word: string) => {
    const drinkCount = drinksWith.get(word)!;
    if (
      drinkCount < FEWEST_NAMES ||
      producersWith.get(word)!.size < FEWEST_PRODUCERS
    ) {
      return false;
    }
    const oneGrape = Math.max(...grapesWith.get(word)!.values());
    return oneGrape >= ONE_GRAPE_SHARE * drinkCount ||
      (ownKeyWith.get(word) ?? 0) >= KEY_GRAPE_SHARE * drinkCount;
  };
  const readable = (word: string) =>
    !isTooShortToRead(word) && !isNumberWord(word);
  const said = new Set(
    [...drinksWith.keys()].filter(readable).filter(saysTheGrape),
  );

  // A name in both spellings, word for word ("Montes Alpha Syrah", "몬테스
  // 알파 시라"), says which Korean word a grape's Latin word is.
  const paired = new Map<string, number>();
  const unpaired = new Map<string, number>();
  for (const row of rows) {
    const korean = nameWords(row[0]);
    const latin = nameWords(row[1]);
    if (korean.length !== latin.length) continue;
    korean.forEach((word, at) =>
      count(said.has(latin[at]) ? paired : unpaired, word)
    );
  }
  const grapes = [
    ...new Set([
      ...said,
      ...[...paired].filter(([word, n]) =>
        n >= FEWEST_PAIRS && n >= 4 * (unpaired.get(word) ?? 0) &&
        readable(word) && !isLatinWord(word)
      ).map(([word]) => word),
    ]),
  ].sort(byText);

  const placesWith = new Map<string, number>();
  for (const line of await lines(placesFile)) {
    for (const word of new Set(labelWords(line))) count(placesWith, word);
  }
  const placeWords = [...placesWith].filter(([word, n]) =>
    n >= FEWEST_PLACES && readable(word)
  ).map(([word]) => word).sort(byText);

  await Deno.writeTextFile(
    TARGET,
    JSON.stringify({
      counted_drinks: drinks.size,
      fewest_counted_names: FEWEST_NAMES,
      common_name_words: Object.fromEntries(common),
      grape_name_words: grapes,
      place_kind_words: placeWords,
    }) + "\n",
  );
  console.log(
    `${drinks.size} drinks, ${common.length} words, ` +
      `${grapes.length} grape words, ${placeWords.length} place words`,
  );
}

if (import.meta.main) await main(Deno.args);
