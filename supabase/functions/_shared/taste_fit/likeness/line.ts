/**
 * The 딱 맞음 line of one liked bottle.
 *
 * A bottle very like a liked one (the `sure` score and up) is always 딱
 * 맞음. Below that, from the `from` score, it depends on how many bottles
 * lie as near: a liked bottle with few bottles like it (a 밀 버번, a heavily
 * peated malt) takes them all, while one with hundreds like it (an unpeated
 * malt of ordinary strength) takes only its nearest, a `room` share of the
 * group's bottles. So the line is the score of the liked bottle's
 * nearest-but-`room` reference bottle, kept between `from` and `sure`.
 *
 * Each liked bottle draws its own line, so recording one more bottle never
 * takes a 딱 맞음 away. Real reviewers' records (2026-12-13): the bottles
 * this leaves out, between the two scores and beyond the nearest share, were
 * liked no more than any bottle; those it keeps were.
 */
import type { GroupReader } from "./groups.ts";
import { likeness, type Sheet } from "./sheet.ts";

const LINES = new WeakMap<GroupReader, WeakMap<Sheet, number>>();

export function starLine(liked: Sheet, reader: GroupReader): number {
  let lines = LINES.get(reader);
  if (!lines) LINES.set(reader, lines = new WeakMap());
  const drawn = lines.get(liked);
  if (drawn !== undefined) return drawn;

  const { numbers } = reader;
  const { from, sure, room } = numbers.lines.star;
  const reference = reader.reference();
  const most = Math.ceil(room * reference.length);
  // The reference bottles that could be 딱 맞음 beside this one, by score.
  const near: number[] = [];
  for (const sheet of reference) {
    if (sheet.frame !== liked.frame) continue;
    if (
      !reader.dividing.every((item) => liked.items[item] && sheet.items[item])
    ) {
      continue;
    }
    const like = likeness(liked, sheet, numbers);
    if (like.score >= from && like.known >= numbers.minKnown) {
      near.push(like.score);
    }
  }
  let line = from;
  if (most > 0 && near.length >= most) {
    near.sort((a, b) => b - a);
    line = Math.min(sure, near[most - 1]);
  }
  lines.set(liked, line);
  return line;
}
