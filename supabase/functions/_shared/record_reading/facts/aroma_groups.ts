/**
 * The groups the aromas a reader can pick fall in: the dictionary's aroma
 * families that hold an offered aroma (catalog/dictionary/senses.json), so
 * 사과 and 체리 are 과일 and 누룩 and 요거트 발효·효모. Read by every part
 * that speaks of aromas by group (the card's name, a bottle's tags). Each
 * group carries the word a card's name calls it by; a family without one is
 * no group.
 */
import { SENSE_ROWS } from "../dictionary/aromas.ts";

export type AromaGroupKey = string;

export type AromaGroup = Readonly<{
  key: AromaGroupKey;
  /** The word of the group in a card's name (프루티, 떼루아). */
  name_word: string;
  aromas: readonly string[];
}>;

/** The groups in the dictionary's order, which breaks ties between names. */
export const AROMA_GROUPS: readonly AromaGroup[] = (() => {
  const groups = new Map<string, { name_word: string; aromas: string[] }>();
  for (const row of SENSE_ROWS) {
    if (!row.word.choice || row.type !== "aroma" || !row.family) continue;
    const { key, name_word } = row.family;
    // A family with no name word (복합·특이: 소독약, 젖은 종이 …) is no
    // group: its aromas never name a card.
    if (!name_word) continue;
    let group = groups.get(key);
    if (!group) {
      group = { name_word, aromas: [] };
      groups.set(key, group);
    }
    group.aromas.push(row.word.key);
  }
  return Object.freeze(
    [...groups].map(([key, group]) =>
      Object.freeze({
        key,
        name_word: group.name_word,
        aromas: Object.freeze(group.aromas),
      })
    ),
  );
})();

const GROUP_OF: ReadonlyMap<string, AromaGroupKey> = new Map(
  AROMA_GROUPS.flatMap((group) =>
    group.aromas.map((aroma) => [aroma, group.key])
  ),
);

/** The group of an aroma, or null for one that belongs to none. */
export function groupOfAroma(aroma: string): AromaGroupKey | null {
  return GROUP_OF.get(aroma) ?? null;
}
