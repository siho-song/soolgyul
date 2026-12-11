/**
 * A still wine's sweetness as a reason, told from the bottle's own traits
 * (facts/wine_sweetness.ts): the tannin and acidity that stand high among
 * its kind and pull it dry, the ripe and sweet aromas, soft tannin, low
 * acidity or full body that make a dry wine feel sweet, and a mark that
 * stands high among its kind although the bare number is small.
 *
 * A trait is not named against what the reader set on its own gauge: a
 * tannin they found low is not what made the wine dry for them. Nor is a
 * trait or an aroma the reader put on the other side of the card: an acidity
 * they liked low is not what made the sweetness they minded.
 */
import {
  drierCauses,
  raisedBy,
  type SweeterCause,
  type WineSweetness,
} from "../../record_reading/facts/wine_sweetness.ts";
import type { RecordReading } from "../../record_reading/read_record.ts";
import type { Section } from "../selection/selection.ts";
import { scentPhrase, short } from "./words.ts";
import { type Feel } from "./reason_feel.ts";
import { sweetFruit, sweetScent } from "./reason_glass.ts";

/** A sentence names two aromas at most. */
const MAX_AROMAS = 2;

const DRIER: Readonly<
  Record<string, readonly [trait: string, by: string, left: string]>
> = {
  tannin: ["타닌이 많은", "떫은 조임에 단맛이 뒤로 밀려나", "떫은맛만"],
  "tannin+acidity": [
    "타닌이 많고 산미도 높은",
    "떫은 조임과 산미에 단맛이 눌려",
    "떫은맛과 새콤함만",
  ],
  acidity: ["산미가 높은", "새콤한 산미에 단맛이 눌려", "새콤함만"],
};

const SOFT: Readonly<Record<string, string>> = {
  soft_tannin: "타닌이 순한",
  low_acidity: "산미가 낮은",
  "soft_tannin+low_acidity": "타닌이 순하고 산미도 낮은",
};

/** The gauge whose answer a trait must not stand against, and the side that would. */
const AGAINST: Readonly<Record<string, readonly [axis: string, side: string]>> =
  {
    tannin: ["tannin", "low"],
    acidity: ["acidity", "low"],
    soft_tannin: ["tannin", "high"],
    low_acidity: ["acidity", "high"],
    body: ["body", "low"],
  };

export type WineSweetnessTold = {
  /** The sentence, without its period. */
  body: string;
};

/**
 * The sentence for a sweetness answer of a still wine, or null where the
 * bottle's traits say nothing of it: the answer is then told as it was felt.
 */
export function tellWineSweetness(
  /** The step the reader set, 1 to 5. */
  level: number,
  section: Section,
  feel: Feel,
  kind: string,
  wine: WineSweetness,
  /** The bottle's own sweetness mark, read for it. */
  mark: number | null,
  answers: RecordReading["answers"],
): WineSweetnessTold | null {
  const felt = (cause: string) => {
    const [axis, side] = AGAINST[cause] ?? [];
    return !answers.gauges.some((a) =>
      a.axis === axis &&
      ((a.side === "none" ? "low" : a.side) === side || a.reaction !== section)
    );
  };
  const drink = `이 ${kind}{은} 같은 종류 가운데`;

  // 더 있었으면: what stands high among the kind is what makes it dry.
  if (level < 3 && section === "burden") {
    const drier = DRIER[drierCauses(wine).filter(felt).join("+")];
    return drier
      ? {
        // … 눌려 술이 메마르고 심심하게 called a drink of sharp acid dull.
        body: `${drink}서도 ${drier[0]} 편이라서, ${drier[1]} ${
          drier[2]
        } 도드라지고 부드러움이 부족해 아쉽게 느껴져요`,
      }
      : null;
  }
  if (level <= 3) return null;

  // A mark of 2 or 3 that stands high among the kind is said so, never
  // "적은" as the bare number would read.
  if (wine.stored === "high") {
    return mark !== null && mark <= 3
      ? { body: `${drink}서는 단맛이 있는 편이라서, ${feel.long}` }
      : null;
  }

  // A dry wine that felt sweet: the aromas with whatever is soft beside
  // them, else what is soft, else a full body.
  // An aroma the dictionary has no name for cannot be said.
  const named = wine.sweetAromas.filter((key) =>
    short(key) !== key && (sweetScent(key) || sweetFruit(key)) &&
    !answers.aromas.some((a) => a.aroma === key && a.reaction !== section)
  );
  const causes: SweeterCause[] = raisedBy(wine).filter((c) =>
    felt(c) && (c !== "aroma" || named.length > 0)
  );
  if (!causes.length) return null;
  const liked = section === "liked";
  const aromas = named.slice(0, MAX_AROMAS).map((key) =>
    `**${scentPhrase(short(key))}**`
  )
    .join("{과} ");
  const soft =
    SOFT[causes.filter((c) => c !== "aroma" && c !== "body").join("+")];
  if (causes.includes("aroma")) {
    return {
      body: soft
        // 달콤한 향이 단맛처럼 느껴지고 그 단맛을 누르는 맛도 적어 단맛이 … said
        // 단맛 four times (the returned review, 2026-11-24).
        ? `이 ${kind}{은} ${aromas}{을} 지닌 데다 같은 종류 가운데 ${soft} 편이라서, ${
          liked
            ? "단맛이 또렷하게 드러나요"
            : "단맛이 다른 맛을 누르고 혼자 앞으로 나서요"
        }`
        : `이 ${kind}{은} ${aromas}{을} 지니고 있어서, 그 달콤한 내음이 단맛과 하나로 묶여 실제보다 ${
          liked ? "더" : "훨씬"
        } 달게 느껴져요`,
    };
  }
  if (soft) {
    return {
      body: `${drink} ${soft} 편이라서, 단맛이 눌리지 않고 ${
        liked ? "또렷하게 드러나요" : "혼자 앞으로 나서요"
      }`,
    };
  }
  return {
    body:
      `${drink} 묵직한 편이라서, 입안을 둥글게 채우는 무게감이 단맛처럼 느껴져요`,
  };
}
