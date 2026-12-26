/**
 * 취향이 바뀐 순간: the records after which the nickname read otherwise,
 * found by reading the 주종's records again from the first. Nothing is
 * stored: a record deleted or answered again changes them as it changes the
 * taste itself.
 *
 * A nickname that came with one record and was gone with the next is no
 * change of taste but one odd bottle, and is left out. The two words of a
 * nickname in the other order are the same nickname.
 */
import type { GaugeAxis } from "../../record_reading/facts/facts.ts";
import {
  type KindTasteNow,
  type Lean,
  tasteAfter,
  type TasteRecord,
} from "./kind_taste.ts";
import { tasteWord } from "./words.ts";

export type TasteChange = {
  /** The record it began with, by its place among the 주종's. */
  at: number;
  /** The taste as it last read before the next change. */
  taste: KindTasteNow;
  /** What differs from the taste before it: 더 묵직해요. */
  changes: string[];
};

type Run = { at: number; records: number; taste: KindTasteNow };

const says = (taste: KindTasteNow, { topic, side }: Lean) =>
  taste.said.some((lean) => lean.topic === topic && lean.side === side);

const sameNickname = (a: KindTasteNow, b: KindTasteNow) =>
  a.style.name === b.style.name && a.said.length === b.said.length &&
  a.said.every((lean) => says(b, lean));

/** The changes of a 주종's [records] (oldest first), oldest first; the last is the taste now. */
export function tasteChanges(records: readonly TasteRecord[]): TasteChange[] {
  const runs: Run[] = [];
  let taste: KindTasteNow | null = null;
  records.forEach((_, index) => {
    taste = tasteAfter(records, index + 1, taste);
    if (!taste) return;
    const last = runs.at(-1);
    if (last && sameNickname(last.taste, taste)) {
      last.taste = taste;
      last.records++;
      return;
    }
    const before = runs.at(-2);
    if (last?.records === 1 && before && sameNickname(before.taste, taste)) {
      runs.pop();
      before.taste = taste;
      before.records += 2;
      return;
    }
    runs.push({ at: index, records: 1, taste });
  });
  return runs.map(({ at, taste }, index) => ({
    at,
    taste,
    changes: index === 0 ? [] : changesOf(runs[index - 1].taste, taste),
  }));
}

/** A gauge moved where its liked middle did by this many steps. */
const MOVED = 0.4;
const MOST_CHANGES = 2;

/** 더 묵직해요: the words the nickname took on, then the gauges it does not speak of that moved. */
function changesOf(before: KindTasteNow, now: KindTasteNow): string[] {
  const moved = [...now.middles].flatMap(([axis, middle]) => {
    const was = before.middles.get(axis);
    return was === undefined ? [] : [{ axis, by: middle - was }];
  });
  const wentOtherWay = ({ topic, side }: Lean) =>
    moved.some(({ axis, by }) =>
      axis === topic && (side === "high" ? by < 0 : by > 0)
    );
  const taken = now.said.filter((lean) =>
    !says(before, lean) && !wentOtherWay(lean)
  );
  const others = moved.filter(({ axis, by }) =>
    Math.abs(by) >= MOVED && !now.said.some((lean) => lean.topic === axis)
  ).sort((a, b) => Math.abs(b.by) - Math.abs(a.by));
  return [
    ...taken.map((lean) => lean.word.more),
    ...others.flatMap(({ axis, by }) =>
      tasteWord(axis, by > 0 ? "high" : "low", now.category, now.group)?.more ??
        []
    ),
  ].slice(0, MOST_CHANGES);
}
