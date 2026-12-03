// Weighs the drinks a label's line searches found and decides what the
// label shows: the second and third of the line search's three steps (find
// candidates, weigh them, decide).
//
// A drink's score is a sum of items, each one thing the label says for or
// against it, so a result can be read item by item ([LabelScore.explain])
// and one item changed without touching the rest. The numbers are in
// [LabelWeights] and the words' weights in words.ts. A change is measured
// with tools/label_bench/label_bench.ts.
import { compareNum, dartRound, dartSort } from "./dart.ts";
import type { LabelDrink, LabelFacts } from "./drink.ts";
import {
  isTooShortToRead,
  isVintageWord,
  LabelText,
  labelWords,
  withoutVintage,
} from "./text.ts";
import {
  isGrapeWord,
  isNameWord,
  isOwnWord,
  isPlaceKindWord,
  labelWordWeight,
} from "./words.ts";

/** How many drinks a line search answers for one line at most. */
export const LINE_ANSWERS = 20;

/** The numbers the line search weighs and decides by. */
export type LabelWeights = {
  /**
   * A word the label shows that the catalog's facts of the bottle account
   * for (its place, a grape, its producer) and its name does not, as a share
   * of the word's weight in a name.
   */
  facts: number;
  /** A place the bottle lies in is worth this share of its own place's for each step up. */
  placeStep: number;
  /** A bottle whose place the catalog lacks gets this share of what the best candidate got for its place. */
  placeUnknown: number;
  /** The label states the bottle's strength, or one a whole degree off. */
  strength: number;
  strengthElse: number;
  /** A bottle people know, and a producer's everyday bottle: first among drinks the label says equally much for. */
  known: number;
  staple: number;
  /** The label shows a grape the catalog does not give the bottle, and none it does. */
  otherGrape: number;
  /** The share of a name's words a label must show for the drink to be a candidate, and for it to be listed without asking. */
  candidateShare: number;
  sureShare: number;
  /** A candidate this close to the likeliest is not told apart from it. */
  tieMargin: number;
};

export const LABEL_WEIGHTS: Readonly<LabelWeights> = {
  facts: 1,
  placeStep: 0.5,
  placeUnknown: 0.5,
  strength: 0.2,
  strengthElse: 0.1,
  known: 0.1,
  staple: 0.15,
  otherGrape: 1,
  candidateShare: 0.5,
  sureShare: 0.75,
  tieMargin: 0.45,
};

/** One thing a label says for or against a drink. */
export class ScoreItem {
  constructor(
    readonly name: string,
    readonly value: number,
    readonly note = "",
  ) {}

  toString(): string {
    return `${this.name} ${this.value >= 0 ? "+" : ""}${fixed2(this.value)}${
      this.note === "" ? "" : ` (${this.note})`
    }`;
  }
}

/** Dart's `toStringAsFixed(2)`, which keeps the sign of -0. */
function fixed2(value: number): string {
  return Object.is(value, -0) ? "-0.00" : value.toFixed(2);
}

const sum = (items: readonly ScoreItem[]) =>
  items.reduce((total, item) => total + item.value, 0);

/**
 * A drink a label may show, with what the label says about it. A drink's
 * years are one drink: [rows] are its catalog rows, the one to show first.
 */
export class LabelScore {
  constructor(
    readonly rows: LabelDrink[],
    private readonly name: NameShown,
    readonly items: ScoreItem[],
  ) {}

  get drink(): LabelDrink {
    return this.rows[0];
  }
  get total(): number {
    return sum(this.items);
  }
  /** The share of the name's words the label shows. */
  get share(): number {
    return this.name.share;
  }
  /**
   * A word of the drink's own was read letter for letter, one that is not
   * the name of its place.
   */
  get exact(): boolean {
    return this.name.ownExact;
  }
  /** The label shows every word of the name. */
  get whole(): boolean {
    return this.name.whole;
  }

  explain(): string {
    const { name, name_en } = this.drink.drink;
    return `${fixed2(this.total)} ${name}${
      name_en === null ? "" : ` (${name_en})`
    } | ${this.items.join(" | ")}`;
  }
}

/** The drinks a label's searches found, likeliest first, and what to make of the likeliest. */
export type LabelRanking = {
  scores: LabelScore[];
  /** The catalog rows to show: every row of each drink, or one a drink when [tied]. */
  matches: LabelDrink[];
  /** The label shows most of the likeliest drink's name, a word of its own letter for letter, and no other drink as well. */
  sure: boolean;
  /** The label does not tell the likeliest drink from another. */
  tied: boolean;
  /** The drinks found that the label does not name, each with why, the ones it shows most of first. */
  passedOver: string[];
};

export const NO_RANKING: LabelRanking = {
  scores: [],
  matches: [],
  sure: false,
  tied: false,
  passedOver: [],
};

export type RankOptions = {
  /** The label's lines. */
  labelLines: readonly string[];
  /** The lines in the label's largest letters, then those with its next largest added. */
  nameTiers?: readonly (readonly string[])[] | null;
  /** The price tag under the bottle. */
  tagLines?: readonly string[];
  /** The lines sure enough to take a strength from; all of them when not given. */
  surelyRead?: readonly string[] | null;
  /** Every drink found is a candidate: a back label's 제품명 field names the drink. */
  trustSearch?: boolean;
  limit?: number;
  weights?: Readonly<LabelWeights>;
};

/**
 * Orders the drinks the searches found ([hits], a list per search, best
 * first) by what the label says of each.
 *
 * A drink is a candidate only when the label shows a word of its own and at
 * least [LabelWeights.candidateShare] of its name. A candidate must show a
 * word of its own in the first name tier that names any drink, because a
 * label prints its name large and the rest small. Tag lines weigh the
 * label's candidates and make no drink a candidate.
 */
export function rankLabelCandidates(
  hits: readonly (readonly LabelDrink[])[],
  {
    labelLines,
    nameTiers = null,
    tagLines = [],
    surelyRead = null,
    trustSearch = false,
    limit = LINE_ANSWERS,
    weights = LABEL_WEIGHTS,
  }: RankOptions,
): LabelRanking {
  const label = new LabelText(labelLines);
  const withTag = tagLines.length === 0
    ? label
    : new LabelText([...labelLines, ...tagLines]);
  const found = drinksFound(hits);
  let candidates = found.filter((candidate) =>
    trustSearch || candidate.isNamedBy(label, weights.candidateShare)
  );
  for (const tier of nameTiers ?? []) {
    const large = new LabelText(tier);
    const named = candidates.filter((candidate) =>
      candidate.showsOwnWordIn(large)
    );
    if (named.length === 0) continue;
    candidates = named;
    break;
  }
  const passedOver = dartSort(
    found.filter((candidate) => !candidates.includes(candidate)),
    (a, b) => compareNum(b.shownIn(label).worth, a.shownIn(label).worth),
  ).map((candidate) => candidate.whyPassedOver(label, weights.candidateShare));
  if (candidates.length === 0) {
    return { ...NO_RANKING, passedOver };
  }

  const strengths = strengthsStated(surelyRead ?? labelLines);
  const facts = new Map<Candidate, ScoreItem[]>(
    candidates.map((candidate) => [
      candidate,
      candidate.factsShown(withTag, weights),
    ]),
  );
  const placeOf = (candidate: Candidate) =>
    facts.get(candidate)!.filter((item) => item.name === "place")
      .reduce((total, item) => total + item.value, 0);
  const bestPlace = candidates.map(placeOf).reduce((a, b) => a > b ? a : b);
  // The grapes the label shows, of those the catalog gives the drinks found.
  const grapesShown = new Set<string>();
  for (const candidate of candidates) {
    for (const grape of candidate.grapes) {
      if (grape.split("_").every((word) => label.shows(word) === 1)) {
        grapesShown.add(grape);
      }
    }
  }
  const scores = candidates.map((candidate) =>
    candidate.score({
      label,
      withTag,
      facts: facts.get(candidate)!,
      bestPlace,
      grapesShown,
      strengths,
      weights,
    })
  );
  const votes = new Map<LabelScore, number>(
    scores.map((score, index) => [score, candidates[index].votes]),
  );
  dartSort(scores, (a, b) => {
    const byScore = compareNum(b.total, a.total);
    return byScore !== 0 ? byScore : compareNum(votes.get(b)!, votes.get(a)!);
  });

  const best = scores[0];
  // A name shown whole is told apart from one shown in part, however close
  // their scores.
  const tied = scores.slice(1).some((other) =>
    (other.whole || !best.whole) &&
    other.total > best.total - weights.tieMargin
  );
  return {
    scores,
    matches: scores.flatMap((score) =>
      tied ? score.rows.slice(0, 1) : score.rows
    ).slice(0, limit),
    sure: best.share >= weights.sureShare && best.exact && !tied,
    tied,
    passedOver,
  };
}

/**
 * The drinks among [hits], a drink's years together, each with how many
 * searches found it and how high.
 */
function drinksFound(hits: readonly (readonly LabelDrink[])[]): Candidate[] {
  const votes = new Map<string, number>();
  const rows = new Map<string, LabelDrink>();
  for (const list of hits) {
    list.forEach((row, rank) => {
      const id = row.drink.id;
      votes.set(id, (votes.get(id) ?? 0) + (LINE_ANSWERS - rank));
      if (!rows.has(id)) rows.set(id, row);
    });
  }
  const byDrink = new Map<string, LabelDrink[]>();
  for (const row of rows.values()) {
    const key = withoutVintage(row.drink.name);
    const years = byDrink.get(key);
    if (years) years.push(row);
    else byDrink.set(key, [row]);
  }
  return [...byDrink.values()].map((years) =>
    new Candidate(
      dartSort(
        years,
        (a, b) => compareNum(votes.get(b.drink.id)!, votes.get(a.drink.id)!),
      ),
      years.map((row) => votes.get(row.drink.id)!).reduce((a, b) =>
        a > b ? a : b
      ),
    )
  );
}

/** What a label shows of one name. */
class NameShown {
  /** What the words read say for the drink: each by its weight. */
  seen = 0;
  /**
   * How many of the name's words were read, of how many. A grape left
   * unread is one word however many spell it.
   */
  read = 0;
  words = 0;
  ownShown = false;
  ownExact = false;
  ownMissed = false;
  whole = true;
  readonly shown: string[] = [];
  readonly missed: string[] = [];

  /** The share of the name the label shows. */
  get share(): number {
    return this.words === 0 ? 0 : this.read / this.words;
  }

  /** Every word of the drink's own was read: all of its name but the grape and the kind. */
  get brand(): boolean {
    return this.ownShown && !this.ownMissed;
  }

  /** What the reading says for the name: a name half shown is worth half of what was read of it. */
  get worth(): number {
    return this.seen * this.share;
  }
}

function nameShown(
  name: string,
  text: LabelText,
  placeWords: ReadonlySet<string> = new Set(),
): NameShown {
  const result = new NameShown();
  // The words of the grape being read, and how many of them were found.
  let grapeWords = 0;
  let grapeRead = 0;
  const endGrape = () => {
    if (grapeWords === 0) return;
    result.words += grapeRead === 0 ? 1 : grapeWords;
    result.read += grapeRead;
    grapeWords = 0;
    grapeRead = 0;
  };

  const met = new Set<string>();
  for (const word of labelWords(name)) {
    // The year is the bottling, not the name.
    if (met.has(word)) continue;
    met.add(word);
    if (isVintageWord(word)) continue;
    if (isTooShortToRead(word)) {
      // A read cannot tell "M" or "XR" from a scrap: a word of the name that
      // short counts as not shown, and any other is no part of it.
      if (!isNameWord(word)) continue;
      endGrape();
      result.words += 1;
      result.whole = false;
      result.missed.push(word);
      continue;
    }
    const found = text.shows(word);
    result.seen += found * labelWordWeight(word);
    if (isGrapeWord(word)) {
      grapeWords += 1;
      grapeRead += found;
    } else {
      endGrape();
      result.words += 1;
      result.read += found;
    }
    if (found === 0) {
      result.whole = false;
      result.missed.push(word);
      if (isOwnWord(word)) result.ownMissed = true;
      continue;
    }
    result.shown.push(word);
    if (isOwnWord(word)) {
      result.ownShown = true;
      if (found === 1 && !placeWords.has(word)) result.ownExact = true;
    }
  }
  endGrape();
  return result;
}

const YEAR_IN_NAME = /(?:19|20)\d\d(?!\d)/;
const STRENGTH_STATED = /(\d{1,2}(?:[.,]\d{1,2})?)\s*%/g;

/** The strengths a label states ("ALC. 13.5% VOL"), in percent. */
function strengthsStated(lines: readonly string[]): number[] {
  const out: number[] = [];
  for (const line of lines) {
    for (const match of line.matchAll(STRENGTH_STATED)) {
      const percent = Number(match[1].replace(",", "."));
      if (!Number.isNaN(percent)) out.push(percent);
    }
  }
  return out.filter((percent) => percent >= 2 && percent <= 75);
}

type ScoreInput = {
  label: LabelText;
  withTag: LabelText;
  facts: ScoreItem[];
  bestPlace: number;
  grapesShown: ReadonlySet<string>;
  strengths: number[];
  weights: Readonly<LabelWeights>;
};

class Candidate {
  /** The words of the drink's catalog names; its other names are left out. */
  private readonly nameWords: Set<string>;
  /** The names the bottle goes by besides its catalog names ('真澄 銀撰'). */
  private readonly otherNames: string[];
  private readonly facts: LabelFacts[];
  /** The grape keys the catalog gives the drink. */
  readonly grapes: Set<string>;
  /** The words of the places the drink lies in. */
  private readonly placeWords: Set<string>;

  constructor(
    /** The drink's catalog rows, the one most searches found first. */
    readonly rows: LabelDrink[],
    readonly votes: number,
  ) {
    this.facts = rows.map((row) => row.facts).filter((facts) =>
      facts !== null
    ) as LabelFacts[];
    this.nameWords = new Set([
      ...rows.flatMap((row) => labelWords(row.drink.name)),
      ...rows.flatMap((row) => labelWords(row.drink.name_en ?? "")),
    ]);
    this.otherNames = [...new Set(this.facts.flatMap((facts) => facts.names))];
    this.grapes = new Set(this.facts.flatMap((facts) => facts.grapes));
    this.placeWords = new Set(
      this.facts.flatMap((facts) =>
        facts.regions.flatMap((place) => place.flatMap(labelWords))
      ),
    );
  }

  /**
   * How much of the drink's name [text] shows, in Korean, in English or as
   * another name it goes by.
   */
  private shownAll(text: LabelText): NameShown[] {
    const first = this.rows[0].drink;
    return [
      nameShown(first.name, text, this.placeWords),
      nameShown(first.name_en ?? "", text, this.placeWords),
      ...this.otherNames.map((name) => nameShown(name, text, this.placeWords)),
    ];
  }

  /** The name [text] says more for. */
  shownIn(text: LabelText): NameShown {
    return this.shownAll(text).reduce((a, b) => b.worth > a.worth ? b : a);
  }

  showsOwnWordIn(text: LabelText): boolean {
    return this.shownAll(text).some((shown) => shown.ownShown);
  }

  /**
   * A label names a drink only when it shows a word of the drink's own, and
   * either [share] of one of its names or every word of its own.
   */
  isNamedBy(label: LabelText, share: number): boolean {
    return this.shownAll(label).some((shown) =>
      shown.ownShown && (shown.share >= share || shown.brand)
    );
  }

  whyPassedOver(label: LabelText, share: number): string {
    const shown = this.shownIn(label);
    const why = !this.isNamedBy(label, share)
      ? shown.ownShown
        ? `under ${dartRound(share * 100)}% of the name`
        : "no word of its own"
      : "none of its own words in the large letters";
    return `${this.rows[0].drink.name}: ${shown.shown.join(" ")} ${
      dartRound(shown.share * 100)
    }%, ${why}`;
  }

  /**
   * The words [text] shows that the catalog's facts of the drink account for
   * and its name does not, an item for each fact: the places it lies in, its
   * grapes, its producer. A word counts once.
   */
  factsShown(text: LabelText, weights: Readonly<LabelWeights>): ScoreItem[] {
    const counted = new Set(this.nameWords);
    const item = (
      name: string,
      words: string[],
      note: string,
      share = 1,
    ): ScoreItem | null => {
      const added = words.filter((word) => {
        if (counted.has(word)) return false;
        counted.add(word);
        return true;
      });
      if (added.length === 0) return null;
      return new ScoreItem(
        name,
        weights.facts * share *
          added.reduce((total, word) => total + labelWordWeight(word), 0),
        note,
      );
    };

    const items: (ScoreItem | null)[] = [];
    for (const facts of this.facts) {
      facts.regions.forEach((place, steps) => {
        for (const name of place.filter((name) => showsPlace(text, name))) {
          items.push(
            item("place", wordsOfPlace(name), name, weights.placeStep ** steps),
          );
        }
      });
      for (const grape of facts.grapes) {
        if (grape.split("_").every((word) => text.shows(word) === 1)) {
          items.push(item("grape", grape.split("_"), grape));
        }
      }
      for (const name of facts.producer) {
        const own = ownWords(name);
        if (own.length > 0 && own.every((word) => text.shows(word) > 0)) {
          items.push(item("producer", own, name));
        }
      }
    }
    return items.filter((found) => found !== null);
  }

  score(
    { label, withTag, facts, bestPlace, grapesShown, strengths, weights }:
      ScoreInput,
  ): LabelScore {
    const otherGrapes = [...grapesShown].filter((grape) =>
      !this.grapes.has(grape)
    );
    const grapeMissed = this.grapes.size > 0 && otherGrapes.length > 0 &&
      ![...this.grapes].some((grape) => grapesShown.has(grape));
    const name = this.shownIn(withTag);
    const items: ScoreItem[] = [
      new ScoreItem("name", name.seen, name.shown.join(" ")),
    ];
    if (name.missed.length > 0) {
      items.push(
        new ScoreItem("unseen", name.worth - name.seen, name.missed.join(" ")),
      );
    }
    items.push(...facts);
    if (
      bestPlace > 0 && this.facts.every((facts) => facts.regions.length === 0)
    ) {
      items.push(
        new ScoreItem(
          "place",
          weights.placeUnknown * bestPlace,
          "not on record",
        ),
      );
    }
    if (grapeMissed) {
      items.push(
        new ScoreItem("grape", -weights.otherGrape, otherGrapes.join(" ")),
      );
    }
    const strength = this.strength(strengths, weights);
    if (strength !== null) items.push(strength);
    if (this.facts.some((facts) => facts.known)) {
      items.push(new ScoreItem("known", weights.known));
    }
    if (this.facts.some((facts) => facts.staple)) {
      items.push(new ScoreItem("staple", weights.staple));
    }
    return new LabelScore(this.rowsFor(withTag), this.shownIn(label), items);
  }

  /** The drink's rows with the year the label shows first. */
  private rowsFor(text: LabelText): LabelDrink[] {
    const yearShown = (row: LabelDrink) => {
      const year = row.facts?.vintageYear?.toString() ??
        YEAR_IN_NAME.exec(row.drink.name)?.[0];
      return year !== undefined && text.shows(year) === 1;
    };
    const shown = this.rows.find(yearShown);
    return shown === undefined
      ? this.rows
      : [shown, ...this.rows.filter((row) => row !== shown)];
  }

  private strength(
    stated: number[],
    weights: Readonly<LabelWeights>,
  ): ScoreItem | null {
    const known = this.rows.map((row) => row.drink.abv).filter((abv) =>
      abv !== null
    ) as number[];
    if (stated.length === 0 || known.length === 0) return null;
    const nearest = stated.flatMap((label) =>
      known.map((abv) => Math.abs(label - abv))
    ).reduce((a, b) => a < b ? a : b);
    if (nearest < 0.05) return new ScoreItem("strength", weights.strength);
    return nearest >= 1
      ? new ScoreItem("strength", -weights.strengthElse)
      : null;
  }
}

/** The words of a producer's name that are its own. */
function ownWords(name: string): string[] {
  return labelWords(name).filter((word) =>
    !isTooShortToRead(word) && isOwnWord(word)
  );
}

/**
 * The words that stand for the place [name]: the ones not many places share
 * ("colchagua" of Colchagua Valley), or all of them when it has no such word.
 */
function wordsOfPlace(name: string): string[] {
  const words = labelWords(name).filter((word) => !isTooShortToRead(word));
  const own = words.filter((word) => !isPlaceKindWord(word));
  return own.length === 0 ? words : own;
}

/** Whether [text] shows every word that stands for the place [name]. */
function showsPlace(text: LabelText, name: string): boolean {
  const words = wordsOfPlace(name);
  return words.length > 0 && words.every((word) => text.shows(word) > 0);
}
