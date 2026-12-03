// A drink as the label searches answer it: the contract's Drink, which the
// app is answered with, and what the catalog knows of the bottle that its
// label can show, which weighs it against the label and never leaves here.
import type { Drink } from "../contract/api.g.ts";

export type LabelFacts = {
  vintageYear: number | null;
  ageYears: number | null;
  /** Grape keys ('cabernet_sauvignon'). */
  grapes: string[];
  /** The names the bottle goes by besides its catalog names, as its label prints them in its own script ('真澄 銀撰'). */
  names: string[];
  /** The bottle's place first, then each place it lies in; a place is the names it goes by. */
  regions: string[][];
  /** The names the producer goes by. */
  producer: string[];
  /** A bottle picked by hand as one people know, and the producer's everyday bottle among those. */
  known: boolean;
  staple: boolean;
};

export type LabelDrink = {
  drink: Drink;
  /** `null` when the search gave none. */
  facts: LabelFacts | null;
};

/** A drink the word search answered, with how much each word of its names says and how much the words read found of it. */
export type LabelCandidate = {
  drink: LabelDrink;
  /** The catalog's kind of drink ('wine', 'whisky', 'sake', 'korean_traditional'). */
  kind: string;
  nameRarity: Map<string, number>;
  found: number;
};

/** The catalog's label facts as the search functions answer them; `null` for anything else. */
export function labelFactsFrom(value: unknown): LabelFacts | null {
  if (!value || typeof value !== "object" || Array.isArray(value)) return null;
  const fields = value as Record<string, unknown>;
  const names = (list: unknown): string[] =>
    Array.isArray(list)
      ? list.filter((name): name is string =>
        typeof name === "string" && name.trim() !== ""
      ).map((name) => name.trim())
      : [];
  const { vintage, age, regions } = fields;
  return {
    vintageYear: typeof vintage === "number" ? Math.trunc(vintage) : null,
    ageYears: typeof age === "number" ? age : null,
    grapes: names(fields.grapes),
    names: names(fields.names),
    regions: Array.isArray(regions)
      ? regions.map(names).filter((place) => place.length > 0)
      : [],
    producer: names(fields.producer),
    known: fields.known === true,
    staple: fields.staple === true,
  };
}
