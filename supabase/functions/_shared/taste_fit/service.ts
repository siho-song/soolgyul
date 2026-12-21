/**
 * The fit check as the contract's TasteFitAnswer: for each requested drink, a
 * badge, what it says, the levels the detail screen draws, and where a list
 * puts it and whether it shows it.
 */
import { composeCopy } from "./copy.ts";
import { memberTastes } from "./likeness/member_taste.ts";
import { likenessVerdict } from "./likeness/verdict.ts";
import { kindGroup } from "../record_reading/facts/kind_place.ts";
import { productFacts } from "./facts.ts";
import { badgeForBottle, type Verdict } from "./badge_for_bottle.ts";
import { preferencesFromRecords } from "./preferences_from_records.ts";
import { SoolgyulHttpError } from "../http.ts";
import {
  catalogLevelOf,
  GAUGE_LEVEL_DIMENSION,
  type GaugeAxis,
} from "../record_reading/facts/facts.ts";
import { gaugeSheet } from "../record_reading/record/questionnaire.ts";
import { GROUP_READERS } from "./likeness/groups.ts";
import type { Sheet } from "./likeness/sheet.ts";
import type { RecordForFit } from "./preferences_from_records.ts";
import type {
  TasteFitProductRow,
  TasteFitReader,
  TasteFitRepository,
} from "./repository.ts";
import type {
  TasteFitAnswer,
  TasteFitBadge,
  TasteFitGauge,
  TasteFitVerdict,
} from "../contract/api.g.ts";

/** The most drinks one call judges: the contract's maxItems of drink_ids. */
export const TASTE_FIT_MAX_PRODUCTS = 400;

/** What a page says in place of a verdict when the member has no card yet. */
export const TASTE_FIT_NO_CARDS_NOTE =
  "첫 기록을 남기시면 나와 잘 맞는 술인지 바로 알려드릴게요.";

/** Where a list puts a drink of each badge: the best fit first. */
const RANK: Record<TasteFitBadge, number> = {
  star: 0,
  neutral: 1,
  unfamiliar: 2,
  caution: 3,
  no_info: 4,
};
/** Places within one badge: a badge's ranks run from RANK × this, the closest fit lowest. */
const RANK_PLACES = 1000;
/** Closeness counted in hundredths, so 0.01 apart is one place. */
const CLOSENESS_STEPS = 100;

/** Where a list puts the drink: by its badge, then by how close it comes among that badge. */
export function rankOf(verdict: Verdict): number {
  const middle = RANK_PLACES / 2;
  const place = Math.round(middle - verdict.closeness * CLOSENESS_STEPS);
  return RANK[verdict.badge] * RANK_PLACES +
    Math.min(RANK_PLACES - 1, Math.max(0, place));
}

/** The levels the detail screen shows: those a gauge is compared with. */
const SHOWN_LEVELS: readonly string[] = Object.values(GAUGE_LEVEL_DIMENSION)
  .filter((dimension) => dimension !== null);

/**
 * The gauges the detail screen draws: the bottle's stored levels, the same
 * numbers a shop's shelf tag or a back label gives, so a reader can hold the
 * screen against the bottle in front of them. How sweet a wine feels among
 * its own kind is said by the verdict's hashtags and sentence, not here.
 *
 * A whisky shows no sweetness gauge. No sugar is left after distilling, and
 * what tastes sweet is the cask's vanilla and dried fruit; the stored
 * numbers come from sources that disagree on which of the two they mean, so
 * a gauge would state more than is known.
 */
export function shownLevels(
  product: TasteFitProductRow,
): Record<string, number> {
  const levels: Record<string, number> = {};
  for (const dim of SHOWN_LEVELS) {
    if (typeof product.levels[dim] === "number") {
      levels[dim] = product.levels[dim];
    }
  }
  if (product.category_key === "whisky") delete levels.sweetness;
  return levels;
}

/** The step (1 to 5) whose place on a sheet scale is nearest; of two as near, the lower. */
function nearestStep(atStep: readonly number[], scale: number): number {
  let best = 0;
  atStep.forEach((place, index) => {
    if (Math.abs(place - scale) < Math.abs(atStep[best] - scale)) best = index;
  });
  return best + 1;
}

/**
 * The steps of the gauges the catalog keeps no level of, read off the
 * bottle's sheet where its group answers the gauge with a scale: a whisky's
 * 피트 is the smoke its verdict reads (its maker's peat, with the bottle's
 * own marks), on the steps a record's 피트 answer stands for.
 */
function sheetSteps(
  row: TasteFitProductRow,
): (axis: GaugeAxis) => number | undefined {
  const group = kindGroup(
    row.bottle.style_key ?? row.bottle.region_entry,
    row.bottle.category,
  );
  const reader = group ? GROUP_READERS[group.key] : undefined;
  let sheet: Sheet | undefined;
  return (axis) => {
    const gauge = reader?.gauges[axis];
    if (!reader || !gauge) return undefined;
    sheet ??= reader.sheet(row.bottle);
    const item = sheet.items[gauge.item];
    return item && "scale" in item
      ? nearestStep(gauge.atStep, item.scale)
      : undefined;
  };
}

/**
 * The gauges a drink's page draws: the bottle's levels ([shownLevels]) on
 * the gauges a record of its kind is asked, in the questionnaire's order and
 * words, and a gauge the catalog keeps no level of where the bottle's sheet
 * places it ([sheetSteps]). A gauge the bottle has no level of is left out,
 * as the note lists no gauge left unanswered; a level on an axis its kind is
 * not asked (a white wine's 탄닌) is not drawn.
 */
export function shownGauges(product: TasteFitProductRow): TasteFitGauge[] {
  const levels = shownLevels(product);
  const stepOnSheet = sheetSteps(product);
  const sheet = gaugeSheet(
    product.product.category ?? product.category_key,
    product.product.styleKey ?? null,
  );
  return [...sheet.palate, ...sheet.finish].flatMap((gauge) => {
    const dimension = catalogLevelOf(gauge.axis);
    const level = dimension === null
      ? stepOnSheet(gauge.axis)
      : levels[dimension];
    if (typeof level !== "number") return [];
    return [{
      axis: gauge.axis,
      label: gauge.label,
      level: Math.min(5, Math.max(1, Math.round(level))),
      ends: gauge.ends ? [gauge.ends[0], gauge.ends[1]] : null,
    }];
  });
}

/** What a verdict says, as the contract carries it. */
function copyOf(verdict: Verdict, readerName: string | null) {
  const { headline, tags, sentence } = composeCopy(verdict, readerName);
  return { headline, tags: [...tags], sentence };
}

export function fitOfBottlesForUser(
  repository: TasteFitRepository,
  userId: string,
  productIds: readonly string[],
): Promise<TasteFitAnswer> {
  return fitJudgeForUser(repository, userId)(productIds);
}

/**
 * Judges drinks for [userId], one list at a time; the member is read once,
 * on the first.
 */
export type FitJudge = (
  productIds: readonly string[],
) => Promise<TasteFitAnswer>;

export function fitJudgeForUser(
  repository: TasteFitRepository,
  userId: string,
): FitJudge {
  let member: ReturnType<typeof loadMember> | null = null;
  return async (productIds) => {
    member ??= loadMember(repository, userId);
    const [{ reader, records }, rows] = await Promise.all([
      member,
      productIds.length === 0 ? [] : repository.loadProducts(productIds),
    ]);
    return judged(reader, records, rows, productIds);
  };
}

/**
 * Judges drinks for a web visitor by the [records] they just made, the way a
 * member is judged by theirs. A visitor has no account and no name.
 */
export function fitJudgeForVisitor(
  repository: TasteFitRepository,
  records: RecordForFit[],
): FitJudge {
  const visitor: TasteFitReader = { active: true, display_name: null };
  return async (productIds) =>
    judged(
      visitor,
      records,
      productIds.length === 0 ? [] : await repository.loadProducts(productIds),
      productIds,
    );
}

async function loadMember(repository: TasteFitRepository, userId: string) {
  const [reader, records] = await Promise.all([
    repository.loadReader(userId),
    repository.loadRecords(userId),
  ]);
  // Like every signed-in endpoint, only an active account is answered.
  if (!reader.active) {
    throw new SoolgyulHttpError(403, "active_account_required");
  }
  return { reader, records };
}

/**
 * A member's tastes are read once from their records, however many lists a
 * request judges: a liked bottle's 딱 맞음 line is kept with its sheet.
 */
const TASTES = new WeakMap<
  readonly RecordForFit[],
  ReturnType<typeof memberTastes>
>();
function tastesOf(records: readonly RecordForFit[]) {
  let tastes = TASTES.get(records);
  if (!tastes) TASTES.set(records, tastes = memberTastes(records));
  return tastes;
}

/**
 * The verdict of a bottle for the reader of [records]: what every list and
 * page says of it, before it is put into words.
 */
export function verdictReader(
  records: RecordForFit[],
): (row: TasteFitProductRow) => Verdict {
  const preferences = preferencesFromRecords(records);
  // The groups judged by likeness (likeness/groups.ts), where the member has
  // a record of the group; every other bottle is judged the older way.
  const tastes = tastesOf(records);
  return (row) => {
    const group = kindGroup(
      row.bottle.style_key ?? row.bottle.region_entry,
      row.bottle.category,
    );
    const taste = group ? tastes.get(group.key) : undefined;
    return taste
      ? likenessVerdict(row.bottle, taste)
      : badgeForBottle(row.bottle, preferences);
  };
}

function judged(
  reader: TasteFitReader,
  records: RecordForFit[],
  rows: TasteFitProductRow[],
  productIds: readonly string[],
): TasteFitAnswer {
  const readerName = reader.display_name;
  const verdictOf = verdictReader(records);
  const byId = new Map(rows.map((row) => [row.id, row]));
  const hasCards = records.length > 0;
  const verdicts = productIds.map((id): TasteFitVerdict => {
    const row = byId.get(id);
    if (!row) {
      const missing: Verdict = {
        badge: "no_info",
        unjudged: "no_data",
        group: null,
        reasons: [],
        aromas: [],
        closeness: 0,
      };
      return {
        drink_id: id,
        ...copyOf(missing, readerName),
        badge: "no_info",
        shown: false,
        guessed: false,
        rank: rankOf(missing),
        gauges: [],
        facts: [],
      };
    }
    const verdict = verdictOf(row);
    return {
      drink_id: id,
      badge: verdict.badge,
      // A list shows a drink with its face, which a member without a card
      // has none of; a guess is not among the judged, and is kept apart.
      shown: hasCards && verdict.badge !== "no_info" && !verdict.guess,
      guessed: verdict.guess !== undefined,
      rank: rankOf(verdict),
      ...copyOf(verdict, readerName),
      gauges: shownGauges(row),
      facts: productFacts(row.product),
    };
  });
  return {
    has_cards: hasCards,
    no_cards_note: hasCards ? null : TASTE_FIT_NO_CARDS_NOTE,
    verdicts,
  };
}
