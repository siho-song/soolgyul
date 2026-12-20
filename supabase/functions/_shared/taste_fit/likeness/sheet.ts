/**
 * A bottle's sheet, and how like two sheets are.
 *
 * A sheet says what kind of bottle this is in a few coarse items, each
 * written from facts (how it was made, what from, how strong, by whom) and
 * each with how sure it is. A value nothing states is left out: a cask
 * nobody wrote down is unknown, not absent. A group's reader may lend such
 * an item the value of the bottles most like it, at the least trust
 * (whisky_sheet.ts, the cask).
 *
 * Two sheets of one group are held against each other item by item. Each
 * item both bottles state gives a closeness from 0 to 1; the score is their
 * mean, weighed by the item's weight and by how sure the less sure of the
 * two values is. An item only one bottle states is left out of the mean: it
 * counts neither for nor against. A dividing item far apart then caps the
 * score, and two frames are never close.
 */
import type { ProducerNode } from "../../record_reading/dictionary/dictionary.ts";
import type { FitBottle } from "../fit_bottle.ts";
import type { GroupNumbers } from "./numbers.ts";

/**
 * The facts of a bottle a sheet is read from: a bottle of the fit check, or
 * a row of the group's reference bottles (reference.ts).
 */
export type SheetBottle =
  & Pick<
    FitBottle,
    | "name"
    | "style_key"
    | "region_key"
    | "ingredients"
    | "processes"
    | "producer"
    | "producer_key"
    | "age_years"
    | "abv"
  >
  & { tags: readonly { key: string }[] };

/** What a sheet reads of the bottle's maker: its house style of peat and casks, and whether it only bottles. */
export type MakerFacts = Pick<ProducerNode, "peat" | "bottler" | "house_casks">;

/** A place on a scale (연기 향 0–4, 도수, 연수). */
export type ScaleItem = { scale: number; sure: number };
/** One or more of a few values (the casks a whisky aged in). */
export type SetItem = { set: readonly string[]; sure: number };
/** One name (the maker, the kind). */
export type NameItem = { name: string; sure: number };
export type Item = ScaleItem | SetItem | NameItem;

export type Sheet = {
  /** The bottles a drinker never mistakes for one another inside a group: 스카치식 and 미국식 whisky. */
  frame: string;
  /** The items a bottle of this frame is written by, whether or not this bottle states them. */
  asked: readonly string[];
  /** The items this bottle states. */
  items: Readonly<Record<string, Item>>;
};

export type Part = {
  item: string;
  /** 0 to 1: how close the two bottles are on the item. */
  closeness: number;
  /** How sure the less sure of the two values is. */
  sure: number;
  weight: number;
};

export type Likeness = {
  /** 0 to 1. */
  score: number;
  /** The part of all the items' weight that both bottles state. */
  known: number;
  /** The items compared, heaviest first. */
  parts: readonly Part[];
  /** The dividing items that capped the score, `frame` among them. */
  capped: readonly string[];
};

const isScale = (item: Item): item is ScaleItem => "scale" in item;
const isSet = (item: Item): item is SetItem => "set" in item;

/** How close two values of a set or a name are: the same 1, a listed pair its number, else 0. */
function nearness(
  near: GroupNumbers["items"][string]["near"],
  a: string,
  b: string,
): number {
  return a === b ? 1 : near?.[a]?.[b] ?? 0;
}

/** Each value of one set against its nearest in the other, both ways, averaged. */
function setCloseness(
  near: GroupNumbers["items"][string]["near"],
  a: readonly string[],
  b: readonly string[],
): number {
  const best = (value: string, others: readonly string[]) =>
    Math.max(0, ...others.map((other) => nearness(near, value, other)));
  const side = (from: readonly string[], to: readonly string[]) =>
    from.reduce((sum, value) => sum + best(value, to), 0) / from.length;
  return (side(a, b) + side(b, a)) / 2;
}

/** How close two bottles are on one item, or null where they cannot be compared. */
function closenessOf(
  numbers: GroupNumbers["items"][string],
  a: Item,
  b: Item,
): number | null {
  if (isScale(a) && isScale(b)) {
    return Math.exp(-Math.abs(a.scale - b.scale) / (numbers.fade ?? 1));
  }
  if (isSet(a) && isSet(b)) {
    if (a.set.length === 0 || b.set.length === 0) return null;
    return setCloseness(numbers.near, a.set, b.set);
  }
  if ("name" in a && "name" in b) return nearness(numbers.near, a.name, b.name);
  return null;
}

/**
 * How like bottle [b] of another frame is to bottle [a], on what both frames
 * are written by: the cap of another frame is lifted, and an item only one
 * frame states is left out of what could be known. The guess of a frame the
 * member never drank reads this (verdict.ts).
 */
export function likenessAcross(
  a: Sheet,
  b: Sheet,
  numbers: GroupNumbers,
  weights: Readonly<Record<string, number>> = {},
): Likeness {
  const like = likeness(a, b, { ...numbers, frameCap: 1 }, weights);
  const weighed = like.parts.reduce((sum, p) => sum + p.weight * p.sure, 0);
  const all = a.asked
    .filter((item) => b.asked.includes(item))
    .reduce(
      (sum, item) => sum + (weights[item] ?? numbers.items[item].weight),
      0,
    );
  return { ...like, known: all > 0 ? weighed / all : 0 };
}

/**
 * How like bottle [b] is to bottle [a]. [weights] replaces the shared
 * weights of some items (a member's own, member_taste.ts).
 */
export function likeness(
  a: Sheet,
  b: Sheet,
  numbers: GroupNumbers,
  weights: Readonly<Record<string, number>> = {},
): Likeness {
  const weightOf = (item: string) =>
    weights[item] ?? numbers.items[item].weight;
  const parts: Part[] = [];
  for (const [item, itemNumbers] of Object.entries(numbers.items)) {
    const one = a.items[item];
    const other = b.items[item];
    if (!one || !other) continue;
    const closeness = closenessOf(itemNumbers, one, other);
    if (closeness === null) continue;
    parts.push({
      item,
      closeness,
      sure: Math.min(one.sure, other.sure),
      weight: weightOf(item),
    });
  }
  const weighed = parts.reduce((sum, p) => sum + p.weight * p.sure, 0);
  const met = parts.reduce(
    (sum, p) => sum + p.weight * p.sure * p.closeness,
    0,
  );
  // What could be known: every item a bottle of the liked bottle's frame is
  // written by, so an item neither bottle states is missed all the same.
  const all = a.asked.reduce((sum, item) => sum + weightOf(item), 0);
  let score = weighed > 0 ? met / weighed : 0;
  const capped: string[] = [];
  if (a.frame !== b.frame) {
    score = Math.min(score, numbers.frameCap);
    capped.push("frame");
  }
  for (const { item, apart, cap } of numbers.caps) {
    const one = a.items[item];
    const other = b.items[item];
    if (
      one && other && isScale(one) && isScale(other) &&
      Math.abs(one.scale - other.scale) >= apart
    ) {
      score = Math.min(score, cap);
      capped.push(item);
    }
  }
  return {
    score,
    known: all > 0 ? weighed / all : 0,
    parts: parts.sort((x, y) => y.weight * y.sure - x.weight * x.sure),
    capped,
  };
}
