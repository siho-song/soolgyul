/**
 * The numbers of the likeness verdict, one table for each group of kinds.
 *
 * The frame is fixed and lives in the other files of this folder: which
 * items a bottle is written by (its sheet), how two sheets are held against
 * each other, what is kept of a member's records, and the order the verdict
 * asks its questions in. Tuning the verdict means changing a number here and
 * nothing else.
 *
 * Every number is provisional. A weight has only three steps (큼 3, 보통 2,
 * 작음 1): with the right items chosen, coarse weights give nearly the same
 * order as fitted ones, and there is no answer key yet to fit finer ones to.
 * The lines are drawn on the likeness ladders (a well-known bottle with the
 * catalog ranked by likeness to it) and checked against what experts pair
 * and what real reviewers went on to like; a change is kept only when the
 * behaviour tests still pass.
 */
import type { Revisit } from "../../record_reading/answers.ts";

export type Weight = 1 | 2 | 3;

export type ItemNumbers = {
  weight: Weight;
  /** A scale: the gap at which two bottles are 1/e as close as at no gap. */
  fade?: number;
  /** A set or a name: how close two different values are; 0 where not listed. */
  near?: Readonly<Record<string, Readonly<Record<string, number>>>>;
};

export type GroupNumbers = {
  items: Readonly<Record<string, ItemNumbers>>;
  /**
   * A dividing item this far apart caps the score, whatever else matches:
   * the same casks do not make a peated malt like an unpeated one.
   */
  caps: readonly { item: string; apart: number; cap: number }[];
  /** Bottles of two frames (스카치식, 미국식) are never closer than this. */
  frameCap: number;
  /** The part of the items' weight that must be known of both bottles before a verdict speaks strongly. */
  minKnown: number;
  lines: {
    /**
     * 딱 맞음 (line.ts): always from the `sure` score; from the `from` score
     * where the bottle is also among the liked bottle's nearest, a `room`
     * share of the group's bottles.
     */
    star: { from: number; sure: number; room: number };
    /**
     * 낯선 for being far from every recorded bottle: below this likeness of
     * kind (the dividing items and the makers left out) to each of them.
     * Low on purpose: with one or two records an ordinary bottle differs
     * from them in cask and strength, and that is 무난, not unmet.
     */
    far: number;
    /** A bottle this like one the member would not have again: 아쉬운. */
    minded: number;
    /** Liked bottles this like each other are one strand. */
    strand: number;
  };
  /**
   * A dividing scale: how far outside the range the member has tried counts
   * as never met, above it and below it. The two differ where the low end
   * is the plain state: a whisky without smoke is no surprise to someone
   * whose bottles had a touch of it, while one with clearly more is.
   */
  beyond: Readonly<Record<string, { above: number; below: number }>>;
  /** How much a recorded bottle speaks as liked, by the record's 다시 마시고 싶은지. */
  wanted: Readonly<Record<Revisit, number>>;
  /** What each 아쉬웠어요 that no item of the sheet answers takes off that, and the least left. */
  mindedMark: { off: number; least: number };
  /** How many times a marked burden counts against the liked bottles on its side. */
  mindedCounts: number;
  /**
   * The member's own weights: in a strand of at least `from` liked bottles,
   * an item on which those bottles differed loses up to `strength` of its
   * weight (they liked them all the same). 0 keeps the shared weights; it
   * stays off until it has been tried on made-up members.
   */
  own: { from: number; strength: number };
  /** An item counts as alike from this closeness, and as different up to that one, in what a verdict keeps of a comparison. */
  said: { alike: number; unlike: number };
};

/**
 * How sure an item's value is: read for the bottle, set by a rule of its
 * kind, taken from its maker's house style, or lent by the bottles most
 * like it where nothing says it (whisky_sheet.ts, the cask).
 *
 * `lent` was set on bottles that state their cask (2026-12-18): with the
 * cask hidden and lent back, their verdicts came nearer to the ones their
 * real cask gives than with the cask left blank, at any value from 0.3 to
 * 0.6; 0.4 gave the fewest wrong 딱 맞음.
 */
export const SURE = { bottle: 1, rule: 0.8, maker: 0.6, lent: 0.4 } as const;

export const WHISKY: GroupNumbers = {
  items: {
    smoke: { weight: 3, fade: 1.2 },
    cask: {
      weight: 3,
      near: { sherry: { wine: 0.5 }, wine: { sherry: 0.5 } },
    },
    abv: { weight: 2, fade: 8 },
    age: { weight: 1, fade: 8 },
    // 스카치식: the distillery beside its smoke and casks adds little.
    producer: { weight: 1 },
    // 미국식: the distillery sets the yeast and the house character, and
    // stands in for the grain recipe of a bottle whose recipe nobody wrote.
    // Without this every such bourbon of one strength is alike.
    distillery: { weight: 3 },
    // 스카치식: single malt or blended tells little of the taste.
    kind: {
      weight: 1,
      near: {
        single_malt_whisky: {
          blended_malt_whisky: 0.8,
          single_pot_still_whisky: 0.7,
          blended_whisky: 0.6,
          grain_whisky: 0.4,
        },
        blended_malt_whisky: {
          single_malt_whisky: 0.8,
          blended_whisky: 0.7,
          single_pot_still_whisky: 0.6,
          grain_whisky: 0.4,
        },
        blended_whisky: {
          blended_malt_whisky: 0.7,
          single_malt_whisky: 0.6,
          grain_whisky: 0.6,
          single_pot_still_whisky: 0.6,
        },
        grain_whisky: {
          blended_whisky: 0.6,
          single_malt_whisky: 0.4,
          blended_malt_whisky: 0.4,
          single_pot_still_whisky: 0.4,
        },
        single_pot_still_whisky: {
          single_malt_whisky: 0.7,
          blended_malt_whisky: 0.6,
          blended_whisky: 0.6,
          grain_whisky: 0.4,
        },
      },
    },
    // 미국식: the kind is the grain recipe by law, so it tells much.
    grain: {
      weight: 3,
      near: {
        bourbon: {
          tennessee_whisky: 0.85,
          corn_whisky: 0.6,
          american_whisky: 0.5,
          rye_whisky: 0.35,
          wheat_whisky: 0.35,
        },
        tennessee_whisky: {
          bourbon: 0.85,
          corn_whisky: 0.6,
          american_whisky: 0.5,
          rye_whisky: 0.35,
          wheat_whisky: 0.35,
        },
        rye_whisky: {
          bourbon: 0.35,
          tennessee_whisky: 0.35,
          american_whisky: 0.5,
          wheat_whisky: 0.15,
          corn_whisky: 0.2,
        },
        wheat_whisky: {
          bourbon: 0.35,
          tennessee_whisky: 0.35,
          american_whisky: 0.5,
          corn_whisky: 0.4,
          rye_whisky: 0.15,
        },
        corn_whisky: {
          bourbon: 0.6,
          tennessee_whisky: 0.6,
          american_whisky: 0.5,
          wheat_whisky: 0.4,
          rye_whisky: 0.2,
        },
        american_whisky: {
          bourbon: 0.5,
          tennessee_whisky: 0.5,
          rye_whisky: 0.5,
          wheat_whisky: 0.5,
          corn_whisky: 0.5,
        },
      },
    },
    // 미국식, the kinds made mostly of corn: what stands beside the corn.
    // 밀 버번 and 호밀이 많은 버번 are the two a drinker tells apart, and
    // the rest lies between them. Real reviewers' records (2026-12-13): a
    // bottle of a recipe they had liked was liked more than others liked
    // it, one of a recipe far from theirs was not.
    recipe: {
      weight: 3,
      near: {
        wheated: { traditional: 0.5, high_rye: 0.2 },
        traditional: { wheated: 0.5, high_rye: 0.5 },
        high_rye: { wheated: 0.2, traditional: 0.5 },
      },
    },
    families: { weight: 1 },
  },
  caps: [{ item: "smoke", apart: 2, cap: 0.45 }],
  frameCap: 0.4,
  minKnown: 0.5,
  lines: {
    // 74 and 80 are where liking shows in two answer keys (2026-12-13): 91
    // pairs experts name, and 474 reviewers' records replayed. From 74 a
    // bottle is liked more than others like it, from 80 more so, and the
    // same with one bottle recorded as with ten. Between the two, a liked
    // bottle keeps its nearest 6% of the whiskies (about 300): beyond that,
    // where hundreds of bottles are as near, the reviewers liked them no
    // more than any bottle.
    star: { from: 0.74, sure: 0.8, room: 0.06 },
    far: 0.2,
    // As like as a bottle that is always 딱 맞음.
    minded: 0.8,
    strand: 0.7,
  },
  beyond: { smoke: { above: 1.5, below: 2 } },
  wanted: {
    want_again: 1,
    // Below the line of 딱 맞음 (lines.star.from): a bottle the member would
    // only accept again makes neither itself nor its sisters a match.
    would_accept_again: 0.7,
    unknown: 0.7,
    do_not_want_again: 0,
  },
  mindedMark: { off: 0.05, least: 0.7 },
  mindedCounts: 2,
  own: { from: 3, strength: 0 },
  said: { alike: 0.8, unlike: 0.5 },
};
