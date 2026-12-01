// Which of a label's lines are searched, and as what: the first of the
// label search's three steps (find candidates, weigh them, decide).
import { dartLower } from "./dart.ts";
import { LABEL_KIND_WORDS } from "./words.ts";

/**
 * Lines that only state strength or volume ("ALC. 40% VOL", "750ml", "15%
 * BY VOLUME", "알코올 17도"); they never name the drink.
 */
const STRENGTH_OR_VOLUME_LINE =
  /^(alc\.?|alcohol|abv|vol\.?|volume|by|cont\.?|contents?|ml|cl|l|e|도|용량|알코올|알콜|[\d%.,:/\s\-])+$/i;

/**
 * Japanese labels put the kind right after the name with no space
 * ("風の森純米大吟醸"), so these are cut out of a word wherever they occur,
 * longest first.
 */
const JAPANESE_KIND_WORDS = [
  "純米大吟醸",
  "純米吟醸",
  "大吟醸",
  "本醸造",
  "特別純米",
  "純米",
  "吟醸",
  "清酒",
  "日本酒",
  "本格焼酎",
  "焼酎",
  "無濾過",
  "生原酒",
  "原酒",
  "生酒",
  "生詰",
  "火入",
  "精米歩合",
  "株式会社",
  "合資会社",
  "製造者",
  "内容量",
  "特別",
];

function withoutJapaneseKind(word: string): string {
  let result = word;
  for (const kind of JAPANESE_KIND_WORDS) result = result.replaceAll(kind, "");
  return result;
}

const LETTERS = /\p{L}/gu;
const BRACKET = /[()（）\[\]]/;

/**
 * Lines that name the company behind the bottle, not the drink ("JOHN
 * WALKER & SONS LIMITED", "BY APPOINTMENT TO", "수입원 (주)…").
 */
const COMPANY_LINE =
  /\b(?:limited|ltd|inc|appointment)\b|&\s*sons\b|\b(?:bottled|produced|imported|distilled)\s+(?:and\s+\w+\s+)?by\b|\bproduct\s+of\b|주식회사|\(주\)|㈜|유한회사/i;
const WHITESPACE = /\s+/g;
const EDGE_PUNCTUATION = /^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$/gu;

const NUMBER_NAME = /^\d{4}$/;
const VINTAGE = /^(?:19|20)\d\d$/;

/** How many letters [text] holds. */
export function letterCount(text: string): number {
  return text.match(LETTERS)?.length ?? 0;
}

const withoutEdgePunctuation = (word: string) =>
  word.replace(EDGE_PUNCTUATION, "");

/**
 * The label lines worth searching the catalog with, in label order, each
 * stripped of its kind words; a bracketed part is a line of its own. Drops
 * strength and volume statements, bare numbers, symbols, back-label
 * paragraphs, company lines, lines of nothing but kind words, and repeats.
 */
export function labelSearchQueries(
  lines: readonly string[],
  { limit = 6, maxLength = 40 }: { limit?: number; maxLength?: number } = {},
): string[] {
  const seen = new Set<string>();
  const queries: string[] = [];
  const parts = lines.filter((line) => !COMPANY_LINE.test(line))
    .flatMap((line) => line.split(BRACKET));
  for (const raw of parts) {
    const line = raw.replace(WHITESPACE, " ").trim();
    if (line.length > maxLength) continue;
    // A name that is a number ("1865", "1800"), which is no vintage.
    if (NUMBER_NAME.test(line) && !VINTAGE.test(line)) {
      if (!seen.has(line)) {
        seen.add(line);
        queries.push(line);
      }
      if (queries.length === limit) break;
      continue;
    }
    if (STRENGTH_OR_VOLUME_LINE.test(line)) continue;
    const words = line.split(" ")
      .map(withoutEdgePunctuation)
      .filter((word) => !LABEL_KIND_WORDS.has(dartLower(word)))
      .map(withoutJapaneseKind)
      .filter((word) => word.length > 0);
    const query = words.join(" ");
    if (letterCount(query) < 2) continue;
    const key = dartLower(query);
    if (seen.has(key)) continue;
    seen.add(key);
    queries.push(query);
    if (queries.length === limit) break;
  }
  return queries;
}

/** 제품명 or 품명 on a Korean back label, up to where its value starts. */
const PRODUCT_NAME_KEY =
  /(?:제\s*품\s*명|(?<![가-힣])품\s*명)[\s:：;》>\])\-]*/;

/**
 * Where the value ends: the next numbered field, a divider, or the name of
 * the field that follows on the same line.
 */
const PRODUCT_NAME_END =
  /\s[2-9]\s*[.,)]|[/|•·(（\[]|(?:\s\d)?\s*(?:식품\s*의?\s*유형|제품\s*유형|유형|원재료|에탄올|알코올|알콜|내용량|용량|원산지|업소명|수입|제조|도수|소비기한|유통기한|보관|반품)/;

/**
 * The drink's name as a Korean back label states it ("제품명: 그란츠
 * 트리플우드"), which is the one line of that label that names the drink.
 * `null` when no line carries the field with its value.
 */
export function labelProductName(lines: readonly string[]): string | null {
  for (const raw of lines) {
    const line = raw.replace(WHITESPACE, " ");
    const key = PRODUCT_NAME_KEY.exec(line);
    if (key === null) continue;
    let value = line.substring(key.index + key[0].length);
    const end = PRODUCT_NAME_END.exec(value);
    if (end !== null) value = value.substring(0, end.index);
    value = value.split(" ")
      .map(withoutEdgePunctuation)
      .filter((word) => word.length > 0)
      .join(" ");
    if (letterCount(value) >= 2) return value;
  }
  return null;
}

const HANGUL = /[가-힣]/;
const LATIN_LETTER = /[A-Za-z]/;

/**
 * The searches to try for a back label's product name: as printed, its
 * Korean words alone (the label often repeats the name in Latin letters),
 * and each without its last word, which is where a label adds what the
 * catalog leaves out ("디오씨지", "레이블").
 */
export function productNameQueries(name: string): string[] {
  const words = name.split(" ");
  const korean = words.filter((word) =>
    HANGUL.test(word) && !LATIN_LETTER.test(word)
  );
  const seen = new Set<string>();
  return [
    words,
    korean,
    ...(words.length > 1 ? [words.slice(0, words.length - 1)] : []),
    ...(korean.length > 1 ? [korean.slice(0, korean.length - 1)] : []),
  ]
    .map((variant) => variant.join(" "))
    .filter((query) => letterCount(query) >= 2)
    .filter((query) => {
      if (seen.has(query)) return false;
      seen.add(query);
      return true;
    });
}

/**
 * Each naming line joined with the next and with the one after it: a label
 * spreads a name over lines ("MONTES ALPHA", "CABERNET SAUVIGNON"), and only
 * the search for both finds that one drink among its maker's.
 */
export function labelPairQueries(queries: readonly string[]): string[] {
  const pairs: string[] = [];
  for (let i = 0; i + 1 < queries.length; i++) {
    pairs.push(`${queries[i]} ${queries[i + 1]}`);
  }
  for (let i = 0; i + 2 < queries.length; i++) {
    pairs.push(`${queries[i]} ${queries[i + 2]}`);
  }
  return pairs;
}

/** Words a Korean back label carries and a front label does not. */
const BACK_LABEL_WORD =
  /원재료|식품\s*의?\s*유형|수입\s*(?:원|업)|반품|소비자\s*분쟁|품목\s*보고|내용량/g;

export function isBackLabel(lines: readonly string[]): boolean {
  const text = lines.join(" ");
  return new Set(text.match(BACK_LABEL_WORD) ?? []).size >= 2;
}

/** Whether [line] names the company behind the bottle, not the drink. */
export const isCompanyLine = (line: string) => COMPANY_LINE.test(line);

/**
 * A price or a bullet in a list line ("- ", "B 59.0 / G 12.0", "19,900원"),
 * which is not part of the drink's name.
 */
const LIST_BULLET = /^[\s\-–—•·.*]+/;
const LIST_PRICE =
  /[₩￦]\s*\d[\d,.]*|\d[\d,.]*\s*(?:만\s*원|천\s*원|원|won|krw)|(?<![\p{L}\p{N}])[BG]\s*\d+(?:[.,]\d+)?(?![\p{L}\p{N}])|\d{1,3}(?:,\d{3})+|\d+\.\d+/giu;

export function listEntryName(line: string): string {
  return line
    .replace(LIST_PRICE, " ")
    .replace(LIST_BULLET, "")
    .replaceAll("/", " ")
    .replace(WHITESPACE, " ")
    .trim();
}
