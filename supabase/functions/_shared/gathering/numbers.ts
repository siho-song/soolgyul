/**
 * Every number 같이 마실 술 is tuned by, in one place. They were set from a
 * replay of production members and made-up guests over the home lineups
 * (2026-12): change one here, never in the code that reads it.
 */
import type { TasteFitBadge } from "../contract/api.g.ts";

/** The drinks a gathering can be made for. 전통주 waits for a longer list of its own kinds. */
export const GATHERING_KINDS = ["whisky", "wine", "sake"] as const;
export type GatheringKind = typeof GATHERING_KINDS[number];

/** The home lineup a kind's people pick from, and its 지뢰 and 모험 are drawn from. */
export const LINEUP_OF: Readonly<Record<GatheringKind, string>> = {
  whisky: "mart_whisky",
  wine: "cvs_wine",
  sake: "izakaya_sake",
};

/** How many people one gathering holds. */
export const MAX_PEOPLE = 6;

/** How many bottles a person without a record may pick: two liked tell bottles apart far better than one. */
export const MAX_LIKED = 3;
export const MAX_MINDED = 2;

/** What one person's face of a bottle adds to its sum. */
export const POINTS: Readonly<Record<TasteFitBadge, number>> = {
  star: 3,
  neutral: 2,
  unfamiliar: 1,
  caution: 0,
  no_info: 0,
};

/** How many times the crowned person counts: the first place changes in about a third of the crownings. */
export const CROWN_WEIGHT = 3;

/** How many bottles alike (a wine's grapes, a whisky's distillery, a sake's brewery) the ranks hold. */
export const ALIKE_IN_RANKS = 2;
export const RANKS = 5;
/** How many of the ranks a web guest sees; the rest are the app's to show. */
export const RANKS_FOR_GUESTS = 2;

/** How many candidates one answer judges: what the lists judge at once today. */
export const CANDIDATES_JUDGED = 400;

/** What a bottle unfamiliar to one of two people counts between them, where one fine for both counts 1. */
export const UNFAMILIAR_BETWEEN_TWO = 0.5;
/** From which percent a gathering's 술궁합 is said to be close, and from which middling. */
export const CHEMISTRY_CLOSE = 80;
export const CHEMISTRY_MIDDLING = 50;

/** A price band's chip: its key and the won it runs from (inclusive) and to (exclusive). */
export type BudgetBand = { key: string; from: number; to: number | null };
const band = (key: string, from: number, to: number | null): BudgetBand => ({
  key,
  from,
  to,
});
/** The chips of each kind; no chip chosen is every price. */
export const BUDGET_BANDS: Readonly<Record<GatheringKind, BudgetBand[]>> = {
  whisky: [
    band("under_50k", 0, 50_000),
    band("50k_100k", 50_000, 100_000),
    band("100k_200k", 100_000, 200_000),
    band("over_200k", 200_000, null),
  ],
  wine: [
    band("under_30k", 0, 30_000),
    band("30k_50k", 30_000, 50_000),
    band("50k_100k", 50_000, 100_000),
    band("over_100k", 100_000, null),
  ],
  sake: [
    band("under_30k", 0, 30_000),
    band("30k_50k", 30_000, 50_000),
    band("over_50k", 50_000, null),
  ],
};

/** The kinds within a drink a gathering can be kept to; a drink without any has no such chip. */
export const STYLE_CHIPS: Readonly<Record<GatheringKind, string[]>> = {
  whisky: [],
  wine: ["red_wine", "white_wine", "sparkling_wine"],
  sake: [],
};

/** How long an invitation is open: to the end of the day after the date, or this many days from its making when no date is set. */
export const OPEN_DAYS_WITHOUT_DATE = 30;
/** How many wrong codes one member may enter in the window before the next is refused. */
export const WRONG_CODES_ALLOWED = 5;
export const WRONG_CODE_WINDOW_MINUTES = 10;
