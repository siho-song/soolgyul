/**
 * What is kept of a member's records in one group of kinds (성향), for the
 * likeness verdict. Four things, and no average of them:
 *
 *   liked     every bottle the member took well, with its sheet and how
 *             much they wanted it again
 *   strands   the liked bottles that are like each other, kept together. A
 *             member who likes sherried malts and peated malts has two
 *             strands; their average would be a bottle they never drank.
 *   tried     how far the member has been on each dividing item, liked or
 *             not: the frames, and the range of each dividing scale
 *   minded    what the member marked: a bottle they would not have again,
 *             and a 아쉬웠어요 a sheet item can answer (피트 too strong →
 *             smoky bottles)
 *
 * A 아쉬웠어요 no sheet item can answer (a whisky's sweetness has no fact
 * behind it) says nothing checkable of another bottle; it only lowers how
 * much the bottle it was said of speaks as liked.
 */
import {
  familiesOfAroma,
  type KindGroup,
  kindGroup,
} from "../../record_reading/facts/kind_place.ts";
import type { Revisit } from "../../record_reading/answers.ts";
import { type Fact, factsOf } from "../fit_bottle.ts";
import type { RecordForFit } from "../preferences_from_records.ts";
import { GROUP_READERS, type GroupReader } from "./groups.ts";
import { likeness, type Sheet } from "./sheet.ts";

export type LikedBottle = {
  name: string;
  sheet: Sheet;
  /** The facts a drinker recognises it by (its maker, its casks), which a verdict's reasons name. */
  facts: readonly Fact[];
  /** How much the bottle speaks as liked, 0 to 1. */
  wanted: number;
  /** What the member answered when asked whether they would have it again. */
  revisit: Revisit;
};

export type Strand = {
  bottles: readonly LikedBottle[];
  /** The member's own weights of the items in this strand; empty while the shared ones stand. */
  weights: Readonly<Record<string, number>>;
};

/** Which bottles a marked scale speaks of, seen from the place it was said at. */
export type MindedSide = "high" | "low" | "at";

export type Minded =
  | { bottle: string; sheet: Sheet; facts: readonly Fact[] }
  | {
    item: string;
    side: MindedSide;
    /** The place the mark was said at. */
    at: number;
    /** The bottle it was said of. */
    from: string;
    weight: number;
  };

export type Tried = {
  frames: ReadonlySet<string>;
  /** The lowest and highest place the member has drunk on each dividing scale. */
  scales: Readonly<Record<string, { low: number; high: number }>>;
};

export type MemberTaste = {
  group: KindGroup;
  reader: GroupReader;
  liked: readonly LikedBottle[];
  strands: readonly Strand[];
  tried: Tried;
  minded: readonly Minded[];
};

/** How near a place must lie to the one a mark was said at to share it. */
const SAME_PLACE = 0.5;

/** Whether a place on the scale is one the mark speaks of. */
export function mindedCovers(
  minded: Extract<Minded, { item: string }>,
  place: number,
): boolean {
  switch (minded.side) {
    case "high":
      return place >= minded.at - SAME_PLACE;
    case "low":
      return place <= minded.at + SAME_PLACE;
    default:
      return Math.abs(place - minded.at) <= SAME_PLACE;
  }
}

const scaleOf = (sheet: Sheet, item: string): number | null => {
  const value = sheet.items[item];
  return value && "scale" in value ? value.scale : null;
};

/** The liked bottles that are like each other, by a chain of likeness: one strand each. */
function strandsOf(
  liked: readonly LikedBottle[],
  reader: GroupReader,
): Strand[] {
  const { numbers } = reader;
  const strandOf = liked.map((_, index) => index);
  const find = (index: number): number =>
    strandOf[index] === index ? index : find(strandOf[index]);
  for (let i = 0; i < liked.length; i++) {
    for (let j = i + 1; j < liked.length; j++) {
      const { score } = likeness(liked[i].sheet, liked[j].sheet, numbers);
      if (score >= numbers.lines.strand) strandOf[find(j)] = find(i);
    }
  }
  const strands = new Map<number, LikedBottle[]>();
  liked.forEach((bottle, index) => {
    const root = find(index);
    strands.set(root, [...(strands.get(root) ?? []), bottle]);
  });
  return [...strands.values()].map((bottles) => ({
    bottles,
    weights: ownWeights(bottles, reader),
  }));
}

/**
 * The member's own weights in a strand: an item on which the liked bottles
 * differed among themselves, and were liked all the same, weighs less.
 */
function ownWeights(
  bottles: readonly LikedBottle[],
  { numbers }: GroupReader,
): Record<string, number> {
  const { from, strength } = numbers.own;
  if (strength <= 0 || bottles.length < from) return {};
  const sum: Record<string, number> = {};
  const count: Record<string, number> = {};
  for (let i = 0; i < bottles.length; i++) {
    for (let j = i + 1; j < bottles.length; j++) {
      const { parts } = likeness(bottles[i].sheet, bottles[j].sheet, numbers);
      for (const part of parts) {
        sum[part.item] = (sum[part.item] ?? 0) + part.closeness;
        count[part.item] = (count[part.item] ?? 0) + 1;
      }
    }
  }
  const weights: Record<string, number> = {};
  for (const [item, total] of Object.entries(sum)) {
    const same = total / count[item];
    weights[item] = numbers.items[item].weight * (1 - strength * (1 - same));
  }
  return weights;
}

type Collected = {
  group: KindGroup;
  reader: GroupReader;
  liked: LikedBottle[];
  frames: Set<string>;
  scales: Record<string, { low: number; high: number }>;
  minded: Minded[];
};

/** One record read into its group's taste. */
function takeRecord(taste: Collected, { answers, bottle }: RecordForFit) {
  const { reader } = taste;
  const { numbers } = reader;
  const sheet = reader.sheet(bottle);
  taste.frames.add(sheet.frame);
  for (const item of reader.dividing) {
    const place = scaleOf(sheet, item);
    if (place === null) continue;
    const range = taste.scales[item];
    taste.scales[item] = range
      ? { low: Math.min(range.low, place), high: Math.max(range.high, place) }
      : { low: place, high: place };
  }
  // A 아쉬웠어요 a sheet item answers speaks of other bottles; one nothing
  // answers only says the bottle was liked a little less.
  let unanswered = 0;
  for (const line of answers.gauges) {
    if (line.reaction !== "burden") continue;
    const answer = reader.gauges[line.axis];
    if (!answer || line.stepless) {
      unanswered++;
      continue;
    }
    // The mark sits on the bottle's own place where the answer agrees with
    // it. Where the sheet puts the bottle more than a step from what the
    // member felt (a peat of 4칸 on a bottle read as hardly smoky), it sits
    // where they felt it: "too much" there would otherwise be said of
    // every whisky.
    const felt = answer.atStep[line.level - 1];
    const place = scaleOf(sheet, answer.item);
    // On a scale that starts at none (피트), some of it minded says there
    // was too much of it: the mark reaches the stronger bottles too.
    const tooMuch = line.side === "high" ||
      (line.side === "middle" && line.scale === "from_none");
    taste.minded.push({
      item: answer.item,
      side: tooMuch ? "high" : line.side === "middle" ? "at" : "low",
      at: place !== null && Math.abs(place - felt) <= 1 ? place : felt,
      from: bottle.name,
      weight: line.weight,
    });
  }
  for (const line of answers.aromas) {
    if (line.reaction !== "burden") continue;
    const answer = familiesOfAroma(line.aroma).flatMap((family) =>
      reader.families[family] ?? []
    )[0];
    if (!answer) {
      unanswered++;
      continue;
    }
    taste.minded.push({
      item: answer.item,
      side: "high",
      at: Math.max(answer.from, scaleOf(sheet, answer.item) ?? answer.from),
      from: bottle.name,
      weight: line.weight,
    });
  }
  const wanted = numbers.wanted[answers.revisit] ?? numbers.wanted.unknown;
  const facts = factsOf(bottle);
  if (wanted <= 0) {
    taste.minded.push({ bottle: bottle.name, sheet, facts });
    return;
  }
  taste.liked.push({
    name: bottle.name,
    sheet,
    facts,
    revisit: answers.revisit,
    wanted: Math.max(
      numbers.mindedMark.least,
      wanted - numbers.mindedMark.off * unanswered,
    ),
  });
}

/**
 * A marked scale is dropped where the member liked bottles on its side more
 * than it weighs: someone who wants two heavily peated malts again and found
 * the peat of a third too much did not mind peat.
 */
function standing(taste: Collected): Minded[] {
  const { numbers } = taste.reader;
  return taste.minded.filter((minded) => {
    if (!("item" in minded)) return true;
    const likedThere = taste.liked.reduce((sum, bottle) => {
      if (bottle.name === minded.from) return sum;
      const place = scaleOf(bottle.sheet, minded.item);
      return place !== null && mindedCovers(minded, place)
        ? sum + bottle.wanted
        : sum;
    }, 0);
    return likedThere < minded.weight * numbers.mindedCounts;
  });
}

/** The member's taste in each group the likeness verdict judges, by the group's key. */
export function memberTastes(
  records: readonly RecordForFit[],
  readers: Readonly<Record<string, GroupReader>> = GROUP_READERS,
): Map<string, MemberTaste> {
  const collected = new Map<string, Collected>();
  for (const record of records) {
    const group = kindGroup(
      record.bottle.style_key ?? record.bottle.region_entry,
      record.bottle.category,
    );
    const reader = group ? readers[group.key] : undefined;
    if (!group || !reader) continue;
    let taste = collected.get(group.key);
    if (!taste) {
      taste = {
        group,
        reader,
        liked: [],
        frames: new Set(),
        scales: {},
        minded: [],
      };
      collected.set(group.key, taste);
    }
    takeRecord(taste, record);
  }
  return new Map(
    [...collected].map(([key, taste]) => [key, {
      group: taste.group,
      reader: taste.reader,
      liked: taste.liked,
      strands: strandsOf(taste.liked, taste.reader),
      tried: { frames: taste.frames, scales: taste.scales },
      minded: standing(taste),
    }]),
  );
}
