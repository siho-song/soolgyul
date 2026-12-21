/**
 * What a reader's records say they like and mind, kind by kind, for 나에게
 * 맞는 술 찾기: every record's answers read against the bottle it was said
 * about.
 *
 * - A gauge the catalog has a number for (단맛, 산미, 바디, 타닌, 탄산, 여운의
 *   길이) becomes one line at the drunk bottle's expected number
 *   (fit_bottle.ts), because that is the scale other bottles are read on; the
 *   reader's step stands in where only the maker or the kind says a number.
 * - A liked step is a preferred range of one step either side of it.
 * - A step marked 아쉬웠어요 closes a side by the step felt: 4–5 was too much
 *   (that number and higher), 1–2 too little (that number and lower), the
 *   middle only that number. When that side holds nearly the whole kind, it
 *   closes only what lies clearly beyond the drunk bottle.
 * - A like and a burden keep the weight of the record's 다시 마시고 싶은지: a
 *   like from a drink the reader would not have again counts half, a burden
 *   from one they would have again a little less. A like also keeps how
 *   common the drunk bottle's value is in its kind: nearly every red wine
 *   sits on sweetness 1, so enjoying one tells bottles apart by little. That
 *   lowers what the like says for or against another bottle, never what it
 *   weighs against a burden on the same value.
 * - 피트 and 스파이시 have no number in the catalog. They are kept as whether
 *   the reader wants the aroma in a bottle or not.
 * - Aromas are kept by family (what the aroma does, aroma_effects.ts),
 *   together with every family the reader has met in the kind, liked or not:
 *   a family never met is what the verdict calls unfamiliar.
 * - 다시 마시고 싶은지 also says how the reader took the bottle as a whole.
 *   Its facts (the place and grape of a wine, the distillery and cask of a
 *   whisky …) are kept with that, so a bottle that shares them is "like the
 *   one you wanted again" or "like the one you would not have again".
 *
 * Preferences carry the group of kinds they were drunk in (와인, 위스키, 탁주
 * …) and the sides of it the reader has a record of (a wine's colour); a
 * bottle is held against the preferences of its own group where its side is
 * among them, and is otherwise guessed at (untried_side.ts). For that guess
 * every bottle the reader did not turn down is kept whole, with what they
 * liked of it at the numbers read for the bottle itself.
 */
import { GAUGE_LEVEL_DIMENSION } from "../record_reading/facts/facts.ts";
import { kindOfStyle } from "../record_reading/facts/kind_of_style.ts";
import {
  type AromaFamily,
  familiesOfAroma,
  kindGroup,
  type Place,
  type PlaceAxis,
  type PlaceDimension,
  placeOfLevel,
} from "../record_reading/facts/kind_place.ts";
import {
  type Answers,
  answerWeight,
  type GaugeLine,
  type Revisit,
} from "../record_reading/answers.ts";
import {
  expectedLevels,
  type Fact,
  factsOf,
  familiesCarried,
  type FitBottle,
  isOwnLevel,
  placedBottle,
  smokyByCharacter,
} from "./fit_bottle.ts";

const kindOf = (bottle: FitBottle) =>
  kindOfStyle(bottle.style_key ?? bottle.region_entry);

/** What the preferences are read from: the answers of one record and its bottle. */
export type RecordForFit = {
  answers: Pick<Answers, "revisit" | "gauges" | "aromas">;
  bottle: FitBottle;
};

/** Which places an answer speaks for, seen from the drunk bottle's place. */
type Reach = "near" | "up" | "down";

/** A like or a burden on one taste (단맛, 바디 …), at the drunk bottle's place. */
export type TastePreference = {
  axis: PlaceAxis;
  side: "like" | "burden";
  reach: Reach;
  /**
   * The drunk bottle's expected number on the 1 to 5 scale, or the step felt
   * where only its kind says one. A like covers the numbers next to it, a
   * burden the side it named from it on.
   */
  level: number;
  /** What the answer weighs by the record's 다시 마시고 싶은지. */
  weight: number;
  /**
   * A like: the part of the kind's bottles that share the drunk bottle's
   * number. Enjoying what nearly every bottle of the kind has says little,
   * so a like tells bottles apart by this much less; against a burden on the
   * same number it keeps its whole weight.
   */
  share?: number;
  /** A burden's side holds most of the kind (kind-wide), so it cannot tell the kind's bottles apart at the drunk bottle's own place. */
  kindWide?: true;
  /**
   * A burden that named a side: the place among the drunk bottle's own kind,
   * 0 to 1, from which it speaks on that side. Where the drunk bottle's step
   * begins, or where it ends for a kind-wide burden. What carries a burden
   * to another kind (untried_side.ts).
   */
  mindedFrom?: number;
  /**
   * Where the drunk bottle's number lies among its own kind, 0 to 1, and the
   * kind it was: what carries a taste to another kind. `position` is the
   * middle of the kind's bottles that share the number; `standing` (that and
   * the number itself, kind_place.ts) is what its third is named by.
   */
  position?: number;
  standing?: number;
  kind?: string | null;
  /** Not answered, only read off a bottle the reader wanted again. */
  implied?: true;
  /** The kind (its group's name) a line carried to another kind was recorded in. */
  from?: string;
  /**
   * The same answer at the number read for the drunk bottle itself, where
   * that is another number than its style's: what a guess for another side
   * carries (fit_bottle.ts, expectedLevels).
   */
  asRead?: TastePreference;
};

/** A like or a burden on one aroma family. */
export type AromaPreference = {
  family: AromaFamily;
  side: "like" | "burden";
  weight: number;
  /** Not picked by the reader, only carried by a bottle they wanted again: it weighs and is never named. */
  implied?: true;
};

/**
 * A 피트 or 스파이시 gauge, held against whether a bottle carries the aroma at
 * all. A liked 4–5 wants it there and a liked 1–2 wants it away (a 2 at half
 * the weight, and only against a bottle peated by character); a 4–5 marked
 * 아쉬웠어요 wants it away as a burden. The middle step, and too little of it,
 * ask for nothing a tag can show.
 */
export type PeatSpicePreference = {
  tag: "peat" | "spice";
  wants: "present" | "absent";
  side: "like" | "burden";
  weight: number;
  /** A liked 2: a little of the aroma, which a tag saying it is there does not contradict. */
  little?: true;
};

/** How the reader took a whole bottle (다시 마시고 싶은지), with the facts it is known by and the aromas it carried. */
export type BottlePreference = {
  /** The bottle's name, so the very bottle is known when it is asked about. */
  name: string;
  /** The side of its group the bottle is of (kind_place.ts): a wine's colour. */
  groupSide: string;
  facts: readonly Fact[];
  families: ReadonlySet<AromaFamily>;
  side: "like" | "burden";
  weight: number;
};

/**
 * A recorded bottle the reader did not turn down: what a guess for a side
 * they have no record of holds a bottle against (untried_side.ts).
 */
export type DrunkBottle = {
  bottle: FitBottle;
  /** What the reader liked of it, each at the number read for the bottle itself. */
  likes: readonly TastePreference[];
  families: ReadonlySet<AromaFamily>;
  /** How the whole bottle was taken: 1 wanted again, 0.5 would accept again, 0 where that was not said. */
  taken: number;
  /**
   * The bottle's strength in ABV points, where the record leaves it standing:
   * the reader marked neither its 바디 nor its 자극 아쉬웠어요, the gauges a
   * record of a spirit speaks of its strength by. What another distilled
   * drink is held against.
   */
  strength?: number;
};

/** The preferences in one group of kinds. */
export type KindPreferences = {
  /** The group's name as the reader would say it: 위스키, 와인, 탁주. */
  name: string;
  tastes: TastePreference[];
  aromas: AromaPreference[];
  peat_spice: PeatSpicePreference[];
  bottles: BottlePreference[];
  /** The name of every bottle recorded in the group, once a record. */
  recorded: string[];
  /** Every aroma family the reader's bottles of this group carried or the reader named. */
  met: Set<AromaFamily>;
  /** The sides of the group the reader has a record of (kind_place.ts): a bottle of another is guessed at. */
  sides: Set<string>;
  /** The strongest bottle recorded in the group, liked or not, in ABV points; 0 where no record states one. */
  strongest: number;
  /** The recorded bottles a bottle of another side is held against. */
  drunk: DrunkBottle[];
};

/** The preferences of every group of kinds the reader has a record in, by the group's key. */
export type Preferences = Map<string, KindPreferences>;

/**
 * A burden whose side holds this much of the kind is about the kind itself
 * (nearly every red wine is dry, and one was too dry): it then speaks only
 * for bottles clearly beyond the drunk one, or every bottle of the kind would
 * read the same.
 */
export const KIND_WIDE = 0.8;

/**
 * What must be left of a burden, after the likes on the same place are taken
 * off, for it to speak (badge_for_bottle.ts, and untried_side.ts for a
 * guess).
 */
export const BURDEN = 0.4;

/**
 * The facts of a bottle the reader would not have again weigh this part of
 * a burden: the reader minded that bottle, and perhaps not what another
 * shares with it.
 */
export const FACT_BURDEN = 0.5;

/**
 * A burden on the side it named, seen from the drunk bottle's place. One
 * without a side speaks for that place alone, and makes no line where most of
 * the kind shares it.
 */
function burdenOn(
  axis: PlaceAxis,
  reach: Reach,
  level: number,
  place: Place,
  revisit: string,
): TastePreference | null {
  const held = reach === "up"
    ? 1 - (place.position - place.share / 2)
    : reach === "down"
    ? place.position + place.share / 2
    : place.share;
  if (reach === "near" && held >= KIND_WIDE) return null;
  const kindWide = held >= KIND_WIDE;
  const beyond = (reach === "up" ? 1 : -1) * (kindWide ? 1 : -1) *
    place.share / 2;
  return {
    axis,
    side: "burden",
    reach,
    level,
    weight: answerWeight(revisit, "burden"),
    ...(kindWide ? { kindWide: true as const } : {}),
    ...(reach === "near" ? {} : { mindedFrom: place.position + beyond }),
    position: place.position,
    standing: place.standing,
  };
}

/** The preference a gauge the catalog has a level for says; with `asRead`, at the number read for the bottle itself. */
function tastePreference(
  gauge: GaugeLine,
  bottle: FitBottle,
  revisit: string,
  asRead = false,
): TastePreference | null {
  const axis = GAUGE_LEVEL_DIMENSION[gauge.axis] as PlaceDimension | null;
  if (!axis) return null;
  // The bottle's expected number where its own or its style's is known, else the step felt.
  const expected = expectedLevels(bottle, { asRead })[axis];
  const own = expected && isOwnLevel(expected.of) ? expected.level : null;
  // An answer without a step says something only where the bottle's own number is known.
  if (own === null && gauge.stepless) return null;
  const level = own ?? gauge.level;
  const placed = placedBottle(bottle);
  const place = placeOfLevel(
    axis,
    placed.style_key,
    placed.category_key,
    level,
  );
  if (!place) return null;
  if (gauge.reaction === "liked") {
    return {
      axis,
      side: "like",
      reach: "near",
      level,
      weight: answerWeight(revisit, "liked"),
      share: place.share,
      position: place.position,
      standing: place.standing,
      kind: kindOf(bottle),
    };
  }
  const reach = gauge.level > 3 ? "up" : gauge.level < 3 ? "down" : "near";
  const burden = burdenOn(axis, reach, level, place, revisit);
  return burden ? { ...burden, kind: kindOf(bottle) } : null;
}

/** What a liked 2 on the 피트 or 스파이시 gauge weighs beside a liked 1. */
const LITTLE_OF_IT = 0.5;

function peatSpicePreference(
  gauge: GaugeLine,
  revisit: string,
): PeatSpicePreference | null {
  if ((gauge.axis !== "peat" && gauge.axis !== "spice") || gauge.level === 3) {
    return null;
  }
  const strong = gauge.level > 3;
  if (gauge.reaction === "liked") {
    return {
      tag: gauge.axis,
      wants: strong ? "present" : "absent",
      side: "like",
      // A liked 2 is a little of it, not none: it asks for the aroma away at
      // half the weight of a liked 1, and a bottle that merely carries it is
      // still within it.
      weight: answerWeight(revisit, "liked") *
        (gauge.level === 2 ? LITTLE_OF_IT : 1),
      ...(gauge.level === 2 ? { little: true as const } : {}),
    };
  }
  return strong
    ? {
      tag: gauge.axis,
      wants: "absent",
      side: "burden",
      weight: answerWeight(revisit, "burden"),
    }
    : null;
}

type Picked = {
  aroma: string;
  reaction: "liked" | "burden";
  /** Named by the 피트 gauge, not picked as an aroma. */
  byGauge?: true;
};
const byName = (a: Picked, b: Picked) =>
  a.aroma.localeCompare(b.aroma) ||
  // A liked answer before the minded one of the same aroma.
  b.reaction.localeCompare(a.reaction);

/**
 * The aromas a record names, each taken one way once. A 피트 gauge that says
 * there was some names the 피트 aroma.
 */
function aromasNamed(answers: RecordForFit["answers"]): Picked[] {
  const found: Picked[] = [];
  const has = (aroma: string, reaction: Picked["reaction"]) =>
    found.some((p) => p.aroma === aroma && p.reaction === reaction);
  for (const line of answers.aromas) {
    if (!has(line.aroma, line.reaction)) {
      found.push({ aroma: line.aroma, reaction: line.reaction });
    }
  }
  const peat = answers.gauges.find((gauge) => gauge.axis === "peat");
  if (peat && peat.side !== "none" && !has("peat", peat.reaction)) {
    found.push({ aroma: "peat", reaction: peat.reaction, byGauge: true });
  }
  return found.sort(byName);
}

/** How a whole bottle counts by 다시 마시고 싶은지; 잘 모르겠어요 says nothing of it. */
const BOTTLE_WEIGHT: Readonly<
  Partial<Record<Revisit, Pick<BottlePreference, "side" | "weight">>>
> = {
  want_again: { side: "like", weight: 1 },
  would_accept_again: { side: "like", weight: 0.5 },
  do_not_want_again: { side: "burden", weight: 1 },
};

/**
 * What a bottle wanted again says of a dimension its gauges left unsaid: the
 * reader liked it as it was, less surely than an answer.
 */
export const IMPLIED = 0.4;

/**
 * A like at the bottle's expected number on every dimension its gauges left
 * unsaid; with `asRead`, at the number read for the bottle itself.
 */
function impliedLikes(
  bottle: FitBottle,
  answers: RecordForFit["answers"],
  weight: number,
  asRead = false,
): TastePreference[] {
  const said = new Set<string | null>(
    answers.gauges.map((gauge) => GAUGE_LEVEL_DIMENSION[gauge.axis]),
  );
  const placed = placedBottle(bottle);
  const expected = expectedLevels(bottle, { asRead });
  const likes: TastePreference[] = [];
  for (const axis of Object.keys(expected) as PlaceDimension[]) {
    const known = expected[axis];
    if (said.has(axis) || !known || !isOwnLevel(known.of)) continue;
    const place = placeOfLevel(
      axis,
      placed.style_key,
      placed.category_key,
      known.level,
    );
    if (!place) continue;
    likes.push({
      axis,
      side: "like",
      reach: "near",
      level: known.level,
      weight: weight * IMPLIED,
      share: place.share,
      position: place.position,
      standing: place.standing,
      kind: kindOf(bottle),
      implied: true,
    });
  }
  return likes;
}

/** The gauges a record speaks of a bottle's strength by: how heavy it sits, and how hard it hits. */
const STRENGTH_GAUGES: ReadonlySet<string> = new Set(["body", "spice"]);

/** What the reader liked of a bottle, at the numbers read for the bottle itself. */
function likesAsRead(record: RecordForFit, whole: number): TastePreference[] {
  const { answers, bottle } = record;
  const answered = answers.gauges.flatMap((gauge) => {
    const line = tastePreference(gauge, bottle, answers.revisit, true);
    return line?.side === "like" ? [line] : [];
  });
  return whole > 0
    ? [...answered, ...impliedLikes(bottle, answers, whole, true)]
    : answered;
}

function readRecord(
  mine: KindPreferences,
  record: RecordForFit,
  groupSide: string,
) {
  const { answers, bottle } = record;
  mine.sides.add(groupSide);
  const families = familiesCarried(bottle);
  // A touch of smoke among a bottle's notes is not meeting a peated malt.
  for (const family of families) {
    if (family !== "effect_smoke" || smokyByCharacter(bottle)) {
      mine.met.add(family);
    }
  }
  mine.recorded.push(bottle.name);
  const strength = bottle.abv?.of === "bottle" ? bottle.abv.percent : null;
  if (strength !== null) mine.strongest = Math.max(mine.strongest, strength);
  const whole = BOTTLE_WEIGHT[answers.revisit as Revisit];
  if (whole) {
    mine.bottles.push({
      ...whole,
      name: bottle.name,
      groupSide,
      facts: factsOf(bottle),
      families,
    });
  }
  for (const gauge of answers.gauges) {
    const taste = tastePreference(gauge, bottle, answers.revisit);
    if (taste) {
      const read = tastePreference(gauge, bottle, answers.revisit, true);
      mine.tastes.push(
        read && read.level !== taste.level ? { ...taste, asRead: read } : taste,
      );
    }
    const peatSpice = peatSpicePreference(gauge, answers.revisit);
    if (peatSpice) mine.peat_spice.push(peatSpice);
  }
  if (whole?.side === "like") {
    mine.tastes.push(...impliedLikes(bottle, answers, whole.weight));
  }
  if (whole?.side !== "burden") {
    const taken = whole?.weight ?? 0;
    const strengthMinded = answers.gauges.some((gauge) =>
      STRENGTH_GAUGES.has(gauge.axis) && gauge.reaction !== "liked"
    );
    mine.drunk.push({
      bottle,
      likes: likesAsRead(record, taken),
      families,
      taken,
      ...(strength !== null && !strengthMinded ? { strength } : {}),
    });
  }
  // One family taken one way is one preference of a record, however many
  // of its aromas were picked.
  const taken = new Set<string>();
  for (const { aroma, reaction, byGauge } of aromasNamed(answers)) {
    for (const family of familiesOfAroma(aroma)) mine.met.add(family);
    // Named by the 피트 gauge alone: met, and kept as a peat preference above.
    if (byGauge) continue;
    for (const family of familiesOfAroma(aroma)) {
      if (taken.has(`${family}:${reaction}`)) continue;
      taken.add(`${family}:${reaction}`);
      mine.aromas.push({
        family,
        side: reaction === "liked" ? "like" : "burden",
        weight: answerWeight(answers.revisit, reaction),
      });
    }
  }
}

/** What the reader's records say, by the group of kinds each was drunk in. */
export function preferencesFromRecords(
  records: readonly RecordForFit[],
): Preferences {
  const preferences: Preferences = new Map();
  for (const record of records) {
    const { bottle } = record;
    const group = kindGroup(
      bottle.style_key ?? bottle.region_entry,
      bottle.category,
    );
    if (!group) continue;
    if (!preferences.has(group.key)) {
      preferences.set(group.key, {
        name: group.name,
        tastes: [],
        aromas: [],
        peat_spice: [],
        bottles: [],
        recorded: [],
        met: new Set(),
        sides: new Set(),
        strongest: 0,
        drunk: [],
      });
    }
    readRecord(preferences.get(group.key)!, record, group.side);
  }
  return preferences;
}
