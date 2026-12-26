/**
 * What a member's records of one 주종 say of their taste (취향은 주종마다
 * "나랑 닮은 술"로 보여 준다). Only their answers and the catalog's facts are
 * read:
 *
 *   style       the style of the bottles they took best, by 다시 마시고 싶은지
 *   words       the two tastes their liked answers lean to most
 *   gauges      where on each gauge they said 좋았어요, and where 아쉬웠어요
 *   aromas      the aromas they liked, most often first
 *
 * Bottles of unlike kinds are not mixed: someone who likes dry reds and ice
 * wine likes no wine in between. The 주종's groups of kinds (kind_place.ts:
 * 와인, 스파클링, 탁주, 약주 …) stand apart, and the one liked most speaks.
 *
 * A later record says more of what the member likes now than an old one, so
 * a record weighs half once [HALF_AFTER] newer ones of the 주종 stand on it.
 *
 * What nearly every bottle of a kind has says little of who drinks it: most
 * wines are dry and most whiskies end long. A step is therefore read from
 * between the gauge's middle and where the kind's bottles stand.
 */
import { type Answers, GAUGE_SCALE } from "../../record_reading/answers.ts";
import type { BottleFacts } from "../../record_reading/bottle.ts";
import { senseChoiceByKey } from "../../record_reading/dictionary/aromas.ts";
import {
  GAUGE_LEVEL_DIMENSION,
  type GaugeAxis,
} from "../../record_reading/facts/facts.ts";
import {
  type AromaFamily,
  familiesOfAroma,
  kindGroup,
  PLACE_DIMENSIONS,
  type PlaceDimension,
  usualLevel,
} from "../../record_reading/facts/kind_place.ts";
import { gaugeSheet } from "../../record_reading/record/questionnaire.ts";
import type { TasteAroma, TasteRange } from "../../contract/api.g.ts";
import { styleOf, type TasteStyle } from "./styles.ts";
import {
  EVEN,
  type Side,
  type TasteTopic,
  type TasteWord,
  tasteWord,
  TOPICS,
} from "./words.ts";

/** One gauge answer as a taste reads it. */
type Felt = {
  axis: GaugeAxis;
  step: number;
  /** How far the step is from what the kind's bottles usually are; below 0 for less. */
  away: number;
  liked: boolean;
  weight: number;
};

/** One record, read once for every taste it is counted in. */
export type TasteRecord = {
  category: string;
  /** Its group of kinds; a bottle of none is of its 주종. */
  group: string;
  bottle: BottleFacts;
  style: TasteStyle;
  /** How well the bottle was taken, 0 (would not have it again) to 1. */
  taken: number;
  felt: readonly Felt[];
  aromas: Answers["aromas"];
};

/** How well a whole bottle was taken, by 다시 마시고 싶은지. */
const TAKEN: Readonly<Record<Answers["revisit"], number>> = {
  want_again: 1,
  would_accept_again: 0.6,
  unknown: 0.4,
  do_not_want_again: 0,
};

/** The gauge's middle; a gauge that starts at none says something from its second step on. */
const middleOf = (axis: GaugeAxis) => GAUGE_SCALE[axis] === "from_none" ? 2 : 3;

/** How far from its middle a gauge is read, on the way to where the kind's bottles stand. */
const TOWARDS_USUAL = 0.75;

function centreOf(axis: GaugeAxis, bottle: BottleFacts): number {
  const dimension = GAUGE_LEVEL_DIMENSION[axis];
  const usual = PLACE_DIMENSIONS.includes(dimension as PlaceDimension)
    ? usualLevel(
      dimension as PlaceDimension,
      bottle.style_key ?? bottle.region_entry,
      bottle.category,
    )
    : null;
  const middle = middleOf(axis);
  return usual === null ? middle : middle + (usual - middle) * TOWARDS_USUAL;
}

/** The catalog's own level of the bottle on a gauge, or null without one. */
function stepOnBottle(axis: GaugeAxis, bottle: BottleFacts): number | null {
  const dimension = GAUGE_LEVEL_DIMENSION[axis];
  const level = dimension ? bottle.levels[dimension] : undefined;
  return level?.of === "bottle" ? level.level : null;
}

/** What a bottle they would have again says where no gauge was answered. */
const UNSAID_WEIGHT = 0.5;

function feltOf(answers: Answers, bottle: BottleFacts): Felt[] {
  const felt = (
    axis: GaugeAxis,
    step: number | null,
    liked: boolean,
    weight: number,
  ): Felt[] =>
    step === null ? [] : [{
      axis,
      step,
      away: step - centreOf(axis, bottle),
      liked,
      weight,
    }];
  if (answers.gauges.length > 0) {
    // The first questionnaire asked no step: the bottle's own is taken.
    return answers.gauges.flatMap((line) =>
      felt(
        line.axis,
        line.stepless ? stepOnBottle(line.axis, bottle) : line.level,
        line.reaction === "liked",
        line.weight,
      )
    );
  }
  if (TAKEN[answers.revisit] < TAKEN.would_accept_again) return [];
  return sheetOf(bottle).flatMap(({ axis }) =>
    felt(axis, stepOnBottle(axis, bottle), true, UNSAID_WEIGHT)
  );
}

/** The record as the taste counts it; null for a bottle of no known 주종. */
export function tasteRecord(
  answers: Answers,
  bottle: BottleFacts,
): TasteRecord | null {
  if (!bottle.category) return null;
  const group = kindGroup(
    bottle.style_key ?? bottle.region_entry,
    bottle.category,
  );
  return {
    category: bottle.category,
    group: group?.key ?? bottle.category,
    bottle,
    style: styleOf(bottle),
    taken: TAKEN[answers.revisit],
    felt: feltOf(answers, bottle),
    aromas: answers.aromas,
  };
}

/** A record weighs half once this many newer ones of its 주종 stand on it. */
const HALF_AFTER = 15;
/** Records further back weigh next to nothing and are not read. */
const LOOKS_BACK = 90;

const FRAGRANT: ReadonlySet<AromaFamily> = new Set<AromaFamily>([
  "effect_ripe_fruit",
  "effect_sour_fruit",
  "effect_fresh_fruit",
  "effect_floral",
]);
const SAVOURY: ReadonlySet<AromaFamily> = new Set<AromaFamily>([
  "effect_grain_nut",
]);

/** The gauges 내 술 취향 draws: those of the kind's sheet, but no 끝맛, and no 탄산 of a wine (ADR). */
function sheetOf(bottle: BottleFacts) {
  const { palate, finish } = gaugeSheet(bottle.category, bottle.style_key);
  return [...palate, ...finish].filter(({ axis }) =>
    axis !== "finish_character" &&
    !(bottle.category === "wine" && axis === "sparkling")
  );
}

/** One taste the liked answers lean to. */
export type Lean = {
  topic: TasteTopic;
  side: Side;
  word: TasteWord;
  score: number;
  /** How far from the middle of the gauge the liked answers are, on average. */
  off: number;
};

/** The taste of the records counted. */
export type KindTasteNow = {
  category: string;
  /** Its group of kinds. */
  group: string;
  style: TasteStyle;
  /** 달콤하고 묵직한. */
  words: string;
  /** What the words say, in their order; empty for 균형 잡힌. */
  said: readonly Lean[];
  /** The liked middle of each gauge, for telling two tastes apart. */
  middles: ReadonlyMap<GaugeAxis, number>;
  /** 꽤 달콤하고, 오래 남는 맛. */
  headline: string;
  gauges: () => TasteRange[];
  aromas: () => TasteAroma[];
};

type Weighed = { record: TasteRecord; weight: number };

/**
 * What a nickname already says stays until something else is this much
 * clearer: two styles liked as well would otherwise take turns with every
 * record.
 */
const STAYS = 1.25;

/** The key with the largest sum, the later of two as large; null where none is above 0. */
function heaviest(
  weighed: readonly Weighed[],
  keyOf: (record: TasteRecord) => string,
  said: string | undefined,
): string | null {
  const sums = new Map<string, number>();
  for (const { record, weight } of weighed) {
    const key = keyOf(record);
    const sum = (sums.get(key) ?? 0) + weight * record.taken;
    // Put in again, so that of two as large the later stays last.
    sums.delete(key);
    sums.set(key, sum);
  }
  let best: string | null = null;
  let most = 0;
  for (const [key, sum] of sums) {
    const counts = key === said ? sum * STAYS : sum;
    if (counts > 0 && counts >= most) [best, most] = [key, counts];
  }
  return best;
}

/** From this far off the middle, on average, a taste leans; from [QUITE] it is 꽤 so. */
const LEANS = 0.3;
const QUITE = 1.2;

/** The tastes the liked answers lean to, the clearest first. */
function leansOf(
  weighed: readonly Weighed[],
  shown: ReadonlySet<GaugeAxis>,
  middles: ReadonlyMap<GaugeAxis, number>,
  said: readonly Lean[],
): Lean[] {
  const pull = new Map<TasteTopic, { sum: number; weight: number }>();
  const add = (topic: TasteTopic, away: number, weight: number) => {
    const at = pull.get(topic) ?? { sum: 0, weight: 0 };
    pull.set(topic, {
      sum: at.sum + away * weight,
      weight: at.weight + weight,
    });
  };
  for (const { record, weight } of weighed) {
    for (const { axis, away, liked, weight: said } of record.felt) {
      if (liked && shown.has(axis)) add(axis, away, weight * said);
    }
    // However many flowers and fruits one record names, it is one fragrant drink.
    const liked = record.aromas.filter((line) => line.reaction === "liked");
    if (liked.length === 0) continue;
    const families = liked.flatMap((line) => familiesOfAroma(line.aroma));
    const smells = (of: ReadonlySet<AromaFamily>) =>
      families.some((family) => of.has(family)) ? 1 : 0;
    add("fragrant", smells(FRAGRANT), weight * liked[0].weight);
    add("savoury", smells(SAVOURY), weight * liked[0].weight);
  }
  const { category, group } = weighed[0].record;
  return TOPICS.flatMap((topic): Lean[] => {
    const at = pull.get(topic);
    if (!at) return [];
    const away = at.sum / at.weight;
    const side: Side = away > 0 ? "high" : "low";
    const middle = middles.get(topic as GaugeAxis);
    // A gauge's word has to be true of where its band is drawn as well.
    const off = middle === undefined
      ? away
      : middle - middleOf(topic as GaugeAxis);
    const word = tasteWord(topic, side, category, group);
    if (!word || Math.abs(away) < LEANS || off * away <= 0) return [];
    const stays = said.some((lean) =>
      lean.topic === topic && lean.side === side
    );
    return [{
      topic,
      side,
      word,
      score: Math.abs(at.sum) * (stays ? STAYS : 1),
      off: Math.abs(off),
    }];
  }).sort((a, b) => b.score - a.score);
}

/**
 * The two clearest tastes as a nickname says them. How a drink ends is said
 * only where the mouth has not two of its own: the headline says it anyway.
 */
function saidOf(leans: readonly Lean[]): Lean[] {
  const ends = (lean: Lean) => lean.topic === "finish_length";
  return [...leans.filter((lean) => !ends(lean)), ...leans.filter(ends)]
    .slice(0, 2);
}

/** 달콤하고 묵직한. */
function wordsOf([first, second]: readonly Lean[]): string {
  if (!first) return EVEN.nickname;
  return second ? `${first.word.join} ${second.word.end}` : first.word.end;
}

/** 꽤 달콤하고, 오래 남는 맛: the first word, then how it ends, or what the nickname left unsaid. */
function headlineOf(
  [first, second]: readonly Lean[],
  leans: readonly Lean[],
): string {
  if (!first) return EVEN.headline;
  const quite = first.word.very && first.off >= QUITE ? "꽤 " : "";
  const unsaid = leans.filter((lean) => lean !== first && lean !== second);
  const then = unsaid.find((lean) => lean.topic === "finish_length") ??
    unsaid[0] ?? second;
  return then
    ? `${quite}${first.word.join}, ${then.word.phrase} 맛`
    : `${quite}${first.word.end} 맛`;
}

/** The part of the liked answers a band holds; what lies outside it is the odd one. */
const BAND_HOLDS = 0.8;

/** The narrowest run of steps that holds most of what was liked; of two as narrow the fuller, then the higher. */
function bandOf(steps: readonly number[]): { from: number; to: number } | null {
  const all = steps.reduce((sum, weight) => sum + weight, 0);
  if (all <= 0) return null;
  for (let width = 1; width <= steps.length; width++) {
    let best: { from: number; to: number; held: number } | null = null;
    for (let from = 0; from + width <= steps.length; from++) {
      const held = steps.slice(from, from + width).reduce((s, w) => s + w, 0);
      if (held < all * BAND_HOLDS - 1e-9) continue;
      if (!best || held >= best.held - 1e-9) {
        best = { from: from + 1, to: from + width, held };
      }
    }
    if (best) return { from: best.from, to: best.to };
  }
  return null;
}

const FIVE_STEPS = 5;

function gaugesOf(
  weighed: readonly Weighed[],
  sheet: ReturnType<typeof sheetOf>,
): TasteRange[] {
  return sheet.flatMap((gauge): TasteRange[] => {
    const liked = new Array<number>(FIVE_STEPS).fill(0);
    const minded = new Array<number>(FIVE_STEPS).fill(0);
    for (const { record, weight } of weighed) {
      for (const felt of record.felt) {
        if (felt.axis !== gauge.axis) continue;
        (felt.liked ? liked : minded)[felt.step - 1] += weight * felt.weight;
      }
    }
    const band = bandOf(liked);
    const outside = minded.flatMap((weight, index) =>
      weight > liked[index] &&
        !(band && index + 1 >= band.from && index + 1 <= band.to)
        ? [index + 1]
        : []
    );
    if (!band && outside.length === 0) return [];
    return [{
      axis: gauge.axis,
      label: gauge.label,
      ends: gauge.ends ? [gauge.ends[0], gauge.ends[1]] : null,
      liked: band,
      minded: outside,
    }];
  });
}

/** The most aromas a taste names. */
const MOST_AROMAS = 5;

function aromasOf(weighed: readonly Weighed[]): TasteAroma[] {
  const liked = new Map<string, number>();
  for (const { record, weight } of weighed) {
    for (const line of record.aromas) {
      const said = weight * line.weight * (line.reaction === "liked" ? 1 : -1);
      const sum = (liked.get(line.aroma) ?? 0) + said;
      // Put in again, so that of two as liked the later comes first below.
      liked.delete(line.aroma);
      liked.set(line.aroma, sum);
    }
  }
  return [...liked].reverse().filter(([, sum]) => sum > 0)
    .sort((a, b) => b[1] - a[1])
    .flatMap(([key]) => {
      const choice = senseChoiceByKey(key);
      return choice ? [{ key, label: choice.label }] : [];
    }).slice(0, MOST_AROMAS);
}

/**
 * The taste the first [count] of a 주종's [records] (oldest first) say, after
 * [before], the taste the ones before the last said; null while none of them
 * was taken well.
 */
export function tasteAfter(
  records: readonly TasteRecord[],
  count: number,
  before: KindTasteNow | null,
): KindTasteNow | null {
  const from = Math.max(0, count - LOOKS_BACK);
  const all = records.slice(from, count).map((record, index): Weighed => ({
    record,
    weight: 0.5 ** ((count - 1 - from - index) / HALF_AFTER),
  }));
  const group = heaviest(all, (record) => record.group, before?.group);
  if (group === null) return null;
  const weighed = all.filter(({ record }) => record.group === group);
  const name = heaviest(
    weighed,
    (record) => record.style.name,
    before?.style.name,
  )!;
  // The newest liked bottle of the style says it in full: one nickname may
  // stand for two casks.
  const { bottle, style } =
    weighed.findLast(({ record }) =>
      record.style.name === name && record.taken > 0
    )!.record;
  const sheet = sheetOf(bottle);
  const shown = new Set(sheet.map((gauge) => gauge.axis));
  const middles = middlesOf(weighed, shown);
  const leans = leansOf(weighed, shown, middles, before?.said ?? []);
  const said = saidOf(leans);
  return {
    category: bottle.category!,
    group,
    style,
    words: wordsOf(said),
    said,
    middles,
    headline: headlineOf(said, leans),
    gauges: () => gaugesOf(weighed, sheet),
    aromas: () => aromasOf(weighed),
  };
}

function middlesOf(
  weighed: readonly Weighed[],
  shown: ReadonlySet<GaugeAxis>,
): Map<GaugeAxis, number> {
  const sums = new Map<GaugeAxis, { sum: number; weight: number }>();
  for (const { record, weight } of weighed) {
    for (const { axis, step, liked, weight: said } of record.felt) {
      if (!liked || !shown.has(axis)) continue;
      const at = sums.get(axis) ?? { sum: 0, weight: 0 };
      sums.set(axis, {
        sum: at.sum + step * weight * said,
        weight: at.weight + weight * said,
      });
    }
  }
  return new Map(
    [...sums].map(([axis, { sum, weight }]) => [axis, sum / weight]),
  );
}
