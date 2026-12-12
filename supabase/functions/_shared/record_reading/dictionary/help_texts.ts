/**
 * 도움말 글: what a help balloon, a bottle's facts and 나의 용어 사전 say a
 * term is. The texts are kept in the database (dictionary_help), one per
 * drink, so a text is fixed or hidden there without a deploy; help_live.ts
 * reads them in. No card sentence is decided by them: what a card is
 * written from stays in the dictionary files.
 *
 * A producer's text is its house style's (producer_styles), read with it.
 */
import type { Term } from "./dictionary.ts";

/** The drink a text of every drink is filed under (the words for what is sensed). */
const EVERY_DRINK = "all";

let texts: ReadonlyMap<string, string> = new Map();
/** How many times the texts were taken in: what is built from them is built again when it moves. */
let taken = 0;

const keyOf = (drink: string, type: string, key: string) =>
  `${drink}|${type}|${key}`;

/** Takes in the shown texts, "drink|term_type|term_key" to the text, in place of those read before. */
export function useHelpTexts(shown: Readonly<Record<string, string>>): void {
  texts = new Map(Object.entries(shown));
  taken++;
}

/**
 * What [build] makes of the texts, made again once they are read anew. A
 * table of the help words is built on first use, never as its module loads:
 * a function loads its modules before it has read the texts.
 */
export function builtFromHelp<T>(build: () => T): () => T {
  let builtAt = -1;
  let built: T;
  return () => {
    if (builtAt !== taken) {
      built = build();
      builtAt = taken;
    }
    return built;
  };
}

/** The text of a term as [drink] tells it, or as every drink does; null when there is none. */
export function helpText(
  drink: string,
  type: string,
  key: string,
): string | null {
  return texts.get(keyOf(drink, type, key)) ??
    texts.get(keyOf(EVERY_DRINK, type, key)) ?? null;
}

/**
 * What the help says a term is, as a bottle of [drink] reads it. With no
 * drink it is the first drink the term is of, in the dictionary's order.
 */
export function helpOf(term: Term, drink?: string | null): string | null {
  if (term.type === "producer") return term.summary ?? null;
  const of = drink ?? term.categories?.[0] ?? EVERY_DRINK;
  return helpText(of, term.type, term.key);
}
