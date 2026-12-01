// Where the lines a phone read off a photo sit, and which of them belong
// together: one bottle's label, or one entry of a menu or a cart.
import { compareNum, dartSort } from "./dart.ts";

/**
 * One line the device read off a photo, with where it sits: fractions of the
 * photo's width and height, measured from its top left corner, and how sure
 * the reader was of the text, 0 to 1.
 */
export type ReadLine = {
  text: string;
  left: number;
  top: number;
  width: number;
  height: number;
  confidence: number;
};

const right = (line: ReadLine) => line.left + line.width;
const bottom = (line: ReadLine) => line.top + line.height;

const most = (values: number[]) => values.reduce((a, b) => Math.max(a, b));
const least = (values: number[]) => values.reduce((a, b) => Math.min(a, b));

/**
 * Lines that belong together in the photo: one bottle's label, or one entry
 * of a menu or a cart. [listEntry] is one line of a list, which names a drink
 * by itself; a label's lines name one drink together.
 */
export class LabelGroup {
  constructor(
    /** In reading order, top first. */
    readonly lines: ReadLine[],
    readonly listEntry = false,
  ) {}

  get top() {
    return least(this.lines.map((line) => line.top));
  }
  get left() {
    return least(this.lines.map((line) => line.left));
  }
  get right() {
    return most(this.lines.map(right));
  }
  get bottom() {
    return most(this.lines.map(bottom));
  }

  /** How far the group's middle is from the middle of the photo. */
  get offCentre() {
    const across = (this.left + this.right) / 2 - 0.5;
    const down = (this.top + this.bottom) / 2 - 0.5;
    return Math.sqrt(across * across + down * down);
  }

  /**
   * Where a label prints its name: the lines in its largest letters (at
   * least half as tall as its tallest), then those with the next largest
   * added, for a label whose largest print is an emblem or was misread.
   */
  get nameTiers(): ReadLine[][] {
    const atLeastHalf = (tallest: number) =>
      this.lines.filter((line) => 2 * line.height >= tallest);
    const tallest = most(this.lines.map((line) => line.height));
    const first = atLeastHalf(tallest);
    const rest = this.lines.filter((line) => !first.includes(line));
    if (rest.length === 0) return [first];
    return [first, atLeastHalf(most(rest.map((line) => line.height)))];
  }

  /** The label's lines, largest letters first: a label prints the name larger than anything else on it. */
  get largestFirst(): ReadLine[] {
    return dartSort([...this.lines], (a, b) => compareNum(b.height, a.height));
  }
}

/**
 * Two reads of the same place (a second scan in another language) are one
 * line: the surer read stays, and both stay when they are as sure as each
 * other and differ ("MONDAM", "MONDAVI"), since either may be the name.
 */
export function withoutRepeats(lines: readonly ReadLine[]): ReadLine[] {
  let kept: ReadLine[] = [];
  for (const line of lines) {
    if (line.text.trim() === "" || line.width <= 0 || line.height <= 0) {
      continue;
    }
    const rivals = kept.filter((other) => samePlace(other, line));
    if (
      rivals.some((other) =>
        other.confidence > line.confidence || other.text === line.text
      )
    ) {
      continue;
    }
    kept = kept.filter((other) =>
      !(rivals.includes(other) && other.confidence < line.confidence)
    );
    kept.push(line);
  }
  return kept;
}

function samePlace(a: ReadLine, b: ReadLine): boolean {
  const across = Math.min(right(a), right(b)) - Math.max(a.left, b.left);
  const down = Math.min(bottom(a), bottom(b)) - Math.max(a.top, b.top);
  if (across <= 0 || down <= 0) return false;
  const smaller = Math.min(a.width * a.height, b.width * b.height);
  return across * down > 0.5 * smaller;
}

/**
 * A list needs this many lines starting at one left edge, that many of them
 * in letters of one size, running across the page; a label centres its
 * lines, prints each in a size of its own and is no wider than its bottle.
 */
const LIST_ALIGNED = 5;
const SAME_EDGE = 0.03;
const SAME_SIZE = 1.3;
const LIST_WIDTH = 0.25;

/**
 * How far below a line the next line of its label can be, in heights of the
 * taller of the two: a label leaves room under its name.
 */
const LABEL_REACH = 4;

/**
 * Splits what was read into the labels and list entries of the photo, in
 * reading order.
 *
 * Lines stacked closely over each other, or side by side on one row, are one
 * block. A block whose lines start at one left edge is a list, and each of
 * its lines is an entry; any other block is one label.
 */
export function groupLines(read: readonly ReadLine[]): LabelGroup[] {
  const lines = withoutRepeats(read);
  const parent = lines.map((_, i) => i);
  const root = (start: number) => {
    let i = start;
    while (parent[i] !== i) {
      parent[i] = parent[parent[i]];
      i = parent[i];
    }
    return i;
  };
  for (let i = 0; i < lines.length; i++) {
    for (let j = i + 1; j < lines.length; j++) {
      if (together(lines[i], lines[j])) parent[root(i)] = root(j);
    }
  }
  const byRoot = new Map<number, ReadLine[]>();
  for (let i = 0; i < lines.length; i++) {
    const key = root(i);
    const block = byRoot.get(key);
    if (block) block.push(lines[i]);
    else byRoot.set(key, [lines[i]]);
  }
  const blocks = joinedDownward([...byRoot.values()]);
  let groups: LabelGroup[] = [];
  for (const block of blocks) {
    dartSort(block, readingOrder);
    if (isList(block)) {
      groups.push(...block.map((line) => new LabelGroup([line], true)));
    } else {
      groups.push(new LabelGroup(block));
    }
  }
  if (oneBottle(groups)) {
    return [
      new LabelGroup(
        dartSort(groups.flatMap((group) => group.lines), readingOrder),
      ),
    ];
  }
  groups = dartSort(groups, (a, b) => {
    const down = compareNum(a.top, b.top);
    return down !== 0 ? down : compareNum(a.left, b.left);
  });
  return groups;
}

/**
 * A bottle stands upright, so its neck band, label and back strip are over
 * one another: when every block lies within the width of the widest, the
 * photo shows one bottle and they are all its label.
 */
function oneBottle(groups: LabelGroup[]): boolean {
  if (groups.length < 2 || groups.some((group) => group.listEntry)) {
    return false;
  }
  const widest = groups.reduce((a, b) =>
    b.right - b.left > a.right - a.left ? b : a
  );
  return groups.every((group) => {
    const shared = Math.min(group.right, widest.right) -
      Math.max(group.left, widest.left);
    return shared >= 0.5 * (group.right - group.left);
  });
}

/**
 * A label's small print can sit further under its name than two small lines
 * reach: a block right under another, within the reach of the upper block's
 * tallest line, is the same label.
 */
function joinedDownward(blocks: ReadLine[][]): ReadLine[][] {
  const joined = [...blocks];
  let changed = true;
  while (changed) {
    changed = false;
    for (let i = 0; i < joined.length && !changed; i++) {
      for (let j = 0; j < joined.length && !changed; j++) {
        if (i === j || !under(joined[i], joined[j])) continue;
        joined[i].push(...joined[j]);
        joined.splice(j, 1);
        changed = true;
      }
    }
  }
  return joined;
}

function under(upper: ReadLine[], lower: ReadLine[]): boolean {
  const gap = least(lower.map((line) => line.top)) -
    most(upper.map(bottom));
  if (gap < 0 || gap > LABEL_REACH * most(upper.map((line) => line.height))) {
    return false;
  }
  const left = Math.max(
    least(upper.map((line) => line.left)),
    least(lower.map((line) => line.left)),
  );
  const rightEdge = Math.min(most(upper.map(right)), most(lower.map(right)));
  const narrower = Math.min(
    most(upper.map(right)) - least(upper.map((line) => line.left)),
    most(lower.map(right)) - least(lower.map((line) => line.left)),
  );
  return rightEdge - left >= 0.5 * narrower;
}

function readingOrder(a: ReadLine, b: ReadLine): number {
  const down = compareNum(a.top, b.top);
  return down !== 0 ? down : compareNum(a.left, b.left);
}

/**
 * Whether two lines are parts of one block: one over the other with their
 * widths overlapping and within [LABEL_REACH] of each other, or side by side
 * on one row a letter or two apart.
 */
function together(a: ReadLine, b: ReadLine): boolean {
  const taller = Math.max(a.height, b.height);
  const across = Math.min(right(a), right(b)) - Math.max(a.left, b.left);
  const down = Math.min(bottom(a), bottom(b)) - Math.max(a.top, b.top);
  if (across >= 0.3 * Math.min(a.width, b.width)) {
    return -down <= LABEL_REACH * taller;
  }
  if (down >= 0.5 * Math.min(a.height, b.height)) {
    return -across <= 0.5 * taller;
  }
  return false;
}

function isList(block: ReadLine[]): boolean {
  for (const line of block) {
    const sharing = block.filter((other) =>
      Math.abs(other.left - line.left) <= SAME_EDGE
    );
    if (
      sharing.length < LIST_ALIGNED || 2 * sharing.length < block.length
    ) {
      continue;
    }
    const heights = dartSort(sharing.map((other) => other.height), compareNum);
    let sameSize = 0;
    for (let from = 0, to = 0; to < heights.length; to++) {
      while (heights[to] > SAME_SIZE * heights[from]) from++;
      sameSize = Math.max(sameSize, to - from + 1);
    }
    if (sameSize < LIST_ALIGNED) continue;
    const widths = dartSort(sharing.map((other) => other.width), compareNum);
    if (widths[Math.trunc(widths.length / 2)] < LIST_WIDTH) continue;
    const spread = (of: (line: ReadLine) => number) =>
      most(sharing.map(of)) - least(sharing.map(of));
    // Lines of different lengths from one edge end at different places;
    // centred lines share their middle instead.
    if (
      spread((other) => other.left + other.width / 2) >
        spread((other) => other.left)
    ) {
      return true;
    }
  }
  return false;
}
