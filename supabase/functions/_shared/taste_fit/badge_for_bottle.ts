/**
 * Which badge a bottle gets next to what the reader has recorded.
 *
 * The bottle is held against the reader's preferences in its own group of
 * kinds (preferences_from_records.ts) on three kinds of ground, in this
 * order of weight:
 *
 * 1. the reader's own answers, taste by taste and aroma by aroma, held
 *    against what the bottle is expected to taste like (fit_bottle.ts);
 * 2. the facts it shares with bottles the reader wanted again or would not
 *    have again: the place and grape of a wine, the distillery and cask of a
 *    whisky, the brewery and grade of a sake, the brewery and what it is
 *    made from for a Korean drink;
 * 3. nothing else: a bottle that shares neither is not judged.
 *
 * The badges:
 *
 * - no record in the group: not judged, and the reader is told so;
 * - a number the reader called a burden, not outweighed by a like on the same
 *   number, or the facts of a bottle they would not have again: 아쉬움;
 * - a strong character the reader has never met in this group (the smoke of
 *   a peated malt: it is noticed at trace amounts, and "반기는 쪽과 밀어내는
 *   쪽이 갈려요", effect_smoke), a
 *   number two and a half steps or more from every one they liked, or far
 *   tastes that weigh more than what matches: 낯설 수 있음. This is a
 *   statement of difference, never of dislike;
 * - several things inside what the reader liked, weighing enough together,
 *   or the very bottle the reader said they want again: 딱 맞음. One match is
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
import type {
  KindPreferences,
  PeatSpicePreference,
  Preferences,
  TastePreference,
} from "./preferences_from_records.ts";
import { familiesOfBottle } from "../record_reading/facts/kind_place.ts";

export type { TasteFitBadge } from "../contract/api.g.ts";
import type { TasteFitBadge } from "../contract/api.g.ts";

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
  /** Why no badge is shown: the bottle has no data, the reader has no record of its kind, or the two share nothing. */
  unjudged?: "no_data" | "no_record" | "nothing_shared";
  /** The group of kinds the bottle belongs to, as the reader would say it. */
  group: string | null;
  /** What the verdict rests on, heaviest first, at most three. */
  reasons: readonly Reason[];
  /** Up to three of the bottle's aroma tags, those of a family in the reasons first. */
  aromas: readonly string[];
};

/** A liked gauge step covers this many steps either side in full, and nothing one step further. */
const STEP_RANGE = 1;
/** About three steps of the scale away: a difference that speaks whatever else matches. */
const STARK_STEPS = 2.5;
/** Likes on a dimension must weigh this much before a far place counts as different. */
const SETTLED = 0.3;
/** A burden left after the likes on the same place are taken off. */
const BURDEN = 0.4;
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
/**
 * The facts of a bottle the reader would not have again weigh this part of
 * a burden: the reader minded that bottle, and perhaps not what this one
 * shares with it.
 */
const FACT_BURDEN = 0.5;
/** How many times what the reader minded counts against what they liked of a bottle. */
const MINDED_COUNTS = 2;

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

const third = (position: number): "low" | "mid" | "high" =>
  position < 1 / 3 ? "low" : position > 2 / 3 ? "high" : "mid";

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

/** A weighed reason; a number only guessed from the maker or the kind weighs but is never shown. */
type Weighed = { reason: Reason; weight: number; guessed?: boolean };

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
function put(items: Weighed[], reason: Reason, weight: number) {
  const same = items.find(({ reason: other }) =>
    ("family" in other && "family" in reason &&
      other.family === reason.family && other.absent === reason.absent) ||
    ("fact" in other && "fact" in reason && other.fact === reason.fact &&
      other.name === reason.name)
  );
  if (same) same.weight = Math.max(same.weight, weight);
  else items.push({ reason, weight });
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
function weighTastes(bottle: FitBottle, mine: KindPreferences, ground: Ground) {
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
      ground.matches.push({
        reason,
        weight: liked > 0
          ? (coveredTelling / liked) * Math.min(1, liked) * (1 - place.share) *
            trust
          : 0,
        guessed,
      });
      const side = sideBeyond(likes, stored);
      if (side && !guessed && trust === 1) ground.beyond[side]++;
      continue;
    }
    // Outside everything the reader liked on this dimension. Liking what
    // most of the kind is says little, but a bottle far from it on a rare
    // value (a sweet red to a reader of dry ones) says much.
    const plain = likes.reduce((sum, line) => sum + line.weight, 0);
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

/** The reader's aroma lines against every family the bottle carries. */
function weighAromas(bottle: FitBottle, mine: KindPreferences, ground: Ground) {
  const carried = familiesCarried(bottle);
  const carriedByNose = familiesCarried(bottle, { byNose: true });
  const share = (family: AromaFamily) =>
    shareOfFamily(family, bottle.style_key, bottle.category) ?? 0;
  const familyWeight = (family: AromaFamily, side: "like" | "burden") =>
    mine.aromas.filter((line) => line.family === family && line.side === side)
      .reduce((sum, line) => sum + line.weight, 0);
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
      put(ground.matches, reason, Math.min(1, liked) * (1 - share(family)));
    } else if (
      family === "effect_smoke" && smokyByCharacter(bottle) &&
      carriedByNose.has(family) && !mine.met.has(family) &&
      share(family) < COMMON_FAMILY
    ) {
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
    } else if (has && other >= SETTLED) {
      // Only an aroma that is there counts against a bottle.
      put(ground.different, reason, Math.min(1, other) * TAG_APART);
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
  const mine = group ? preferences.get(group.key) : undefined;
  if (!group || !mine) return unjudged("no_record");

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

  // Shown: the three heaviest, one fact of each kind (the cask the reader's
  // bottles shared most, not every cask the bottle has).
  const heaviest = (items: Weighed[]) => {
    const kinds = new Set<string>();
    return items.filter((item) => !item.guessed)
      .sort((a, b) => b.weight - a.weight)
      .filter(({ reason }) => {
        if (!("fact" in reason)) return true;
        if (kinds.has(reason.fact)) return false;
        kinds.add(reason.fact);
        return true;
      })
      .slice(0, 3).map((item) => item.reason);
  };
  const total = (items: Weighed[]) =>
    items.reduce((sum, item) => sum + item.weight, 0);
  const verdict = (badge: TasteFitBadge, items: Weighed[]): Verdict => {
    const reasons = heaviest(items);
    return {
      badge,
      group: group.name,
      reasons,
      aromas: aromasFor(allTags, reasons),
    };
  };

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
  const wantedAgain = verySide("like");

  // What the reader minded speaks unless what they liked of the bottle
  // weighs more than twice as much: a reader remembers what disappointed
  // them more surely than what merely pleased. Outweighed, it still holds
  // back 딱 맞음.
  if (
    !wantedAgain &&
    (verySide("burden") ||
      (burdens.length > 0 && total(burdens) * MINDED_COUNTS >= weight))
  ) {
    return verdict("caution", burdens);
  }
  light.push(...burdens);
  if (ground.compared === 0 && different.length === 0) {
    return unjudged("nothing_shared");
  }
  if (ground.stark || total(different) > total(matches)) {
    return verdict("unfamiliar", different);
  }
  if (
    (wantedAgain ||
      (weight >= MATCH && features >= 2 &&
        Math.max(ground.beyond.up, ground.beyond.down) < BEYOND_TOGETHER)) &&
    different.length === 0 && light.length === 0
  ) {
    return verdict("star", counted);
  }
  return verdict("neutral", counted);
}
