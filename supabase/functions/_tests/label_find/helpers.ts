// Drinks, lines and catalogs for the label search's tests.
import type { Drink } from "../../_shared/contract/api.g.ts";
import type {
  LabelCandidate,
  LabelDrink,
  LabelFacts,
} from "../../_shared/label_find/drink.ts";
import type { ReadLine } from "../../_shared/label_find/layout.ts";
import type { PhotoVector } from "../../_shared/label_find/photo_alike.ts";
import {
  type LabelCatalog,
  LabelSearchFailed,
} from "../../_shared/label_find/line_search.ts";
import { labelMatchWords } from "../../_shared/label_find/match.ts";

export const NO_FACTS: LabelFacts = {
  vintageYear: null,
  ageYears: null,
  grapes: [],
  names: [],
  regions: [],
  producer: [],
  known: false,
  staple: false,
};

/** A catalog drink as the label searches answer it. */
export function drink(
  id: string,
  name: string,
  nameEn: string | null = null,
  { abv = null, facts = null }: {
    abv?: number | null;
    facts?: Partial<LabelFacts> | null;
  } = {},
): LabelDrink {
  return {
    drink: {
      id,
      name,
      name_en: nameEn,
      category: "whisky",
      category_key: "whisky",
      style_key: null,
      style_label: null,
      abv,
      country_code: null,
      region: null,
      photo_url: null,
    },
    facts: facts === null ? null : { ...NO_FACTS, ...facts },
  };
}

/** A line read off a photo. */
export function line(
  text: string,
  {
    left = 0.2,
    top = 0.4,
    width = 0.6,
    height = 0.05,
    confidence = 1,
  }: Partial<Omit<ReadLine, "text">> = {},
): ReadLine {
  return { text, left, top, width, height, confidence };
}

/** A drink the word search answered, every word of its names of rarity 7. */
export function candidate(
  id: string,
  name: string,
  nameEn: string,
  { producer = [], found = 10, age = null }: {
    producer?: string[];
    found?: number;
    age?: number | null;
  } = {},
): LabelCandidate {
  const words = [...labelMatchWords(nameEn), ...labelMatchWords(name)];
  return {
    drink: drink(id, name, nameEn, { facts: { producer, ageYears: age } }),
    kind: "whisky",
    nameRarity: new Map(words.map((word) => [word, 7])),
    found,
  };
}

/**
 * A catalog that answers each line from [byLine] and the words with the
 * [most] most found of [listed] and the drinks of the ids asked besides,
 * most found first and by id; a line in [failing] fails its call. The
 * picture search answers [alike], set by the test that asks it.
 */
export class FakeLabelCatalog implements LabelCatalog {
  readonly lineCalls: string[][] = [];
  readonly wordCalls: { words: string[]; alsoIds: string[]; most: number }[] =
    [];
  readonly photoCalls: { vector: PhotoVector; most: number }[] = [];
  /** The picture search's drinks, nearest first; an [Error] fails the search. */
  alike: Drink[] | Error = [];

  constructor(
    private readonly byLine: Record<string, LabelDrink[]> = {},
    private readonly listed: LabelCandidate[] = [],
    private readonly found = listed.length,
    private readonly failing: ReadonlySet<string> = new Set(),
  ) {}

  byLines(lines: readonly string[]): Promise<LabelDrink[][]> {
    this.lineCalls.push([...lines]);
    if (lines.some((query) => this.failing.has(query))) {
      return Promise.reject(new LabelSearchFailed());
    }
    return Promise.resolve(lines.map((query) => this.byLine[query] ?? []));
  }

  byPhotoVector(vector: PhotoVector, most: number): Promise<Drink[]> {
    this.photoCalls.push({ vector, most });
    return this.alike instanceof Error
      ? Promise.reject(this.alike)
      : Promise.resolve(this.alike.slice(0, most));
  }

  byWords(
    words: readonly string[],
    alsoIds: readonly string[],
    most: number,
  ): Promise<LabelCandidate[]> {
    this.wordCalls.push({ words: [...words], alsoIds: [...alsoIds], most });
    const byWords = [...this.listed.slice(0, this.found)].sort((a, b) =>
      b.found - a.found
    );
    const answer = [
      ...new Set([
        ...byWords.slice(0, most),
        ...this.listed.filter((one) => alsoIds.includes(one.drink.drink.id)),
      ]),
    ].sort((a, b) =>
      b.found - a.found ||
      (a.drink.drink.id < b.drink.drink.id ? -1 : 1)
    );
    return Promise.resolve(answer);
  }
}
