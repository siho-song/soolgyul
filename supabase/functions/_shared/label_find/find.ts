// Finds the drink a photo of a bottle shows, from the lines the phone read
// off it, and puts the bottle's photo, when the phone sent it, to the
// model's check: the server's whole answer to the label camera.
import type {
  Drink,
  LabelFindAnswer,
  LabelFindState,
} from "../contract/api.g.ts";
import type { LabelDrink } from "./drink.ts";
import { groupLines, LabelGroup, type ReadLine } from "./layout.ts";
import {
  type LabelCatalog,
  type LabelFind,
  labelSearch,
  LabelSearchFailed,
  type PhotoSearch,
  searchCatalogByPhoto,
} from "./line_search.ts";
import { type LabelMatch, labelWordsAhead, matchLabelPhoto } from "./match.ts";
import { oneOrder } from "./photo_alike.ts";
import { isBackLabel, labelSearchQueries } from "./queries.ts";

/** The drink a label photo shows (at most one find), the lines searched for it, and whether it was a back label. */
export type LabelFound = {
  finds: LabelFind[];
  queries: string[];
  backSide: boolean;
};

/** The most drinks an answer lists for one bottle. */
const MOST_SHOWN = 20;

/**
 * Finds the drink of a label read as [lines]. A bottle cut out of a photo of
 * several ([cut]) is matched by its words alone; a whole photo is also
 * line-searched, and the bottle the photo was taken of ranked by the label
 * match, or by the line search when the word search fails or finds nothing.
 * Throws [LabelSearchFailed] when the catalog could not be searched.
 */
export async function findLabelDrink(
  catalog: LabelCatalog,
  lines: readonly ReadLine[],
  cut: boolean,
): Promise<LabelFound> {
  if (cut) return await findCutBottle(catalog, lines);
  // The words are asked while the line search is out.
  const ahead = labelWordsAhead(catalog, lines);
  // A fast failure here is handled below even if the line search is still out.
  ahead?.catch(() => {});
  let photo: PhotoSearch;
  try {
    photo = await searchCatalogByPhoto(catalog, lines);
  } catch (error) {
    if (
      !(error instanceof LabelSearchFailed) || error.code !== "57014" ||
      ahead === null
    ) throw error;
    const groups = groupLines(lines);
    const front = groups[0];
    if (
      groups.length !== 1 || front.listEntry ||
      isBackLabel(front.lines.map((line) => line.text))
    ) throw error;

    // The line batch timed out. Reuse the concurrent word search for this
    // one front label, and let the photo check or member confirm a candidate.
    const match = await matchLabelPhoto(catalog, lines, {
      cut: true,
      wordsAhead: ahead,
    }).catch((failure: unknown) => {
      throw failure instanceof LabelSearchFailed ? error : failure;
    });
    if (match.drinks.length === 0) throw error;
    const queries = labelSearchQueries(
      front.largestFirst.map((line) => line.text),
    );
    console.log(JSON.stringify({ event: "label_find_line_timeout_recovered" }));
    return {
      finds: [{
        group: front,
        search: labelSearch(queries, match.drinks.slice(0, MOST_SHOWN)),
      }],
      queries,
      backSide: false,
    };
  }
  const main = photo.main;
  let found: LabelFind | null = main;
  try {
    const match = await matchLabelPhoto(catalog, lines, {
      lineSearch: photo,
      wordsAhead: ahead,
    });
    if (match.drinks.length > 0) {
      found = matched(
        match,
        main?.group ?? new LabelGroup([...lines]),
        main?.search.queries ?? photo.queries,
      );
    }
  } catch (error) {
    if (!(error instanceof LabelSearchFailed)) throw error;
  }
  return {
    finds: found === null ? [] : [found],
    queries: photo.queries,
    backSide: photo.backSide,
  };
}

/** A cut-out's drinks, ranked by the label match from its words alone. */
async function findCutBottle(
  catalog: LabelCatalog,
  lines: readonly ReadLine[],
): Promise<LabelFound> {
  const match = await matchLabelPhoto(catalog, lines, { cut: true });
  const group = new LabelGroup([...lines]);
  const queries = labelSearchQueries(
    group.largestFirst.map((line) => line.text),
  );
  return {
    finds: match.drinks.length > 0 ? [matched(match, group, queries)] : [],
    queries,
    backSide: false,
  };
}

/** What the label match made of the label in [group]: its likeliest drinks, and whether it is sure of the first or only of their brand. */
function matched(
  match: LabelMatch,
  group: LabelGroup,
  queries: string[],
): LabelFind {
  return {
    group,
    search: labelSearch(queries, match.drinks.slice(0, MOST_SHOWN), {
      sure: match.state === "sure",
      tied: match.state === "brand",
    }),
  };
}

/** The most candidates the bottle's photo is checked against. */
export const PHOTO_CHECK_CANDIDATES = 10;

/**
 * Which of [candidateIds], likeliest first, the bottle in [photo] (a base64
 * JPEG) is: an id, or `null` when nothing is sure. [labelSure] says the
 * label match is sure of the first. Throws when the check gave no answer.
 */
export type PhotoCheck = (
  photo: string,
  candidateIds: string[],
  labelSure: boolean,
) => Promise<string | null>;

/**
 * [found] as the photo check leaves it: the one drink it names, sure, or no
 * drink at all. The check is put the label match's drinks and [alike], the
 * drinks whose catalog photo looks like the bottle, in one order; a bottle
 * the label match found nothing for is checked against [alike] alone. A
 * check that gives no answer leaves [found] as it is.
 */
export async function checkedByPhoto(
  found: LabelFound,
  photo: string,
  check: PhotoCheck,
  alike: readonly Drink[] = [],
): Promise<LabelFound> {
  if (found.finds.length > 1) return found;
  const find = found.finds[0] ?? null;
  const byLabel = find?.search.matches ?? [];
  if (byLabel.length === 0 && alike.length === 0) return found;
  const drinks = new Map<string, LabelDrink>();
  for (const drink of alike) drinks.set(drink.id, { drink, facts: null });
  for (const drink of byLabel) drinks.set(drink.drink.id, drink);
  const labelIds = byLabel.map((drink) => drink.drink.id);
  const candidateIds = oneOrder(labelIds, alike.map((drink) => drink.id))
    .slice(0, PHOTO_CHECK_CANDIDATES);
  let drinkId: string | null;
  try {
    drinkId = await check(
      photo,
      candidateIds,
      // The label match's word for its first drink holds while that drink
      // still stands first.
      (find?.search.sure ?? false) && candidateIds[0] === labelIds[0],
    );
  } catch (error) {
    console.error(JSON.stringify({
      event: "label_find_check_failed",
      reason: error instanceof Error ? error.message : String(error),
    }));
    return found;
  }
  const drink = drinkId !== null && candidateIds.includes(drinkId)
    ? drinks.get(drinkId)
    : undefined;
  if (alike.length > 0) {
    console.log(JSON.stringify({
      event: "label_find_by_photo",
      alike: alike.length,
      checked: candidateIds.filter((id) => !labelIds.includes(id)).length,
      shown: drink !== undefined && !labelIds.includes(drink.drink.id),
    }));
  }
  return {
    finds: drink === undefined ? [] : [{
      group: find?.group ?? new LabelGroup([]),
      search: labelSearch(find?.search.queries ?? found.queries, [drink], {
        sure: true,
      }),
    }],
    queries: found.queries,
    backSide: found.backSide,
  };
}

/** [found] as the contract answers it. */
export function labelFindAnswer(found: LabelFound): LabelFindAnswer {
  const find = found.finds[0];
  if (find === undefined) {
    return {
      state: "none",
      drinks: [],
      queries: found.queries,
      back_side: found.backSide,
    };
  }
  const state: LabelFindState = find.search.sure
    ? "sure"
    : find.search.tied
    ? "brand"
    : "unsure";
  return {
    state,
    drinks: find.search.matches.map((drink) => drink.drink),
    queries: find.search.queries,
    back_side: found.backSide,
  };
}
