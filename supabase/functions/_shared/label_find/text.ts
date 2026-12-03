// Text as the label search compares it: a drink's name and the lines read
// off a label, folded to one spelling and cut into words.
import { dartLower } from "./dart.ts";

const APOSTROPHE = /['’‘`´]/g;
const WORD_RUN = /[a-z]+|\d+|[가-힣]+|[぀-ヿ㐀-鿿]+/g;
const LATIN_RUN = /^[a-z]+$/;
const DIGIT_RUN = /^\d+$/;
const HANGUL_RUN = /^[가-힣]+$/;
const NOT_LETTER_OR_DIGIT = /[^\p{L}\p{N}]/gu;
const VINTAGE_WORD = /^(?:19|20)\d\d$/;
const VINTAGE_IN_NAME = /\s*(?:19|20)\d\d(?!\d)/g;

const ACCENTED = "àáâãäåçèéêëìíîïñòóôõöùúûüýÿ";
const PLAIN = "aaaaaaceeeeiiiinooooouuuuyy";

/** Spellings an import label uses for a word the catalog writes one way. */
const CATALOG_SPELLING: readonly [string, string][] = [
  ["레이블", "라벨"],
  ["카버네", "까베르네"],
  ["카베르네", "까베르네"],
  ["까베네", "까베르네"],
  ["까쇼", "까베르네 소비뇽"],
  ["쇼비뇽", "소비뇽"],
  ["쏘비뇽", "소비뇽"],
  ["샤도네이", "샤르도네"],
  ["샤도네", "샤르도네"],
  ["시라즈", "쉬라즈"],
  ["삐노", "피노"],
  ["누아르", "누아"],
  ["메를롯", "메를로"],
  ["멜롯", "메를로"],
];

/**
 * Lower case, in the catalog's spelling, without accents and apostrophes,
 * so "Grant's" and "Rosé" compare as "grants" and "rose".
 */
export function foldLabelText(text: string): string {
  let lower = dartLower(text).replace(APOSTROPHE, "");
  for (const [label, catalog] of CATALOG_SPELLING) {
    lower = lower.replaceAll(label, catalog);
  }
  let folded = "";
  for (const char of lower) {
    const at = ACCENTED.indexOf(char);
    folded += at < 0 ? char : PLAIN[at];
  }
  return folded;
}

/**
 * The words of [text] once folded, in order: runs of Latin letters, of
 * digits, of Hangul and of kana or kanji.
 */
export function labelWords(text: string): string[] {
  return foldLabelText(text).match(WORD_RUN) ?? [];
}

export const isLatinWord = (word: string) => LATIN_RUN.test(word);
export const isNumberWord = (word: string) => DIGIT_RUN.test(word);

/** A year a bottle can carry ("2019"), which is its bottling and not its name. */
export const isVintageWord = (word: string) => VINTAGE_WORD.test(word);

/** A drink's name without its year: one drink's years are one drink. */
export const withoutVintage = (name: string) =>
  name.replace(VINTAGE_IN_NAME, "");

/**
 * A word a label read cannot be checked for: one or two Latin letters
 * ("M", "XR") or a single Korean syllable are no different from a scrap.
 */
export function isTooShortToRead(word: string): boolean {
  return isLatinWord(word)
    ? word.length < 3
    : !isNumberWord(word) && word.length < 2;
}

/** What a label's lines hold, ready to be asked whether they show a word. */
export class LabelText {
  /** Every word read, as read. */
  readonly words = new Set<string>();
  private readonly latin = new Set<string>();
  private readonly squeezed: string[] = [];

  constructor(lines: Iterable<string>) {
    for (const line of lines) {
      const folded = foldLabelText(line);
      this.squeezed.push(folded.replace(NOT_LETTER_OR_DIGIT, ""));
      let before: string | null = null;
      for (const word of folded.match(WORD_RUN) ?? []) {
        this.words.add(word);
        if (isLatinWord(word)) {
          this.latin.add(word);
          // "T IPLE" is "TRIPLE" read with a gap.
          if (before !== null) this.latin.add(`${before}${word}`);
          before = word;
        } else {
          before = null;
        }
      }
    }
  }

  /**
   * How surely the lines show [word], a word of a folded name: 1 as
   * written, 0.8 a letter or two off (which only a longer word can afford),
   * 0 not at all. A Korean word is looked for inside the line, since a
   * label runs Korean words together.
   */
  shows(word: string): number {
    if (isNumberWord(word)) return this.words.has(word) ? 1 : 0;
    if (isLatinWord(word)) return this.showsLatin(word);
    if (this.squeezed.some((line) => line.includes(word))) return 1;
    return this.showsHangulNearly(word);
  }

  private showsLatin(word: string): number {
    if (this.latin.has(word)) return 1;
    const allowed = word.length >= 9 ? 2 : word.length >= 5 ? 1 : 0;
    if (allowed === 0) return 0;
    for (const read of this.latin) {
      if (Math.abs(read.length - word.length) > allowed) continue;
      if (editDistance(read, word, allowed) <= allowed) return 0.8;
    }
    return 0;
  }

  /**
   * A Korean word read one stroke off ("가쿠반" for 가쿠빈), which only a
   * word of three syllables or more can afford.
   */
  private showsHangulNearly(word: string): number {
    if (word.length < 3 || !HANGUL_RUN.test(word)) return 0;
    const wordStrokes = strokes(word);
    for (const line of this.squeezed) {
      for (let at = 0; at + word.length <= line.length; at++) {
        const read = line.substring(at, at + word.length);
        if (!HANGUL_RUN.test(read)) continue;
        if (editDistance(strokes(read), wordStrokes, 1) <= 1) return 0.8;
      }
    }
    return 0;
  }
}

/**
 * A Korean word as its consonants and vowels, three to a syllable, so two
 * words one stroke apart differ by one letter.
 */
function strokes(word: string): string {
  let out = "";
  for (const char of word) {
    const code = char.codePointAt(0)! - 0xAC00;
    out += String.fromCharCode(0x1100 + Math.trunc(code / 588)) +
      String.fromCharCode(0x1161 + Math.trunc((code % 588) / 28)) +
      String.fromCharCode(0x11A7 + code % 28);
  }
  return out;
}

/** Edits between [a] and [b], or more than [cap] once it is past it. */
function editDistance(a: string, b: string, cap: number): number {
  let previous = Array.from({ length: b.length + 1 }, (_, i) => i);
  for (let i = 1; i <= a.length; i++) {
    const current = new Array<number>(b.length + 1).fill(i);
    let rowBest = i;
    for (let j = 1; j <= b.length; j++) {
      const swap = previous[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1);
      const drop = previous[j] + 1;
      const add = current[j - 1] + 1;
      const cell = swap < drop
        ? (swap < add ? swap : add)
        : (drop < add ? drop : add);
      current[j] = cell;
      if (cell < rowBest) rowBest = cell;
    }
    if (rowBest > cap) return cap + 1;
    previous = current;
  }
  return previous[b.length];
}
