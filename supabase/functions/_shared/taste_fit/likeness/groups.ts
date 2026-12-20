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
import {
  SCOTCH_TYPE,
  SMOKE_CARRIED,
  whiskyNose,
  whiskySheet,
} from "./whisky_sheet.ts";

export type GroupReader = {
  numbers: GroupNumbers;
  /** The bottle's sheet; its maker's row is read from the dictionary unless handed in. */
  sheet: (bottle: SheetBottle, maker?: MakerFacts | null) => Sheet;
  /** The aroma families a bottle is surely of, read off its sheet, for holding it against a bottle of another group (untried_side.ts). */
  nose: (sheet: Sheet) => ReadonlySet<AromaFamily>;
  /**
   * The items that say what a bottle tastes of whatever its frame: a bottle
   * of a frame the member never drank is 잘 맞을 것 같아요 only where it is
   * alike a liked bottle on one of them. The same strength or age alone
   * says too little, and the dividing scales are asked on their own.
   */
  character: readonly string[];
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
  /**
   * A sheet scale a verdict's reasons can name as an aroma family (피트 is
   * 스모키 향): the bottle carries it from `carried`, and plainly lacks it
   * up to `absent`. Lacking it is a reason only in the frames of
   * `absentIn`, where it tells one bottle from another.
   */
  named: readonly {
    item: string;
    family: AromaFamily;
    carried: number;
    absent: number;
    absentIn: readonly string[];
  }[];
};

export const GROUP_READERS: Readonly<Record<string, GroupReader>> = {
  whisky: {
    numbers: WHISKY,
    sheet: whiskySheet,
    nose: whiskyNose,
    reference: referenceSheets(WHISKY_REFERENCE, whiskySheet),
    dividing: ["smoke"],
    character: ["cask", "families"],
    makers: ["producer", "distillery"],
    // 피트 1 (없음) to 5 on the smoke scale of 0 to 4.
    gauges: { peat: { item: "smoke", atStep: [0, 1, 2, 3, 4] } },
    families: { effect_smoke: { item: "smoke", from: 1.5 } },
    // Plainly smoky from a peated house's malt on; clean of smoke where the
    // house does not peat and no taster named any. No bourbon is peated, so
    // that is no reason there.
    named: [{
      item: "smoke",
      family: "effect_smoke",
      carried: SMOKE_CARRIED,
      absent: 0.3,
      absentIn: [SCOTCH_TYPE],
    }],
  },
};
