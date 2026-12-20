/**
 * Which badge a bottle gets next to what the reader has recorded.
 *
 * The bottle is held against the reader's preferences in its own group of
 * kinds (preferences_from_records.ts), where they have a record of its side
 * of the group, on three kinds of ground, in this order of weight:
 *
 * 1. the reader's own answers, taste by taste and aroma by aroma, held
 *    against what the bottle is expected to taste like (fit_bottle.ts);
 * 2. the facts it shares with bottles the reader wanted again or would not
 *    have again: the place and grape of a wine, the distillery and cask of a
 *    whisky, the brewery and grade of a sake, the brewery and what it is
 *    made from for a Korean drink;
 * 3. nothing else: a bottle that shares neither is 편안함, with no reason
 *    to name.
 *
 * The badges:
 *
 * - no record of the bottle's side (its group, or its colour inside 와인):
 *   guessed from the reader's records of the other sides (untried_side.ts),
 *   and unjudged only for a reader with no record at all or a bottle
 *   nothing is known of. A guess holds the bottle against each recorded
 *   bottle on what crosses between the two sides and wears the face it
 *   leans to: 잘 맞을 것 같아요 where it is alike one of them, 낯설 것
 *   같아요 where it is unlike all of them or of a strong character the
 *   reader has not met, 아쉬울 것 같아요 where it stands where they marked
 *   a burden, 무난할 것 같아요 otherwise;
 * - a number the reader called a burden, not outweighed by a like on the same
 *   number, or the facts of a bottle they would not have again: 아쉬움;
 * - a strong character the reader has never met in this group (the smoke of
 *   a peated malt: it is noticed at trace amounts, and "반기는 쪽과 밀어내는
 *   쪽이 갈려요", effect_smoke), a
 *   number two and a half steps or more from every one they liked, or far
 *   tastes that weigh more than what matches: 낯설 수 있음. This is a
 *   statement of difference, never of dislike;
 * - several things inside what the reader liked, weighing enough together,
 *   or the bottle wanted again when it is the only one recorded in the
 *   group: 딱 맞음. One match is
 *   never enough;
 * - otherwise 편안함: compared, and nothing stands out either way.
 *
 * A taste is held on the 1 to 5 numbers: a bottle within one step of a liked
 * one is inside, one two steps away is outside. A like and a burden on the
 * same number meet at their own weights; how common the number is in the kind
 * only lowers what a match says. A number only the maker's house style or the
 * kind gives counts half and never makes a difference stark. An aroma picked in the mouth or after
 * swallowing is held against the bottle's tags of that stage where it has
 * any, otherwise against its nose. 피트 and 스파이시 are held against whether
 * the bottle carries the aroma at all; a tag that is missing never counts
 * against a bottle.
 */
import {
  type AromaFamily,
  kindGroup,
  type PlaceAxis,
  placesOf,
  shareOfFamily,
} from "../record_reading/facts/kind_place.ts";
import {
  BASIS_WEIGHT,
  expectedLevels,
  type FactKind,
  factsOf,
  familiesCarried,
  type FitBottle,
  isOwnLevel,
  lacksFamily,
  placedBottle,
  smokyByCharacter,
  tagsOf,
} from "./fit_bottle.ts";
import {
  BURDEN,
  FACT_BURDEN,
  type KindPreferences,
  type PeatSpicePreference,
  type Preferences,
  type TastePreference,
} from "./preferences_from_records.ts";
import { familiesOfBottle } from "../record_reading/facts/kind_place.ts";
import {
  type Borrowed,
  borrowed,
  isDivisive,
  third,
  type Tie,
} from "./untried_side.ts";

export type { TasteFitBadge } from "../contract/api.g.ts";
import type { TasteFitBadge } from "../contract/api.g.ts";
import type { LikenessGround } from "./likeness/verdict.ts";

/**
 * One thing the verdict rests on: a dimension at the bottle's third of its
 * kind, an aroma family, or a fact it shares with a bottle the reader took
 * well or badly. `absent` says the bottle does not carry the family (피트,
 * 스파이시) and the verdict rests on that.
 */
export type Reason =
  | { axis: PlaceAxis; level: "low" | "mid" | "high" }
  | { family: AromaFamily; absent?: true }
  | { fact: FactKind; name: string };

export type Verdict = {
  badge: TasteFitBadge;
  /** Why no badge is shown: the bottle has no data, or the reader has no record to read it from. */
  unjudged?: "no_data" | "no_record";
  /** The group of kinds the bottle belongs to, as the reader would say it. */
  group: string | null;
  /** What the verdict rests on, heaviest first, at most three. */
  reasons: readonly Reason[];
  /** Up to three of the bottle's aroma tags, those of a family in the reasons first. */
  aromas: readonly string[];
  /**
   * How close the bottle comes among those of its badge, higher closer: what
   * matches less what differs or was minded. The reader's only bottle of the
   * group, wanted again, comes first. Only a list's order reads it.
   */
  closeness: number;
  /**
   * The bottle is of a side the reader has no record of, and was held
   * against their records of the other sides: the badge is the face of the
   * verdict the guess leans to, and this says what it was read from.
   */
  guess?: {
    from: readonly string[];
    side: GuessSide;
    /** Where the reader's likes on each dimension of the reasons stood in their own kinds. */
    liked: Readonly<Partial<Record<PlaceAxis, "low" | "mid" | "high">>>;
    /** The kinds each of those likes was recorded in. */
    likedFrom?: Readonly<Partial<Record<PlaceAxis, readonly string[]>>>;
    /**
     * Reasons of the side the guess did not take: a difference beside a
     * plain guess, a match beside a different one. The sentence says both.
     */
    other?: readonly Reason[];
  };
  /**
   * The verdict was read by likeness (likeness/verdict.ts): which rule gave
   * the face, and the recorded bottle it names. Its copy is written from
   * the reasons, like every verdict's.
   */
  likeness?: LikenessGround;
};

export type GuessSide = "near" | "plain" | "different" | "burden";

const GUESS_BADGE: Readonly<Record<GuessSide, TasteFitBadge>> = {
  near: "star",
  plain: "neutral",
  different: "unfamiliar",
  burden: "caution",
};

/** A liked gauge step covers this many steps either side in full, and nothing one step further. */
const STEP_RANGE = 1;
/** About three steps of the scale away: a difference that speaks whatever else matches. */
const STARK_STEPS = 2.5;
/** Likes on a dimension must weigh this much before a far place counts as different. */
const SETTLED = 0.3;
/** What the matching dimensions, families and facts must weigh together for 딱 맞음. */
const MATCH = 1.0;
/** A dimension or family counts as one of the "several" from this weight. */
const COUNTED = 0.15;
/**
 * Dimensions whose stored numbers a drink's sources read differently. A
 * whisky's sweetness is the cask's vanilla and dried fruit to one source and
 * left-over sugar to another (none is left after distilling), so it counts
 * half and never makes a difference stark; the detail screen does not draw it
 * either (service.ts).
 */
const AXIS_TRUST: Readonly<
  Record<string, Readonly<Partial<Record<PlaceAxis, number>>>>
> = {
  whisky: { sweetness: 0.5 },
};
/** A family this common in the kind is no surprise to anyone who drinks it. */
const COMMON_FAMILY = 0.5;
/** How many times what the reader minded counts against what they liked of a bottle. */
const MINDED_COUNTS = 2;
/** What the reader's one bottle wanted again adds to its closeness, so it leads its list. */
const WANTED_AGAIN_FIRST = 10;

/** The aroma family whose tags answer a 피트 or 스파이시 gauge. */
const TAG_FAMILY: Readonly<Record<PeatSpicePreference["tag"], AromaFamily>> = {
  peat: "effect_smoke",
  spice: "effect_spice",
};
/**
 * A bottle that carries the 피트 or 스파이시 the reader liked the absence of
 * counts half of a dimension that lies far: a tag says the aroma is there,
 * never how much.
 */
const TAG_APART = 0.5;

/** How many steps of the 1 to 5 scale the number lies outside what the preference reaches, 0 inside it. */
function stepsOutside(line: TastePreference, level: number): number {
  const from = line.level;
  return line.reach === "up"
    ? Math.max(0, from - level)
    : line.reach === "down"
    ? Math.max(0, level - from)
    : Math.abs(level - from);
}

/** How much of a like reaches the number: all of it within STEP_RANGE, none a step further. */
function cover(line: TastePreference, level: number): number {
  return Math.min(1, Math.max(0, STEP_RANGE + 1 - stepsOutside(line, level)));
}

/**
 * Whether a burden speaks for the number: the numbers on the side it named,
 * its own included; kind-wide, from one step beyond its own.
 */
function minded(line: TastePreference, level: number): boolean {
  const beyond = line.reach === "up"
    ? level - line.level
    : line.reach === "down"
    ? line.level - level
    : -Math.abs(level - line.level);
  return beyond >= (line.kindWide ? 1 : 0);
}

/**
 * A weighed reason. A number only guessed from the maker or the kind weighs
 * but is never shown (`guessed`), and neither is an aroma the reader did not
 * name themselves (`unsaid`).
 */
type Weighed = {
  reason: Reason;
  weight: number;
  guessed?: boolean;
  unsaid?: boolean;
};

/** What the verdict collects: burdens, matches, differences, and light minds that only hold back 딱 맞음. */
type Ground = {
  burdens: Weighed[];
  matches: Weighed[];
  different: Weighed[];
  light: Weighed[];
  /** How many of the reader's kinds of answer met something of the bottle. */
  compared: number;
  /** One difference large enough to speak whatever else matches. */
  stark: boolean;
  /** Dimensions met only a step beyond everything the reader liked, by the side they lie on. */
  beyond: { up: number; down: number };
};

/** A reason of one family or one fact is one reason, the heavier. */
function put(
  items: Weighed[],
  reason: Reason,
  weight: number,
  unsaid = false,
) {
  const same = items.find(({ reason: other }) =>
    ("family" in other && "family" in reason &&
      other.family === reason.family && other.absent === reason.absent) ||
    ("fact" in other && "fact" in reason && other.fact === reason.fact &&
      other.name === reason.name)
  );
  if (same) {
    same.weight = Math.max(same.weight, weight);
    same.unsaid = same.unsaid && unsaid;
  } else items.push({ reason, weight, ...(unsaid ? { unsaid } : {}) });
}

/**
 * The side the number lies on when every like on the dimension is a step or
 * more away and all on the other side; null when one meets it or they flank it.
 */
function sideBeyond(
  likes: readonly TastePreference[],
  level: number,
): "up" | "down" | null {
  if (likes.length === 0) return null;
  if (likes.every((line) => level - line.level >= 1)) return "up";
  if (likes.every((line) => line.level - level >= 1)) return "down";
  return null;
}

/**
 * A bottle a step beyond what the reader liked on this many dimensions, all
 * the same way, is a bigger or a lighter drink than theirs: each step is
 * within reach alone, together they are not 딱 맞음.
 */
const BEYOND_TOGETHER = 2;

/** The reader's taste lines against the bottle's expected numbers. */
function weighTastes(
  bottle: FitBottle,
  mine: KindPreferences,
  ground: Ground,
) {
  const expected = expectedLevels(bottle);
  const places = placesOf(placedBottle(bottle));
  for (const [axis, place] of Object.entries(places)) {
    const lines = mine.tastes.filter((line) => line.axis === axis);
    const known = expected[axis as keyof typeof expected];
    if (lines.length === 0 || !known) continue;
    ground.compared++;
    const stored = known.level;
    const basis = BASIS_WEIGHT[known.of];
    const reason: Reason = {
      axis: axis as PlaceAxis,
      level: third(place.standing),
    };
    const likes = lines.filter((line) => line.side === "like");
    /** What the likes say for or against a bottle: less the commoner the liked value. */
    const telling = (line: TastePreference) =>
      line.weight * (1 - (line.share ?? 0));
    const liked = likes.reduce((sum, line) => sum + telling(line), 0);
    const plain = likes.reduce((sum, line) => sum + line.weight, 0);
    // Against a burden a like keeps its whole weight.
    const covered = likes.reduce(
      (sum, line) => sum + line.weight * cover(line, stored),
      0,
    );
    const coveredTelling = likes.reduce(
      (sum, line) => sum + telling(line) * cover(line, stored),
      0,
    );
    const trust = basis *
      (AXIS_TRUST[bottle.category ?? ""]?.[axis as PlaceAxis] ?? 1);
    const mindedLines = lines.filter((line) =>
      line.side === "burden" && minded(line, stored)
    );
    const against = mindedLines.reduce((sum, line) => sum + line.weight, 0);
    if (against - covered >= BURDEN) {
      // Named by the side the reader minded (too little or too much), not
      // by the bottle's third: a middling place is still "too little" to a
      // reader who found a stronger one lacking. A burden that named no side
      // keeps the bottle's third.
      const named = (reach: TastePreference["reach"]) =>
        mindedLines.filter((line) => line.reach === reach)
          .reduce((sum, line) => sum + line.weight, 0);
      ground.burdens.push({
        reason: {
          axis: axis as PlaceAxis,
          level: named("down") > against / 2
            ? "low"
            : named("up") >= against / 2
            ? "high"
            : reason.level,
        },
        weight: (against - covered) * trust,
      });
      continue;
    }
    // A like and a burden on the same place cancel; the dimension says nothing.
    if (against > 0) continue;
    const guessed = !isOwnLevel(known.of);
    if (covered > 0) {
      // The part of the reader's likes on this dimension that reach the
      // place, so a long history weighs no more than a short one; and
      // meeting on a value most of the kind shares is weak evidence.
      const reached = (coveredTelling / liked) * Math.min(1, liked);
      ground.matches.push({
        reason,
        weight: liked > 0 ? reached * (1 - place.share) * trust : 0,
        guessed,
      });
      const side = sideBeyond(likes, stored);
      if (side && !guessed && trust === 1) ground.beyond[side]++;
      continue;
    }
    // Outside everything the reader liked on this dimension. Liking what
    // most of the kind is says little, but a bottle far from it on a rare
    // value (a sweet red to a reader of dry ones) says much.
    const apart = Math.max(liked, Math.min(1, plain) * (1 - place.share));
    if (apart >= SETTLED) {
      ground.different.push({ reason, weight: apart * trust, guessed });
      const veryFar = likes.every((line) =>
        stepsOutside(line, stored) >= STARK_STEPS
      );
      if (veryFar && isOwnLevel(known.of) && trust === 1) ground.stark = true;
    }
  }
}

/**
 * The smoke of a peated malt, for a reader who has met no smoke: it is
 * noticed at trace amounts and divides drinkers. Not in a kind most of whose
 * bottles carry it.
 */
function isUnmetSmoke(
  bottle: FitBottle,
  met: ReadonlySet<AromaFamily>,
): boolean {
  const smoke = "effect_smoke";
  return smokyByCharacter(bottle) && !met.has(smoke) &&
    familiesCarried(bottle).has(smoke) &&
    familiesCarried(bottle, { byNose: true }).has(smoke) &&
    (shareOfFamily(smoke, bottle.style_key, bottle.category) ?? 0) <
      COMMON_FAMILY;
}

/** The reader's aroma lines against every family the bottle carries. */
function weighAromas(
  bottle: FitBottle,
  mine: KindPreferences,
  ground: Ground,
) {
  const carried = familiesCarried(bottle);
  const share = (family: AromaFamily) =>
    shareOfFamily(family, bottle.style_key, bottle.category) ?? 0;
  const familyWeight = (family: AromaFamily, side: "like" | "burden") =>
    mine.aromas.filter((line) => line.family === family && line.side === side)
      .reduce((sum, line) => sum + line.weight, 0);
  /** The reader named the family as liked; it was not only read off a bottle. */
  const named = (family: AromaFamily) =>
    mine.aromas.some((line) =>
      line.family === family && line.side === "like" && !line.implied
    );
  /** A bottle the reader wanted again carried the family: whatever they minded of it elsewhere, it did not spoil that one. */
  const enjoyedIn = (family: AromaFamily) =>
    Math.max(
      0,
      ...mine.bottles.filter((one) =>
        one.side === "like" && one.families.has(family)
      ).map((one) => one.weight),
    );
  // The bottle's aromas were held against the reader's aroma lines, met or not.
  if (mine.aromas.length > 0 && carried.size > 0) ground.compared++;
  for (const family of carried) {
    const reason = { family };
    const liked = familyWeight(family, "like");
    const minded = familyWeight(family, "burden");
    const spared = Math.max(liked, enjoyedIn(family));
    if (minded - spared >= BURDEN) {
      put(ground.burdens, reason, minded - spared);
    } else if (minded > 0 && liked === 0) {
      put(ground.light, reason, minded);
    } else if (liked > 0 && minded === 0) {
      put(
        ground.matches,
        reason,
        Math.min(1, liked) * (1 - share(family)),
        !named(family),
      );
    } else if (family === "effect_smoke" && isUnmetSmoke(bottle, mine.met)) {
      ground.stark = true;
      put(ground.different, reason, 1);
    }
  }
}

/** 피트 and 스파이시: the bottle carries the aroma or it does not; a bottle nothing is known of is left out. */
function weighPeatSpice(
  bottle: FitBottle,
  mine: KindPreferences,
  ground: Ground,
) {
  for (const tag of ["peat", "spice"] as const) {
    const lines = mine.peat_spice.filter((line) => line.tag === tag);
    const family = TAG_FAMILY[tag];
    const lacks = lacksFamily(bottle, family);
    if (lines.length === 0 || lacks === null) continue;
    const has = !lacks;
    ground.compared++;
    const weigh = (
      side: PeatSpicePreference["side"],
      wants: PeatSpicePreference["wants"],
    ) =>
      lines.filter((line) => line.side === side && line.wants === wants)
        .reduce((sum, line) => sum + line.weight, 0);
    const liked = weigh("like", has ? "present" : "absent");
    const other = weigh("like", has ? "absent" : "present");
    // A little of it liked (a 2) is not against a bottle that carries it,
    // unless it is a peated malt: a tag says the aroma is there, not how much.
    const apart = lines.filter((line) =>
      line.side === "like" && line.wants === "absent" &&
      (!line.little || (tag === "peat" && smokyByCharacter(bottle)))
    ).reduce((sum, line) => sum + line.weight, 0);
    const minded = has ? weigh("burden", "absent") : 0;
    const reason = has ? { family } : { family, absent: true as const };
    if (minded - liked >= BURDEN) {
      put(ground.burdens, reason, minded - liked);
    } else if (minded > 0) {
      // A like and a burden on the same aroma cancel.
      continue;
    } else if (liked > 0) {
      // As a dimension: the part of the likes that this bottle meets, and
      // less the more of the kind's bottles are the same.
      const share = shareOfFamily(family, bottle.style_key, bottle.category) ??
        0;
      const all = liked + other;
      put(
        ground.matches,
        reason,
        (liked / all) * Math.min(1, all) * (has ? 1 - share : share),
      );
    } else if (has && apart >= SETTLED) {
      // Only an aroma that is there counts against a bottle.
      put(ground.different, reason, Math.min(1, apart) * TAG_APART);
    }
  }
}

/** The facts the bottle shares with bottles the reader wanted again, or would not have again. */
function weighFacts(bottle: FitBottle, mine: KindPreferences, ground: Ground) {
  const facts = factsOf(bottle);
  if (facts.length === 0 || mine.bottles.length === 0) return;
  let shared = false;
  for (const fact of facts) {
    // Two bottles of the place or the cask say more than one.
    const taken = (side: "like" | "burden") =>
      mine.bottles.filter((one) =>
        one.side === side &&
        one.facts.some((own) => own.kind === fact.kind && own.key === fact.key)
      ).reduce((sum, one) => sum + one.weight, 0);
    const net = taken("like") - taken("burden");
    if (taken("like") > 0 || taken("burden") > 0) shared = true;
    const reason: Reason = { fact: fact.kind, name: fact.name };
    if (net > 0) put(ground.matches, reason, net * fact.weight);
    else if (net < 0) {
      const weight = -net * fact.weight * FACT_BURDEN;
      put(weight >= BURDEN ? ground.burdens : ground.light, reason, weight);
    }
  }
  if (shared) ground.compared++;
}

function aromasFor(tags: readonly string[], reasons: readonly Reason[]) {
  const families = reasons.flatMap((r) => "family" in r ? [r.family] : []);
  const own = tags.filter((tag) =>
    [...familiesOfBottle([tag])].some((family) => families.includes(family))
  );
  return [...own, ...tags.filter((tag) => !own.includes(tag))].slice(0, 3);
}

const total = (items: readonly Weighed[]) =>
  items.reduce((sum, item) => sum + item.weight, 0);

/**
 * The reasons shown: the three heaviest, one fact of each kind (the cask the
 * reader's bottles shared most, not every cask the bottle has).
 */
function heaviest(items: readonly Weighed[]): Reason[] {
  const kinds = new Set<string>();
  return items.filter((item) => !item.guessed && !item.unsaid)
    .sort((a, b) => b.weight - a.weight)
    .filter(({ reason }) => {
      if (!("fact" in reason)) return true;
      if (kinds.has(reason.fact)) return false;
      kinds.add(reason.fact);
      return true;
    })
    .slice(0, 3).map((item) => item.reason);
}

/**
 * The verdict for a bottle of a side the reader has no record of, read from
 * their records of the other sides: the bottle is only guessed at, held
 * against the recorded bottle it comes closest to (untried_side.ts).
 */
function guessFor(
  bottle: FitBottle,
  group: string,
  tags: readonly string[],
  lent: Borrowed,
): Verdict {
  const { held } = lent;
  const weighed = (ties: readonly Tie[]): Weighed[] =>
    ties.flatMap(({ reason, weight, unsaid }) =>
      reason ? [{ reason, weight, ...(unsaid ? { unsaid } : {}) }] : []
    );
  const alike = weighed(held.alike);
  const unlike = weighed(held.unlike);
  const burdens = lent.minded.filter((one) => !one.light);
  const light = lent.minded.filter((one) => one.light);
  // Where the recorded bottle stood on each taste the guess rests on.
  const liked: Partial<Record<PlaceAxis, "low" | "mid" | "high">> = {};
  const likedFrom: Partial<Record<PlaceAxis, string[]>> = {};
  for (const { reason, stood } of [...held.alike, ...held.unlike]) {
    if (!reason || !("axis" in reason) || stood === undefined) continue;
    liked[reason.axis] = third(stood);
    if (held.from) likedFrom[reason.axis] = [held.from];
  }
  const guess = (
    side: GuessSide,
    items: readonly Weighed[],
    others: readonly Weighed[] = [],
  ): Verdict => {
    // A guess names what it rests on, the reader's side beside the
    // bottle's. A taste that only lies near what the reader liked is not
    // a reason to name ("가벼운 편이라 가까워요" and "묵직한 편이라
    // 가까워요" would both be said to a reader who liked the middle); a
    // guess with nothing to name says its side's stand-in line.
    const nameable = (reason: Reason, as: GuessSide) =>
      "family" in reason ? !reason.absent : "axis" in reason &&
        (as === "burden" ||
          (as === "different"
            ? liked[reason.axis] !== undefined
            : liked[reason.axis] === reason.level));
    const reasons = heaviest(items).filter((reason) => nameable(reason, side));
    // What the side the guess did not take can also name (a difference
    // beside a plain guess, a likeness beside a different one).
    const other = heaviest(others).filter((reason) =>
      nameable(reason, side === "different" ? "plain" : "different")
    );
    return {
      // A guess wears the face of the verdict it leans to.
      badge: GUESS_BADGE[side],
      group,
      reasons,
      aromas: aromasFor(tags, reasons),
      guess: { from: lent.from, side, liked, likedFrom, other },
      closeness: held.closeness - total(light) -
        total(burdens) * MINDED_COUNTS,
    };
  };
  // As in a judgment, what the reader minded speaks unless what is alike
  // weighs more than twice as much.
  if (burdens.length > 0 && total(burdens) * MINDED_COUNTS >= held.weight) {
    return guess("burden", burdens);
  }
  // A strong character the reader has not met: the smoke of a peated
  // malt, the strength of a spirit strong for its kind, a making that
  // divides drinkers.
  const unmet: Weighed[] = [
    ...(isUnmetSmoke(bottle, lent.met)
      ? [{ reason: { family: "effect_smoke" as const }, weight: 1 }]
      : []),
    ...(lent.unmetStrength
      ? [{
        reason: { axis: "alcohol" as const, level: "high" as const },
        weight: 1,
      }]
      : []),
  ];
  if (unmet.length > 0 || isDivisive(bottle)) {
    return guess("different", [...unmet, ...unlike], alike);
  }
  if (held.side === "different") return guess("different", unlike, alike);
  // What the reader marked, even lightly, holds back 잘 맞을 것 같아요.
  const marked = lent.minded.length > 0;
  return guess(
    held.side === "near" && marked ? "plain" : held.side,
    alike,
    unlike,
  );
}

/**
 * Every bottle a reader with a record asks of is given a face: where the
 * records give no reason that can be worded, the bottle is still judged or
 * guessed at, on the side the weighing leans to, and its copy says so in a
 * stand-in line. Only a bottle with no data of its own, or a reader with no
 * record, is left unjudged.
 */
export function badgeForBottle(
  bottle: FitBottle,
  preferences: Preferences,
): Verdict {
  const group = kindGroup(
    bottle.style_key ?? bottle.region_entry,
    bottle.category,
  );
  const tags = tagsOf(bottle);
  const allTags = [...new Set([...tags.nose, ...tags.palate, ...tags.finish])];
  const unjudged = (why: NonNullable<Verdict["unjudged"]>): Verdict => ({
    badge: "no_info",
    unjudged: why,
    group: group?.name ?? null,
    reasons: [],
    aromas: [],
    closeness: 0,
  });
  // A kind's usual numbers alone say nothing of this bottle.
  const ownLevels = Object.values(expectedLevels(bottle)).some((known) =>
    known.of !== "kind"
  );
  if (
    !ownLevels && familiesCarried(bottle).size === 0 &&
    factsOf(bottle).length === 0
  ) {
    return unjudged("no_data");
  }
  if (!group) return unjudged("no_record");
  const recorded = preferences.get(group.key);
  const mine = recorded?.sides.has(group.side) ? recorded : undefined;
  if (!mine) {
    // A side of the group the reader has no record of is guessed at.
    const lent = borrowed(bottle, group, preferences);
    return lent
      ? guessFor(bottle, group.name, allTags, lent)
      : unjudged("no_record");
  }

  const ground: Ground = {
    burdens: [],
    matches: [],
    different: [],
    light: [],
    compared: 0,
    stark: false,
    beyond: { up: 0, down: 0 },
  };
  weighTastes(bottle, mine, ground);
  weighAromas(bottle, mine, ground);
  weighPeatSpice(bottle, mine, ground);
  weighFacts(bottle, mine, ground);
  const { burdens, matches, different, light } = ground;

  const counted = matches.filter((item) => item.weight >= COUNTED);
  // Aromas count once however many liked families the bottle carries, and
  // facts once however many it shares: a bottle is never a match on its
  // nose alone, nor on its label alone.
  const once = (has: (reason: Reason) => boolean) =>
    Math.max(
      0,
      ...matches.flatMap((item) => has(item.reason) ? [item.weight] : []),
    );
  const isFamily = (reason: Reason) => "family" in reason;
  const isFact = (reason: Reason) => "fact" in reason;
  const features = counted.filter((item) => "axis" in item.reason).length +
    (counted.some((item) => isFamily(item.reason)) ? 1 : 0) +
    (counted.some((item) => isFact(item.reason)) ? 1 : 0);
  const weight = total(matches.filter((item) => "axis" in item.reason)) +
    once(isFamily) + once(isFact);
  // The very bottle the reader said they want again, or would not have
  // again, is theirs to judge, however ordinary its numbers.
  const verySide = (side: "like" | "burden") =>
    mine.bottles.some((one) =>
      one.name === bottle.name && one.side === side && one.weight >= 1
    );
  // Wanted again, and the only bottle the reader has recorded in the group:
  // nothing else they drank says otherwise yet. Once other bottles are
  // recorded it is judged like any other, its own record among the rest.
  const onlyOneWantedAgain = verySide("like") &&
    mine.recorded.every((name) => name === bottle.name);
  // Taken before a burden that is outweighed joins the light minds.
  const closeness = weight - total(different) - total(light) -
    total(burdens) * MINDED_COUNTS +
    (onlyOneWantedAgain ? WANTED_AGAIN_FIRST : 0);
  const verdict = (badge: TasteFitBadge, items: Weighed[]): Verdict => {
    const reasons = heaviest(items);
    return {
      badge,
      group: group.name,
      reasons,
      aromas: aromasFor(allTags, reasons),
      closeness,
    };
  };

  if (onlyOneWantedAgain) return verdict("star", counted);
  // What the reader minded speaks unless what they liked of the bottle
  // weighs more than twice as much: a reader remembers what disappointed
  // them more surely than what merely pleased. Outweighed, it still holds
  // back 딱 맞음.
  if (
    verySide("burden") ||
    (burdens.length > 0 && total(burdens) * MINDED_COUNTS >= weight)
  ) {
    return verdict("caution", burdens);
  }
  light.push(...burdens);
  if (ground.compared === 0 && different.length === 0) {
    return verdict("neutral", []);
  }
  if (ground.stark || total(different) > total(matches)) {
    return verdict("unfamiliar", different);
  }
  if (
    weight >= MATCH && features >= 2 &&
    Math.max(ground.beyond.up, ground.beyond.down) < BEYOND_TOGETHER &&
    different.length === 0 && light.length === 0
  ) {
    return verdict("star", counted);
  }
  return verdict("neutral", counted);
}
