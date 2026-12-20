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
 *
 * For a bottle of a frame the member never drank the line is drawn the same
 * way among the bottles of that frame, held across frames (sheet.ts): the
 * score of the liked bottle's nearest-but-`room` bottle of that frame, with
 * no score that is always enough, since what every bottle of the frame
 * shares with the liked one lifts them all alike.
 */
import type { GroupReader } from "./groups.ts";
import { likeness, likenessAcross, type Sheet } from "./sheet.ts";

/** A liked bottle's line over the bottles of one frame, and the items most of that frame is alike it on. */
type Drawn = { line: number; common: ReadonlySet<string> };

const LINES = new WeakMap<GroupReader, WeakMap<Sheet, Map<string, Drawn>>>();

/** The line a bottle of [frame] must be over beside the liked bottle: its own frame, or one the member never drank. */
export function starLine(
  liked: Sheet,
  reader: GroupReader,
  frame = liked.frame,
): number {
  return drawn(liked, reader, frame).line;
}

/**
 * The items more than half of [frame]'s bottles are alike the liked bottle
 * on (no smoke, to a member of unpeated malts asking of a bourbon): being
 * alike on them tells no bottle of that frame from another.
 */
export function commonAcross(
  liked: Sheet,
  reader: GroupReader,
  frame: string,
): ReadonlySet<string> {
  return drawn(liked, reader, frame).common;
}

function drawn(liked: Sheet, reader: GroupReader, frame: string): Drawn {
  let lines = LINES.get(reader);
  if (!lines) LINES.set(reader, lines = new WeakMap());
  let ofLiked = lines.get(liked);
  if (!ofLiked) lines.set(liked, ofLiked = new Map());
  const kept = ofLiked.get(frame);
  if (kept !== undefined) return kept;
  const hold = frame === liked.frame ? likeness : likenessAcross;
  const alikeOn = new Map<string, number>();

  const { numbers } = reader;
  const { from, sure, room } = numbers.lines.star;
  const reference = reader.reference();
  const across = frame !== liked.frame;
  let asked = 0;
  // The reference bottles that could be 딱 맞음 beside this one, by score.
  const near: number[] = [];
  for (const sheet of reference) {
    if (sheet.frame !== frame) continue;
    if (
      !reader.dividing.every((item) => liked.items[item] && sheet.items[item])
    ) {
      continue;
    }
    asked++;
    const like = hold(liked, sheet, numbers);
    for (const part of like.parts) {
      if (part.closeness >= numbers.said.alike) {
        alikeOn.set(part.item, (alikeOn.get(part.item) ?? 0) + 1);
      }
    }
    if (like.score >= from && like.known >= numbers.minKnown) {
      near.push(like.score);
    }
  }
  // Across frames the room is a share of the asked frame's bottles, and no
  // score is sure: what every bottle of that frame shares with the liked one
  // (no smoke, new oak) lifts them all alike.
  const most = Math.ceil(room * (across ? asked : reference.length));
  let line = from;
  if (most > 0 && near.length >= most) {
    near.sort((a, b) => b - a);
    line = across ? near[most - 1] : Math.min(sure, near[most - 1]);
  }
  const made = {
    line,
    common: new Set(
      [...alikeOn].flatMap(([item, count]) => count * 2 > asked ? [item] : []),
    ),
  };
  ofLiked.set(frame, made);
  return made;
}
