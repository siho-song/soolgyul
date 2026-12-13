/**
 * The groups of kinds the likeness verdict judges, each with how a bottle of
 * it is written (its sheet), its numbers, and which of a member's answers a
 * sheet item can answer. A group not listed here is still judged the older
 * way (badge_for_bottle.ts).
 */
import type { GaugeAxis } from "../../record_reading/facts/facts.ts";
import type { AromaFamily } from "../../record_reading/facts/kind_place.ts";
import { type GroupNumbers, WHISKY } from "./numbers.ts";
import { referenceSheets, WHISKY_REFERENCE } from "./reference.ts";
import type { MakerFacts, Sheet, SheetBottle } from "./sheet.ts";
import { whiskySheet } from "./whisky_sheet.ts";

export type GroupReader = {
  numbers: GroupNumbers;
  /** The bottle's sheet; its maker's row is read from the dictionary unless handed in. */
  sheet: (bottle: SheetBottle, maker?: MakerFacts | null) => Sheet;
  /** The group's reference bottles as sheets, which a liked bottle's 딱 맞음 line is drawn against (line.ts). */
  reference: () => readonly Sheet[];
  /** The dividing scales: the range a member has tried on each is kept, and a bottle outside it is 낯선. */
  dividing: readonly string[];
  /**
   * The items that name who made the bottle. Another maker is the usual
   * case, so they bring two bottles closer and never tell that a bottle
   * lies far from what the member has drunk.
   */
  makers: readonly string[];
  /**
   * A gauge of the record that a sheet scale answers, with the place a step
   * stands for where the recorded bottle states none.
   */
  gauges: Readonly<
    Partial<Record<GaugeAxis, { item: string; atStep: readonly number[] }>>
  >;
  /** An aroma family marked 아쉬웠어요 that a sheet scale answers: from this place on, a bottle carries it. */
  families: Readonly<
    Partial<Record<AromaFamily, { item: string; from: number }>>
  >;
};

export const GROUP_READERS: Readonly<Record<string, GroupReader>> = {
  whisky: {
    numbers: WHISKY,
    sheet: whiskySheet,
    reference: referenceSheets(WHISKY_REFERENCE, whiskySheet),
    dividing: ["smoke"],
    makers: ["producer", "distillery"],
    // 피트 1 (없음) to 5 on the smoke scale of 0 to 4.
    gauges: { peat: { item: "smoke", atStep: [0, 1, 2, 3, 4] } },
    families: { effect_smoke: { item: "smoke", from: 1.5 } },
  },
};
