/**
 * A bottle of a side the reader has no record of, held against the bottles
 * they recorded on the other sides.
 *
 * A side is what a record speaks for directly (kind_place.ts): a group of
 * kinds, and inside 와인 one colour. Whatever the two sides are (a red and a
 * white, a takju and a yakju, a wine and a whisky) the guess is made one way:
 * the asked bottle is held against each recorded bottle in turn, on what
 * crosses between the two, and each thing is alike, unlike or neither.
 *
 * - A taste the reader liked crosses by where the bottle stands among its
 *   own kind, never by its number (a red soft for a red is like a white soft
 *   for a white), at the number read for each bottle itself, and only on a
 *   gauge both kinds are recorded by. A white's tannin and a soju's
 *   sourness are numbers no record is asked of, and where such a bottle
 *   stands on them among its own kind says nothing of a red or a wine. Two
 *   places within CLOSE of each other are alike, FAR apart or more unlike.
 *   · No taste crosses to or from a whisky: two sources of the same whisky
 *     disagree on its taste numbers as much as two whiskies do
 *     (likeness/whisky_sheet.ts).
 *   · A soju's sweetness and body cross like any taste both kinds are
 *     recorded by. No sugar is left after distilling and its body follows
 *     its strength (2.0 on average under 20%, 4.8 from 46%), but both are
 *     how the drink tastes, which is what a record asks and a number stores.
 *   · Body does not cross between a wine made as a red and one made as a
 *     white: drinkers of heavier reds drank no heavier whites once strength
 *     or price was held equal, and a rosé and a sparkling wine are made the
 *     white way. Between every other pair nothing was measured, and it
 *     crosses like any taste both kinds are read on.
 *   · The length of the finish never crosses.
 *   · A taste liked on a step that ONE_STEP of the recorded bottle's kind
 *     shares weighs nothing either way: nearly every red is dry, so liking
 *     one says nothing of how sweet a wine suits the reader. A bottle at
 *     the far end of its own kind (the sweetest whites) is still said to
 *     differ, beside whatever the guess is, and is not 잘 맞을 것 같아요.
 * - An aroma family both bottles carry is alike, and so is one the reader
 *   picked that the asked bottle carries, unless they marked the family
 *   아쉬웠어요 on any record. Only a picked one is named: the reader said
 *   nothing of the others, which weigh CARRIED of it. A whisky's
 *   nose is what its sheet is sure of (its casks, its smoke, the notes that
 *   repeat), not what one taster wrote.
 *   · The oak of a white the reader never picked says nothing of a red:
 *     drinkers of oaked reds scored oaked whites higher, and drinkers of
 *     oaked whites scored oaked reds no higher.
 * - The same maker is alike, and for two wines the same region or country
 *   (they crossed between a red and a white about as surely as inside one
 *   colour). A grape stays on its own side.
 * - Between two distilled drinks (a soju and a whisky) the strength crosses,
 *   by its own number: 40% is the same 40% in both. A bottle within
 *   STRENGTH_CLOSE points of one the reader took well is alike, one
 *   STRENGTH_FAR or more away unlike, weighed as a taste is and at CARRIED:
 *   the reader said nothing of it, unless they marked that bottle's 바디 or
 *   자극, and then it says nothing. Nor does a distance most of the asked
 *   kind stands at: every whisky is far stronger than a 17% soju.
 * - 피트 and 스파이시 gauges stay in their own kind.
 *
 * What is alike weighs by how few bottles of the asked side would be as
 * alike: standing where three whites in four stand says little, carrying an
 * aroma one white in five carries says much. What is unlike weighs by how
 * few bottles of the asked side stand as far from the recorded bottle, so
 * the usual bottle of a side is never strange for being of that side.
 *
 * - 잘 맞을 것 같아요: alike one recorded bottle by NEAR or more, on more
 *   than one thing, and unlike it on none. Where a taste crosses, the aromas
 *   are one thing however many families the two share, and a family the
 *   reader never picked weighs no more than a second thing must: what they
 *   did not say supports a likeness and does not make one. Where no taste
 *   crosses (a whisky and a wine) the nose is all there is to ask and each
 *   family counts, so what a cask is sure to leave can make a wine near on
 *   its own.
 *   A bottle alike few of the reader's bottles of one group must be more
 *   alike, so many and varied records do not make most of a side near.
 * - 낯설 것 같아요: unlike every recorded bottle a taste crosses from, by
 *   STRANGE or more and by more than it is alike; or of a character strong
 *   enough to divide drinkers that the reader has not met (the smoke of a
 *   peated malt in badge_for_bottle.ts, a spirit strong for its own kind and
 *   far stronger than anything they recorded, a making of [isDivisive]).
 * - 무난할 것 같아요 otherwise.
 *
 * A recorded bottle a taste crosses from is heard before one held on the
 * nose alone: a whisky beside a red takes nothing from what the red says of
 * a white, and makes it near only where the red does not find it strange.
 *
 * What the reader marked 아쉬웠어요 on another side is weighed as it is at
 * home (badge_for_bottle.ts), by places where home reads numbers, so a guess
 * is never harder on a bottle than a judgment of the same records would be:
 *
 * - A taste speaks for a bottle whose whole step stands, among its own kind,
 *   where the mark begins among the marked bottle's kind or beyond it. What
 *   the reader liked at the bottle's place on other records is taken off it,
 *   and a taste both liked and minded there says nothing either way.
 * - An aroma speaks for a bottle that carries it, less what the reader liked
 *   of the family and a bottle they took well that carried it.
 * - The maker of a bottle the reader would not have again speaks for its
 *   other bottles, less the maker's bottles they took well.
 * - A mark that speaks for the asked side as a whole (an aroma most of its
 *   bottles carry; between two wines, a taste the bottle has more of by its
 *   number alone, as every port is sweeter than a red), and one of which too
 *   little is left, only keep a bottle from 잘 맞을 것 같아요.
 * - A burden that named no side stays at its own place and does not cross.
 */
import { catalogLevelOf } from "../record_reading/facts/facts.ts";
import { kindOfStyle } from "../record_reading/facts/kind_of_style.ts";
import {
  type AromaFamily,
  type KindGroup,
  type PlaceAxis,
  type PlaceDimension,
  placeOfAbv,
  placeOfLevel,
  placesOf,
  shareOfFamily,
} from "../record_reading/facts/kind_place.ts";
import { gaugeSheet } from "../record_reading/record/questionnaire.ts";
import type { Reason } from "./badge_for_bottle.ts";
import {
  expectedLevels,
  factsOf,
  familiesCarried,
  type FitBottle,
  isOwnLevel,
  placedBottle,
} from "./fit_bottle.ts";
import { GROUP_READERS, type GroupReader } from "./likeness/groups.ts";
import {
  BURDEN,
  type DrunkBottle,
  FACT_BURDEN,
  KIND_WIDE,
  type Preferences,
  type TastePreference,
} from "./preferences_from_records.ts";

/** Two places this near, of 0 to 1 among each bottle's own kind, are alike. */
const CLOSE = 0.25;
/** Two places this far apart are unlike. */
const FAR = 0.5;
/**
 * 잘 맞을 것 같아요 where about this part of the asked side's bottles would
 * be as alike one recorded bottle, and 낯설 것 같아요 where about that part
 * would be as unlike: one bottle in five, and one in seven.
 */
const NEAR_PART = 0.2;
const STRANGE_PART = 0.15;
/** No likeness says more than one that this part of a side shares. */
const LEAST_PART = 0.05;
/**
 * What a likeness or a difference weighs: how few bottles of the asked side
 * share it. Parts multiply where weights add, so the weights of several
 * things reach a line where the part of the side that shares them all falls
 * under the line's part.
 */
const telling = (part: number) => -Math.log(Math.max(part, LEAST_PART));
const NEAR = telling(NEAR_PART);
const STRANGE = telling(STRANGE_PART);
/** A step this much of a kind shares says nothing of a reader who liked a bottle on it. */
const ONE_STEP = 0.8;
/** An aroma family the two bottles share, beside one the reader picked. */
const CARRIED = 0.5;
/**
 * The same region of a wine, and the same country, as parts of the line for
 * 잘 맞을 것 같아요. A wine's maker is 0.6 of it (fit_bottle.ts); between a
 * red and a white a shared region lifted liking about a fifth as much as a
 * shared maker, a shared country about an eighth.
 */
const SAME_REGION = 0.12;
const SAME_COUNTRY = 0.08;
/** No one likeness makes a bottle near: what is alike beside the heaviest thing weighs this part of the line or more. */
const SECOND = 1 / 3;
/**
 * A bottle alike this part or more of the reader's bottles of one group
 * needs no more than the line; alike a smaller part, it must be that much
 * rarer a likeness.
 */
const SUPPORTED = 0.5;
/**
 * Two spirits within this many points of ABV are alike in strength, and
 * unlike from this many: where the likeness of two whiskies' strengths has
 * faded to nothing (likeness/numbers.ts), and half of it.
 */
const STRENGTH_CLOSE = 4;
const STRENGTH_FAR = 8;
/** What a place between alike and unlike takes off a bottle's closeness at most. */
const BETWEEN = 0.25;
/** Two edges of steps this near are one place, and two weights this near one weight. */
const EDGE = 1e-9;

/** The groups that are wines, by their keys (kind_place.ts). */
const WINES: ReadonlySet<string> = new Set([
  "wine",
  "sweet_wine",
  "sparkling_wine",
  "fortified_wine",
]);

/** The wines made as a red: black grapes fermented on their skins. */
const RED_MADE: ReadonlySet<string> = new Set([
  "red_wine",
  "sweet_red_wine",
  "port_wine",
]);

/** The groups that are distilled. */
const DISTILLED: ReadonlySet<string> = new Set(["whisky", "distilled_soju"]);

/** The aroma family of oak. */
const OAK: AromaFamily = "effect_wood";

const kindOf = (bottle: FitBottle) =>
  kindOfStyle(bottle.style_key ?? bottle.region_entry);

export const third = (position: number): "low" | "mid" | "high" =>
  position < 1 / 3 ? "low" : position > 2 / 3 ? "high" : "mid";

/** The catalog levels a record of the bottle's kind is asked a gauge of. */
function levelsAsked(bottle: FitBottle): ReadonlySet<string> {
  const sheet = gaugeSheet(bottle.category, kindOf(bottle));
  return new Set(
    [...sheet.palate, ...sheet.finish].flatMap((gauge) => {
      const level = catalogLevelOf(gauge.axis);
      return level ? [level] : [];
    }),
  );
}

/** A side of a crossing: the group's key and the bottle's kind. */
type Sided = { group: string; kind: string | null | undefined };

/** Whether a taste of a bottle recorded on one side says something of a bottle of another. */
function crosses(
  axis: PlaceAxis,
  from: Sided,
  to: Sided,
  gauges: ReadonlySet<string>,
): boolean {
  if (!gauges.has(axis) || axis === "finish_length") return false;
  if (from.group === "whisky" || to.group === "whisky") return false;
  if (axis === "body" && WINES.has(from.group) && WINES.has(to.group)) {
    return RED_MADE.has(from.kind ?? "") === RED_MADE.has(to.kind ?? "");
  }
  return true;
}

/** Whether an aroma family the reader did not pick, carried by a bottle recorded on one side, says something of a bottle of another. */
function carries(family: AromaFamily, from: Sided, to: Sided): boolean {
  const toRedFromWhite = WINES.has(from.group) && WINES.has(to.group) &&
    !RED_MADE.has(from.kind ?? "") && RED_MADE.has(to.kind ?? "");
  return !(family === OAK && toRedFromWhite);
}

/** A bottle's nose, and the part of its own shelf that carries a family. */
type Nose = {
  families: ReadonlySet<AromaFamily>;
  part: (family: AromaFamily) => number;
};

type FrameNoses = Map<
  string,
  { bottles: number; carry: Map<AromaFamily, number> }
>;
const FRAME_NOSES = new WeakMap<GroupReader, FrameNoses>();

/** How many reference bottles of each frame carry each family, by the reader's own reading. */
function frameNoses(reader: GroupReader): FrameNoses {
  let frames = FRAME_NOSES.get(reader);
  if (frames) return frames;
  FRAME_NOSES.set(reader, frames = new Map());
  for (const sheet of reader.reference()) {
    let frame = frames.get(sheet.frame);
    if (!frame) {
      frames.set(sheet.frame, frame = { bottles: 0, carry: new Map() });
    }
    frame.bottles++;
    for (const family of reader.nose(sheet)) {
      frame.carry.set(family, (frame.carry.get(family) ?? 0) + 1);
    }
  }
  return frames;
}

/**
 * The aroma families a bottle is held against a bottle of another kind on:
 * what is written of it and what its making leaves, or for a group read by
 * a sheet (a whisky) what that sheet is sure of. How few bottles carry a
 * family is counted by the same reading: over the kind's bottles, or over
 * the reference bottles of the sheet's frame.
 */
function noseOf(bottle: FitBottle, group: string): Nose {
  const reader = GROUP_READERS[group];
  if (!reader) {
    return {
      families: familiesCarried(bottle),
      part: (family) =>
        shareOfFamily(family, bottle.style_key, bottle.category) ?? 1,
    };
  }
  const sheet = reader.sheet(bottle);
  const frame = frameNoses(reader).get(sheet.frame);
  return {
    families: reader.nose(sheet),
    part: (family) =>
      frame ? (frame.carry.get(family) ?? 0) / frame.bottles : 1,
  };
}

/** One thing the asked bottle is alike or unlike a recorded bottle on. */
export type Tie = {
  /** What a sentence can name; none for a place of origin. */
  reason?: Reason;
  weight: number;
  /** Weighs and is never named: the reader did not say it. */
  unsaid?: true;
  /** Where the recorded bottle stood on a taste, among its own kind. */
  stood?: number;
};

/** What the reader said of aromas over all their records: the families they picked as liked and marked nowhere, and the families they marked 아쉬웠어요. */
type AromasSaid = {
  picked: ReadonlySet<AromaFamily>;
  marked: ReadonlySet<AromaFamily>;
};

/** Something the reader marked 아쉬웠어요 on another side that speaks for the asked bottle. */
export type Minded = {
  reason: Reason;
  weight: number;
  /** It only keeps the bottle from 잘 맞을 것 같아요. */
  light?: true;
};

/** The asked bottle held against the recorded bottle it comes closest to. */
export type Held = {
  side: "near" | "plain" | "different";
  alike: readonly Tie[];
  unlike: readonly Tie[];
  /** The group the recorded bottle is of, as the reader would say it. */
  from: string | null;
  /** What is alike, in parts of the line for 잘 맞을 것 같아요: what a burden the reader marked is held against. */
  weight: number;
  /** How close the bottle comes among the guesses of its face, higher closer. */
  closeness: number;
};

type Place = NonNullable<ReturnType<typeof placeOfLevel>>;

/** A bottle on one taste: the number read for the bottle itself, where it stands with it among its own kind, and the third it is named by. */
type Read = { level: number; place: Place; third: "low" | "mid" | "high" };

/** The asked bottle, read once for every recorded bottle it is held against. */
type Asked = {
  bottle: FitBottle;
  side: Sided;
  /** The catalog levels a record of the bottle's kind is asked a gauge of. */
  gauges: ReadonlySet<string>;
  nose: Nose;
  /** Null for a taste whose number is not the bottle's own. */
  read: (axis: PlaceDimension) => Read | null;
  /** The place a step of the bottle's kind holds on a taste. */
  step: (axis: PlaceDimension, level: number) => Place | null;
  /** The bottle's own strength in ABV points, where the catalog states it. */
  strength: number | null;
  /** The parts of the bottle's kind weaker than a strength, and no stronger than it; null where the kind's strengths are not counted. */
  strengths: (abv: number) => { below: number; upTo: number } | null;
};

const strengthOf = (bottle: FitBottle) =>
  bottle.abv?.of === "bottle" ? bottle.abv.percent : null;

function askedBottle(bottle: FitBottle, group: KindGroup): Asked {
  const placed = placedBottle(bottle, { asRead: true });
  const levels = expectedLevels(bottle, { asRead: true });
  const thirds = placesOf(placed);
  const step = (axis: PlaceDimension, level: number) =>
    placeOfLevel(axis, placed.style_key, placed.category_key, level);
  const reads = new Map<PlaceDimension, Read | null>();
  const readOn = (axis: PlaceDimension): Read | null => {
    const known = levels[axis];
    const place = known && isOwnLevel(known.of)
      ? step(axis, known.level)
      : null;
    return known && place
      ? {
        level: known.level,
        place,
        third: third(thirds[axis]?.standing ?? place.standing),
      }
      : null;
  };
  return {
    bottle,
    side: { group: group.key, kind: kindOf(bottle) },
    gauges: levelsAsked(bottle),
    nose: noseOf(bottle, group.key),
    read: (axis) => {
      if (!reads.has(axis)) reads.set(axis, readOn(axis));
      return reads.get(axis)!;
    },
    step,
    strength: strengthOf(bottle),
    strengths: (abv) => {
      const place = placeOfAbv(placed.style_key, placed.category_key, abv);
      return place && {
        below: place.position - place.share / 2,
        upTo: place.position + place.share / 2,
      };
    },
  };
}

/** A bottle the reader recorded on another side and did not turn down. */
type Recorded = {
  one: DrunkBottle;
  /** The group it is of, and that group's name. */
  group: string;
  name: string;
  side: Sided;
  /** The catalog levels a record of its kind is asked a gauge of. */
  gauges: ReadonlySet<string>;
  nose: ReadonlySet<AromaFamily>;
};

/**
 * Whether a taste the reader liked of a recorded bottle is held against the
 * asked one: a gauge both kinds are recorded by, that crosses between their
 * sides.
 */
const heldOn = (axis: PlaceAxis, { side, gauges }: Recorded, asked: Asked) =>
  gauges.has(axis) && crosses(axis, side, asked.side, asked.gauges);

/**
 * How a taste the reader marked on another side speaks for the asked bottle:
 * by where the bottle stands, only by its number, or not at all.
 */
function speaksFor(
  asked: Asked,
  group: string,
  line: TastePreference,
): "place" | "number" | null {
  if (
    line.side !== "burden" || line.mindedFrom === undefined ||
    !crosses(line.axis, { group, kind: line.kind }, asked.side, asked.gauges)
  ) return null;
  const read = asked.read(line.axis as PlaceDimension);
  if (!read) return null;
  const up = line.reach === "up";
  // The whole step the bottle stands on lies where the burden speaks.
  const edge = read.place.position + (up ? -1 : 1) * read.place.share / 2;
  if ((up ? line.mindedFrom - edge : edge - line.mindedFrom) <= EDGE) {
    return "place";
  }
  // Two wines are read on one scale: a port is sweeter than any red,
  // wherever it stands among ports.
  const beyond = (up ? read.level - line.level : line.level - read.level) -
    (line.kindWide ? 1 : 0);
  return WINES.has(group) && WINES.has(asked.side.group) && beyond >= 0
    ? "number"
    : null;
}

/** What the reader liked at the asked bottle's place on a taste, over every recorded bottle. */
function likedAt(
  asked: Asked,
  recorded: readonly Recorded[],
  axis: PlaceDimension,
): number {
  const read = asked.read(axis);
  if (!read) return 0;
  let liked = 0;
  for (const each of recorded) {
    if (!heldOn(axis, each, asked)) continue;
    for (const line of each.one.likes) {
      if (
        line.axis === axis && line.position !== undefined &&
        Math.abs(read.place.position - line.position) <= CLOSE
      ) liked += line.weight;
    }
  }
  return liked;
}

/**
 * The tastes the reader marked on another side, for the asked bottle, and
 * the tastes those marks leave nothing to say of: what was liked at the
 * bottle's place is taken off a burden, each at its own weight, and a taste
 * both liked and minded there is neither alike nor a burden.
 */
function mindedTastes(
  asked: Asked,
  preferences: Preferences,
  recorded: readonly Recorded[],
): { minded: Minded[]; silent: ReadonlySet<PlaceAxis> } {
  const spoken = new Map<
    PlaceAxis,
    { up: number; down: number; byPlace: boolean }
  >();
  for (const [group, other] of preferences) {
    for (const answered of other.tastes) {
      const line = answered.asRead ?? answered;
      const how = speaksFor(asked, group, line);
      if (!how) continue;
      const on = spoken.get(line.axis) ?? { up: 0, down: 0, byPlace: false };
      on[line.reach === "up" ? "up" : "down"] += line.weight;
      on.byPlace ||= how === "place";
      spoken.set(line.axis, on);
    }
  }
  const minded: Minded[] = [];
  for (const [axis, { up, down, byPlace }] of spoken) {
    const left = up + down - likedAt(asked, recorded, axis as PlaceDimension);
    if (left < BURDEN) continue;
    minded.push({
      // Named by the side the reader minded, too little or too much.
      reason: { axis, level: down > up ? "low" : "high" },
      weight: left,
      ...(byPlace ? {} : { light: true as const }),
    });
  }
  return { minded, silent: new Set(spoken.keys()) };
}

/**
 * The aromas the reader marked on another side, for the asked bottle, with
 * what they said of aromas on every record. A burden is spared by what the
 * reader liked of the family and by a bottle they took well that carried it;
 * one most of the asked side carries tells none of its bottles apart.
 */
function mindedAromas(
  asked: Asked,
  preferences: Preferences,
  recorded: readonly Recorded[],
): { minded: Minded[]; said: AromasSaid } {
  const liked = new Map<AromaFamily, number>();
  const against = new Map<AromaFamily, number>();
  const picked = new Set<AromaFamily>();
  for (const other of preferences.values()) {
    for (const line of other.aromas) {
      const sums = line.side === "burden" ? against : liked;
      sums.set(line.family, (sums.get(line.family) ?? 0) + line.weight);
      if (line.side === "like" && !line.implied) picked.add(line.family);
    }
  }
  const minded: Minded[] = [];
  for (const [family, weight] of against) {
    picked.delete(family);
    if (!asked.nose.families.has(family)) continue;
    const enjoyed = Math.max(
      0,
      ...recorded.filter((one) => one.nose.has(family))
        .map(({ one }) => one.taken),
    );
    const left = weight - Math.max(liked.get(family) ?? 0, enjoyed);
    const reason = { family };
    if (left >= BURDEN) {
      const ofSide = asked.nose.part(family) >= KIND_WIDE;
      minded.push({
        reason,
        weight: left,
        ...(ofSide ? { light: true as const } : {}),
      });
    } else if (!liked.has(family)) {
      minded.push({ reason, weight, light: true });
    }
  }
  return { minded, said: { picked, marked: new Set(against.keys()) } };
}

/**
 * The maker of a bottle the reader would not have again, for another bottle
 * of the maker: less the maker's bottles they took well.
 */
function mindedMaker(asked: Asked, preferences: Preferences): Minded[] {
  const maker = factsOf(asked.bottle).find((fact) => fact.kind === "producer");
  if (!maker) return [];
  let net = 0;
  for (const other of preferences.values()) {
    for (const one of other.bottles) {
      const same = one.facts.some((fact) =>
        fact.kind === "producer" && fact.key === maker.key
      );
      if (same) net += one.side === "like" ? one.weight : -one.weight;
    }
  }
  if (net >= 0) return [];
  const weight = -net * maker.weight * FACT_BURDEN;
  return [{
    reason: { fact: "producer", name: maker.name },
    weight,
    ...(weight >= BURDEN ? {} : { light: true as const }),
  }];
}

/** The asked bottle against one recorded bottle. */
type Against = Omit<Held, "side" | "from"> & {
  from: string;
  /** The group the recorded bottle is of. */
  group: string;
  /** What is unlike, weighed. */
  apart: number;
  /** A taste of the recorded bottle was held against the asked one. */
  tasted: boolean;
};

/** The country a region key opens with, and the key where it names more than the country. */
function origin(key: string | null | undefined) {
  if (!key) return null;
  const [country] = key.split("_");
  return { country, region: key === country ? null : key };
}

const total = (ties: readonly Tie[]) =>
  ties.reduce((sum, tie) => sum + tie.weight, 0);

/**
 * The part of the asked bottle's kind that lies within CLOSE of where the
 * recorded bottle stood on a taste, and the part as far from it as [gap] or
 * farther.
 */
function partsAround(
  asked: Asked,
  axis: PlaceDimension,
  stood: number,
  gap: number,
) {
  const parts = { close: 0, far: 0 };
  for (let level = 1; level <= 5; level++) {
    const place = asked.step(axis, level);
    if (!place) continue;
    const away = Math.abs(place.position - stood);
    if (away <= CLOSE) parts.close += place.share;
    else if (away >= gap) parts.far += place.share;
  }
  return parts;
}

/** The tastes the reader liked of a recorded bottle, against where the asked bottle stands. */
function tastesAgainst(
  asked: Asked,
  recorded: Recorded,
  silent: ReadonlySet<PlaceAxis>,
) {
  const alike: Tie[] = [];
  const unlike: Tie[] = [];
  let closeness = 0;
  let tasted = false;
  for (const line of recorded.one.likes) {
    const axis = line.axis as PlaceDimension;
    const stood = line.position;
    const read = asked.read(axis);
    if (
      stood === undefined || !read || silent.has(axis) ||
      !heldOn(axis, recorded, asked)
    ) continue;
    const gap = Math.abs(read.place.position - stood);
    const reason: Reason = { axis, level: read.third };
    if ((line.share ?? 0) >= ONE_STEP) {
      // Liked where nearly all of its kind stands, the taste weighs nothing
      // either way. A bottle at the far end of its own kind is still said
      // to differ, and so is not near.
      if (gap >= FAR) {
        unlike.push({ reason, weight: 0, stood: line.standing });
        closeness -= BETWEEN;
      }
      continue;
    }
    tasted = true;
    const parts = partsAround(asked, axis, stood, gap);
    if (gap <= CLOSE) {
      const weight = telling(parts.close) * line.weight;
      alike.push({ reason, weight, stood: line.standing });
      // The nearer of two alike places comes first in a list.
      closeness += weight * (1 - gap / CLOSE / 2);
    } else if (gap >= FAR) {
      const weight = telling(parts.far) * line.weight;
      unlike.push({ reason, weight, stood: line.standing });
      closeness -= weight;
    } else closeness -= BETWEEN * (gap - CLOSE) / (FAR - CLOSE);
  }
  return { alike, unlike, closeness, tasted };
}

/**
 * The strength of a distilled drink the reader took well, against the
 * strength of an asked one that is distilled too: a thing the reader never
 * said, by how few bottles of the asked kind are as near it or as far.
 */
function strengthAgainst(asked: Asked, { one, side }: Recorded) {
  const held = { alike: [] as Tie[], unlike: [] as Tie[], closeness: 0 };
  const theirs = one.strength;
  const mine = asked.strength;
  if (
    theirs === undefined || mine === null || one.taken <= 0 ||
    !DISTILLED.has(side.group) || !DISTILLED.has(asked.side.group)
  ) return null;
  const gap = Math.abs(mine - theirs);
  const here = asked.strengths(mine);
  const stood = placeOfAbv(
    one.bottle.style_key ?? one.bottle.region_entry,
    one.bottle.category,
    theirs,
  )?.position;
  if (!here) return null;
  const tie = (part: number): Tie => ({
    reason: { axis: "alcohol", level: third((here.below + here.upTo) / 2) },
    weight: telling(part) * CARRIED * one.taken,
    unsaid: true,
    ...(stood === undefined ? {} : { stood }),
  });
  if (gap <= STRENGTH_CLOSE) {
    const low = asked.strengths(theirs - STRENGTH_CLOSE)!;
    const high = asked.strengths(theirs + STRENGTH_CLOSE)!;
    const alike = tie(high.upTo - low.below);
    held.alike.push(alike);
    held.closeness += alike.weight * (1 - gap / STRENGTH_CLOSE / 2);
  } else if (gap >= STRENGTH_FAR) {
    const low = asked.strengths(theirs - gap)!;
    const high = asked.strengths(theirs + gap)!;
    const far = low.upTo + 1 - high.below;
    // As far as most of the asked kind stands, the bottle is of its kind
    // and no more.
    if (far >= ONE_STEP) return null;
    const unlike = tie(far);
    held.unlike.push(unlike);
    held.closeness -= unlike.weight;
  } else {
    held.closeness -= BETWEEN * (gap - STRENGTH_CLOSE) /
      (STRENGTH_FAR - STRENGTH_CLOSE);
  }
  return held;
}

/**
 * The aroma families the asked bottle carries that the recorded bottle
 * carries too or the reader picked, heaviest first. A family the reader
 * marked is no likeness, and one they never picked weighs [most] at most.
 */
function aromasAgainst(
  asked: Asked,
  { one, side, nose }: Recorded,
  { picked, marked }: AromasSaid,
  most: number,
): Tie[] {
  return [...asked.nose.families].flatMap((family): Tie[] => {
    if (marked.has(family)) return [];
    const said = picked.has(family);
    const shared = nose.has(family) && carries(family, side, asked.side)
      ? CARRIED * one.taken
      : 0;
    const rare = telling(asked.nose.part(family));
    const weight = said ? rare : Math.min(rare * shared, most);
    return weight > 0
      ? [{
        reason: { family },
        weight,
        ...(said ? {} : { unsaid: true as const }),
      }]
      : [];
  }).sort((a, b) => b.weight - a.weight);
}

/** The maker, else for two wines the place: one thing of where the bottle comes from. */
function originAgainst(asked: Asked, { one, group }: Recorded): Tie[] {
  const maker = factsOf(asked.bottle).find((fact) => fact.kind === "producer");
  const theirs = factsOf(one.bottle).find((fact) => fact.kind === "producer");
  if (maker && maker.key === theirs?.key) {
    return [{
      reason: { fact: "producer", name: maker.name },
      weight: maker.weight * NEAR * one.taken,
    }];
  }
  const here = origin(asked.bottle.region_key);
  const there = origin(one.bottle.region_key);
  if (!here || !there || !WINES.has(group) || !WINES.has(asked.side.group)) {
    return [];
  }
  const part = here.region && here.region === there.region
    ? SAME_REGION
    : here.country === there.country
    ? SAME_COUNTRY
    : 0;
  return part > 0 ? [{ weight: one.taken * NEAR * part, unsaid: true }] : [];
}

function against(
  asked: Asked,
  recorded: Recorded,
  said: AromasSaid,
  silent: ReadonlySet<PlaceAxis>,
): Against {
  const tastes = tastesAgainst(asked, recorded, silent);
  const strength = strengthAgainst(asked, recorded);
  const tasteCrosses = [...asked.gauges].some((axis) =>
    heldOn(axis as PlaceAxis, recorded, asked)
  );
  // Where a taste crosses, what the reader never said of the nose supports
  // a likeness and does not make one: no more than a second thing must weigh.
  const aromas = aromasAgainst(
    asked,
    recorded,
    said,
    tasteCrosses ? NEAR * SECOND : Infinity,
  );
  const alike = [
    ...tastes.alike,
    ...(strength?.alike ?? []),
    // One thing where a taste crosses; each family where the nose is all
    // the two bottles can be held against on.
    ...aromas.slice(0, tasteCrosses ? 1 : aromas.length),
    ...originAgainst(asked, recorded),
  ].filter((tie) => tie.weight > 0).sort((a, b) => b.weight - a.weight);
  const unlike = [...tastes.unlike, ...(strength?.unlike ?? [])];
  return {
    alike,
    unlike,
    weight: total(alike),
    apart: total(unlike),
    closeness: tastes.closeness + (strength?.closeness ?? 0) +
      total(alike.filter((tie) => tie.stood === undefined)),
    from: recorded.name,
    group: recorded.group,
    tasted: tastes.tasted || strength !== null,
  };
}

/** Alike a recorded bottle by the line or more, on more than one thing, and unlike it on none. */
const isAlike = (one: Against) =>
  one.unlike.length === 0 && one.weight >= NEAR &&
  one.weight - Math.max(...one.alike.map((tie) => tie.weight)) >=
    NEAR * SECOND - EDGE;

const isUnlike = (one: Against) =>
  one.apart >= STRANGE && one.apart > one.weight;

/** The asked bottle against every recorded bottle, and the side the closest of them gives the guess. */
function heldAgainst(
  asked: Asked,
  recorded: readonly Recorded[],
  said: AromasSaid,
  silent: ReadonlySet<PlaceAxis>,
): Held {
  const compared = recorded.map((one) => against(asked, one, said, silent))
    .filter((one) => one.alike.length + one.unlike.length > 0);
  // The fewer of the reader's bottles of one group a bottle is alike, the
  // more alike it must be. Each group speaks for itself: a whisky beside
  // the reds takes nothing from what the reds say of a white.
  const groups = new Map<string, { all: number; alike: number }>();
  for (const one of compared) {
    const counted = groups.get(one.group) ?? { all: 0, alike: 0 };
    groups.set(one.group, {
      all: counted.all + 1,
      alike: counted.alike + Number(isAlike(one)),
    });
  }
  const isNear = (one: Against) => {
    const { all, alike } = groups.get(one.group)!;
    return isAlike(one) &&
      one.weight >= NEAR + telling(Math.min(1, alike / all / SUPPORTED));
  };
  const tasted = compared.filter((one) => one.tasted);
  // Unlike every bottle a taste crosses from, the bottle is strange whatever
  // a bottle held on the nose alone says of it.
  const strange = tasted.length > 0 && tasted.every(isUnlike);
  // The near one speaks, then one a taste crosses from, then the closest.
  const best =
    [...(strange ? tasted : compared)].sort((a, b) =>
      Number(isNear(b)) - Number(isNear(a)) ||
      Number(b.tasted) - Number(a.tasted) ||
      b.closeness - a.closeness
    )[0];
  if (!best) {
    return {
      side: "plain",
      alike: [],
      unlike: [],
      from: null,
      weight: 0,
      closeness: 0,
    };
  }
  return {
    side: strange ? "different" : isNear(best) ? "near" : "plain",
    alike: best.alike,
    unlike: best.unlike,
    from: best.from,
    weight: best.weight / NEAR,
    // A list's order reads closeness in hundredths over a few units (service.ts).
    closeness: best.closeness / (2 * NEAR),
  };
}

/** What the reader's records of the other sides say of a bottle of a side they have none of. */
export type Borrowed = {
  /** The bottle against the recorded bottle it comes closest to. */
  held: Held;
  /** What the reader marked on those sides that speaks for the bottle. */
  minded: readonly Minded[];
  /** Every aroma family the reader has met: what says which strong one would be new. */
  met: ReadonlySet<AromaFamily>;
  /** The bottle is a spirit of a strength the reader has not met ([isUnmetStrength]). */
  unmetStrength: boolean;
  /** The groups the records are of, as the reader would say them. */
  from: readonly string[];
};

/** Null for a reader with no record. */
export function borrowed(
  bottle: FitBottle,
  group: KindGroup,
  preferences: Preferences,
): Borrowed | null {
  const from: string[] = [];
  const recorded: Recorded[] = [];
  const met = new Set<AromaFamily>();
  let strongest = 0;
  for (const [key, other] of preferences) {
    strongest = Math.max(strongest, other.strongest);
    if (!from.includes(other.name)) from.push(other.name);
    for (const one of other.drunk) {
      recorded.push({
        one,
        group: key,
        name: other.name,
        side: { group: key, kind: kindOf(one.bottle) },
        gauges: levelsAsked(one.bottle),
        nose: noseOf(one.bottle, key).families,
      });
    }
    for (const family of other.met) met.add(family);
  }
  if (from.length === 0) return null;
  const asked = askedBottle(bottle, group);
  const tastes = mindedTastes(asked, preferences, recorded);
  const aromas = mindedAromas(asked, preferences, recorded);
  return {
    held: heldAgainst(asked, recorded, aromas.said, tastes.silent),
    minded: [
      ...tastes.minded,
      ...aromas.minded,
      ...mindedMaker(asked, preferences),
    ],
    met,
    unmetStrength: isUnmetStrength(asked, strongest),
    from,
  };
}

/**
 * Whether the bottle is a spirit stronger by STRENGTH_FAR points or more
 * than half its own kind, and than anything the reader recorded: a strength
 * they have not met, as a peated malt's smoke is an aroma they have not. A
 * spirit of its kind's usual strength is never strange for being a spirit.
 */
function isUnmetStrength(asked: Asked, strongest: number): boolean {
  const { strength } = asked;
  if (strength === null || !DISTILLED.has(asked.side.group)) return false;
  const weaker = asked.strengths(strength - STRENGTH_FAR);
  return strength - strongest >= STRENGTH_FAR && weaker !== null &&
    weaker.upTo >= 0.5;
}

/** Makings that divide drinkers of a sake: long ageing, and the wild, sharp kimoto and yamahai starters. */
const DIVISIVE_SAKE_MAKINGS: ReadonlySet<string> = new Set([
  "extended_maturation",
  "kimoto_starter",
  "yamahai_starter",
]);

/**
 * Whether the bottle is of a making the trade's own writing calls a divider
 * of drinkers. Asked only of a bottle that is guessed at, whose side the
 * reader has by then no record of: once they record one, their record
 * speaks. A whole kind is never one (an orange wine and a sherry are held
 * against what the reader drank like any wine), and a character no catalog
 * field marks (how strongly a yakju smells of nuruk) cannot be asked.
 */
export function isDivisive(bottle: FitBottle): boolean {
  return bottle.category === "sake" &&
    bottle.processes.some((key) => DIVISIVE_SAKE_MAKINGS.has(key));
}
