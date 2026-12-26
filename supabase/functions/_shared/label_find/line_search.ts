// Finds the drinks a photo's lines name by searching them as a typed name
// is searched: which lines are searched (queries.ts), what the catalog
// answers, and how the drinks found are weighed and decided (score.ts).
import type { Drink } from "../contract/api.g.ts";
import type { LabelCandidate, LabelDrink } from "./drink.ts";
import { compareNum, dartSort } from "./dart.ts";
import { groupLines, LabelGroup, type ReadLine } from "./layout.ts";
import type { PhotoVector } from "./photo_alike.ts";
import {
  isBackLabel,
  isCompanyLine,
  labelPairQueries,
  labelProductName,
  labelSearchQueries,
  listEntryName,
  productNameQueries,
} from "./queries.ts";
import {
  LABEL_WEIGHTS,
  type LabelRanking,
  type LabelWeights,
  LINE_ANSWERS,
  NO_RANKING,
  rankLabelCandidates,
} from "./score.ts";

/** The catalog searches the label search asks. */
export interface LabelCatalog {
  /**
   * The drinks each of [lines] names, line by line, likeliest first and at
   * most [LINE_ANSWERS] a line; a name read a letter or two wrong is found
   * too. At most [LINES_PER_CALL] lines.
   */
  byLines(lines: readonly string[]): Promise<LabelDrink[][]>;

  /**
   * The drinks one of whose name words looks like one of [words], most found
   * first and at most [most] of them, and the drinks of [alsoIds] whatever
   * their words.
   */
  byWords(
    words: readonly string[],
    alsoIds: readonly string[],
    most: number,
  ): Promise<LabelCandidate[]>;

  /**
   * The drinks whose catalog photo looks most like the bottle photo a
   * picture model read as [vector], nearest first and at most [most].
   */
  byPhotoVector(vector: PhotoVector, most: number): Promise<Drink[]>;
}

/** A catalog search failed: the database refused or did not answer in time. */
export class LabelSearchFailed extends Error {
  constructor(reason = "label_search_failed", readonly code?: string) {
    super(reason);
    this.name = "LabelSearchFailed";
  }
}

/** What a label read found: the lines searched, and the drinks, likeliest first. */
export type LabelSearch = {
  /** The product name of a back label, or the naming lines of a front one. */
  queries: string[];
  matches: LabelDrink[];
  /** The photo shows a back label: its fields, and no product name the catalog knows. */
  backSide: boolean;
  /** The label shows most of the likeliest drink's name, a word of its own letter for letter. */
  sure: boolean;
  /** The label names a brand and not which bottle of it. */
  tied: boolean;
  /** Why the drinks stand in this order, a line per drink; for reading a result. */
  explained: string[];
  /** How much of the likeliest drink's name the label shows, 0 to 1. */
  share: number;
  /** The likeliest drink's score. */
  score: number;
};

export function labelSearch(
  queries: string[],
  matches: LabelDrink[],
  fields: Partial<LabelSearch> = {},
): LabelSearch {
  return {
    queries,
    matches,
    backSide: false,
    sure: false,
    tied: false,
    explained: [],
    share: 0,
    score: 0,
    ...fields,
  };
}

function ranked(
  queries: string[],
  ranking: LabelRanking,
  { backSide = false, sure }: { backSide?: boolean; sure?: boolean } = {},
): LabelSearch {
  return {
    queries,
    matches: ranking.matches,
    backSide,
    sure: sure ?? ranking.sure,
    tied: sure === undefined && ranking.tied,
    share: ranking.scores[0]?.share ?? 0,
    score: ranking.scores[0]?.total ?? 0,
    explained: [
      ...ranking.scores.slice(0, 8).map((score) => score.explain()),
      ...ranking.passedOver.slice(0, 5).map((drink) => `passed over: ${drink}`),
    ],
  };
}

/** A catalog answers at most this many lines a call. */
export const LINES_PER_CALL = 8;
const MAX_QUERIES = 2 * LINES_PER_CALL;

type LabelOptions = {
  limit?: number;
  /** The same lines in the order to pick the searches from (a label's largest letters first). */
  searchFirst?: readonly string[] | null;
  nameTiers?: readonly (readonly string[])[] | null;
  tagLines?: readonly string[];
  surelyRead?: readonly string[] | null;
  weights?: Readonly<LabelWeights>;
};

/**
 * Finds the drink a label's [lines] name. A back label's product name is
 * searched alone; otherwise every naming line and pair of lines is, and the
 * drinks found are weighed by what the label says of each, so a line read
 * wrong cannot outvote the name.
 */
export async function searchCatalogByLabel(
  catalog: LabelCatalog,
  lines: readonly string[],
  {
    limit = LINE_ANSWERS,
    searchFirst = null,
    nameTiers = null,
    tagLines = [],
    surelyRead = null,
    weights = LABEL_WEIGHTS,
  }: LabelOptions = {},
): Promise<LabelSearch> {
  const productName = labelProductName(lines);
  if (productName !== null) {
    const found = rankLabelCandidates(
      await searchAll(catalog, productNameQueries(productName)),
      { labelLines: [productName], trustSearch: true, limit, weights },
    );
    if (found.matches.length > 0) {
      return ranked([productName], found, { sure: true });
    }
  }
  const backSide = isBackLabel(lines);
  const singles = searchFirst === null
    ? labelSearchQueries(lines)
    : labelSearchQueries(searchFirst, { limit: LINES_PER_CALL });
  if (singles.length === 0) {
    return labelSearch(productName === null ? [] : [productName], [], {
      backSide,
    });
  }
  const queries = [
    ...singles,
    // Largest first, the first line is the name: each other line is tried
    // with it ("VIU MANENT" with "CABERNET SAUVIGNON").
    ...(searchFirst === null
      ? labelPairQueries(singles)
      : singles.slice(1).map((other) => `${singles[0]} ${other}`)),
  ].slice(0, MAX_QUERIES);
  const names = (line: string) => !isCompanyLine(line);
  const found = rankLabelCandidates(await searchAll(catalog, queries), {
    labelLines: lines.filter(names),
    nameTiers,
    tagLines,
    surelyRead: surelyRead?.filter(names) ?? null,
    limit,
    weights,
  });
  return ranked(singles, found, { backSide });
}

/** One drink a photo shows: the lines that name it and what the catalog has for them, likeliest first. */
export type LabelFind = { group: LabelGroup; search: LabelSearch };

/** What a photo read found: every drink it shows, in reading order. */
export class PhotoSearch {
  constructor(
    readonly finds: LabelFind[],
    /** Every line searched, in the order searched. */
    readonly queries: string[],
    /** A back label that names no drink the catalog knows. */
    readonly backSide = false,
    /** The labels and list entries that were searched and name no drink. */
    readonly unnamed: LabelFind[] = [],
  ) {}

  /** The drink nearest the middle of the photo, which is the bottle the photo was taken of. */
  get main(): LabelFind | null {
    return this.finds.length === 0
      ? null
      : this.finds.reduce((a, b) =>
        b.group.offCentre < a.group.offCentre ? b : a
      );
  }

  /** [main] and every other drink the photo surely shows, in reading order. */
  get listed(): LabelFind[] {
    const main = this.main;
    return this.finds.filter((find) => find === main || find.search.sure);
  }
}

/** A price as a shelf tag prints it ("39,000", "13, 900"). */
const TAG_PRICE = /\d{1,3}(?:,\s?\d{3})+/;

/**
 * The price tag a shelf puts under a bottle: the nearest block below
 * [label] that states a price and shares at least half its width, or the
 * tag's, with it.
 */
function tagUnder(label: LabelGroup, labels: LabelGroup[]): LabelGroup | null {
  let nearest: LabelGroup | null = null;
  for (const other of labels) {
    if (other.top < label.bottom) continue;
    if (!other.lines.some((line) => TAG_PRICE.test(line.text))) continue;
    const shared = Math.min(label.right, other.right) -
      Math.max(label.left, other.left);
    const narrower = Math.min(
      label.right - label.left,
      other.right - other.left,
    );
    if (shared < 0.5 * narrower) continue;
    if (nearest === null || other.top < nearest.top) nearest = other;
  }
  return nearest;
}

/** A line the reader was at least this sure of states the strength it seems to. */
const SURE_READ = 0.5;

/** List lines are searched this many a call: a line is a whole name, and a call of long names is slow. */
const LIST_LINES_PER_CALL = 4;

const texts = (lines: readonly ReadLine[]) => lines.map((line) => line.text);

/**
 * Finds every drink the photo shows. The lines are split into the labels and
 * list entries they belong to ([groupLines]); each label is searched by its
 * largest lines and each list entry by itself, and a drink found twice (a
 * label and its price tag, a menu's Korean and English line) is kept once.
 */
export async function searchCatalogByPhoto(
  catalog: LabelCatalog,
  read: readonly ReadLine[],
  { limit = LINE_ANSWERS, weights = LABEL_WEIGHTS }: {
    limit?: number;
    weights?: Readonly<LabelWeights>;
  } = {},
): Promise<PhotoSearch> {
  const groups = groupLines(read);
  const labels = groups.filter((group) => !group.listEntry);
  const entries = groups.filter((group) => group.listEntry);

  // What a search that failed was told, for the photo's own failure.
  let failure: LabelSearchFailed | null = null;
  const orNull = async <T>(search: () => Promise<T>): Promise<T | null> => {
    try {
      return await search();
    } catch (error) {
      if (!(error instanceof LabelSearchFailed)) throw error;
      failure = error;
      return null;
    }
  };

  const labelSearches = Promise.all(
    labels.map((label) =>
      orNull(() =>
        searchCatalogByLabel(catalog, texts(label.lines), {
          searchFirst: texts(label.largestFirst),
          nameTiers: label.nameTiers.map(texts),
          tagLines: texts(tagUnder(label, labels)?.lines ?? []),
          surelyRead: label.lines.filter((line) => line.confidence >= SURE_READ)
            .map((line) => line.text),
          limit,
          weights,
        })
      )
    ),
  );
  const entrySearches = orNull(() =>
    searchListEntries(catalog, entries, limit, weights)
  );

  const answered = await labelSearches;
  const listed = await entrySearches;
  // One block's search failing leaves the others' drinks to show; the
  // photo's search fails only when every search it ran did.
  const ran = labels.length + (entries.length === 0 ? 0 : 1);
  const failed = answered.filter((search) => search === null).length +
    (listed === null ? 1 : 0);
  if (ran > 0 && failed === ran) throw failure ?? new LabelSearchFailed();
  const searched: [LabelGroup, LabelSearch][] = dartSort(
    [
      ...answered.flatMap((search, index): [LabelGroup, LabelSearch][] =>
        search === null ? [] : [[labels[index], search]]
      ),
      ...(listed ?? []),
    ],
    (a, b) => {
      const down = compareNum(a[0].top, b[0].top);
      return down !== 0 ? down : compareNum(a[0].left, b[0].left);
    },
  );

  const found = new Set<string>();
  const finds: LabelFind[] = [];
  for (const [group, search] of searched) {
    if (search.matches.length === 0) continue;
    const id = search.matches[0].drink.id;
    if (found.has(id)) continue;
    found.add(id);
    finds.push({ group, search });
  }
  return new PhotoSearch(
    finds,
    searched.flatMap(([, search]) => search.queries),
    finds.length === 0 && searched.some(([, search]) => search.backSide),
    searched.filter(([, search]) => search.matches.length === 0)
      .map(([group, search]) => ({ group, search })),
  );
}

/**
 * Searches each list line by itself. A line right under another that finds
 * the same drinks is the same entry again (the name in a second language),
 * so the two are one entry, ranked by both lines.
 */
async function searchListEntries(
  catalog: LabelCatalog,
  entries: LabelGroup[],
  limit: number,
  weights: Readonly<LabelWeights>,
): Promise<[LabelGroup, LabelSearch][]> {
  const names = entries.map((entry) => listEntryName(entry.lines[0].text));
  const queries = names.map((name) =>
    labelSearchQueries([name], { limit: 2, maxLength: 80 })
  );
  const flat = queries.flat();
  const calls: Promise<LabelDrink[][]>[] = [];
  for (let i = 0; i < flat.length; i += LIST_LINES_PER_CALL) {
    calls.push(catalog.byLines(flat.slice(i, i + LIST_LINES_PER_CALL)));
  }
  const hits = (await Promise.all(calls)).flat();
  const found: ListEntry[] = [];
  let at = 0;
  entries.forEach((group, index) => {
    const own = hits.slice(at, at + queries[index].length);
    at += queries[index].length;
    const entry = new ListEntry(
      [...group.lines],
      [names[index]],
      [...queries[index]],
      own,
    );
    entry.rank(limit, weights);
    // A price or a heading between the two lines found nothing and is no
    // entry to compare with.
    const before = found.filter((earlier) => earlier.matches.length > 0).at(
      -1,
    );
    if (before !== undefined && before.repeatedBy(entry)) {
      before.lines.push(...entry.lines);
      before.names.push(...entry.names);
      before.queries.push(...entry.queries);
      before.hits.push(...entry.hits);
      before.rank(limit, weights);
    } else {
      found.push(entry);
    }
  });
  return found.map((entry) => [
    new LabelGroup(entry.lines, true),
    ranked(entry.queries, entry.ranking),
  ]);
}

class ListEntry {
  ranking: LabelRanking = NO_RANKING;

  constructor(
    readonly lines: ReadLine[],
    readonly names: string[],
    readonly queries: string[],
    readonly hits: LabelDrink[][],
  ) {}

  get matches(): LabelDrink[] {
    return this.ranking.matches;
  }

  rank(limit: number, weights: Readonly<LabelWeights>): void {
    this.ranking = rankLabelCandidates(this.hits, {
      labelLines: this.names,
      limit,
      weights,
    });
  }

  /** Whether [next] sits right under this entry and found one of the drinks this entry found first. */
  repeatedBy(next: ListEntry): boolean {
    const above = this.lines[this.lines.length - 1];
    const below = next.lines[0];
    if (
      below.top - (above.top + above.height) >
        Math.max(above.height, below.height)
    ) {
      return false;
    }
    const mine = new Set(
      this.matches.slice(0, 3).map((drink) => drink.drink.id),
    );
    return next.matches.slice(0, 3).some((drink) => mine.has(drink.drink.id));
  }
}

/** Every one of [queries] searched, [LINES_PER_CALL] a call, the calls side by side. */
async function searchAll(
  catalog: LabelCatalog,
  queries: readonly string[],
): Promise<LabelDrink[][]> {
  const calls: Promise<LabelDrink[][]>[] = [];
  for (let i = 0; i < queries.length; i += LINES_PER_CALL) {
    calls.push(catalog.byLines(queries.slice(i, i + LINES_PER_CALL)));
  }
  return (await Promise.all(calls)).flat();
}
