/**
 * A bottle of a side the reader has no record of, read from their records of
 * the other sides.
 *
 * A side is what a record speaks for directly (kind_place.ts): a group of
 * kinds, and inside 와인 one colour. Whatever the two sides are (a red and a
 * white, a takju and a yakju, a wine and a whisky) the guess is made one
 * way, bottle by bottle, and only what is carried differs:
 *
 * - A taste is carried by where the drunk bottle stood among its own kind,
 *   never by its number (a red heavy for a red speaks for a sake heavy for a
 *   sake), at the number read for that bottle itself, and only on a gauge
 *   the asked bottle's kind is recorded by too: a white has no tannin to
 *   speak of, and nine whiskies in ten sit on one step of acidity.
 *   · Sweetness is not carried to or from a distilled drink: no sugar is
 *     left after distilling, so its stored number is another thing.
 *   · Body is not carried between two wines. Drinkers of sweeter and of
 *     sharper reds drank sweeter and sharper whites, about half as surely as
 *     inside one colour; of heavier reds, not heavier whites once strength
 *     or price was held equal. The other wines borrow that result.
 *   · The length of the finish is never carried: seven to nine in ten of
 *     the bottles that have one sit on the same step, in every kind.
 *   Between a red and a white this is what was measured; between every
 *   other pair nothing was, and the tastes carried are those both kinds are
 *   read on and spread over.
 * - An aroma family the reader picked is carried as it is. The oak of a red
 *   they wanted again also speaks for a white (drinkers of oaked reds scored
 *   oaked whites higher, as much as inside one colour; a white's says
 *   nothing of reds): it weighs and is never named, since the reader did not
 *   name it.
 * - Of a bottle's facts only its maker is carried: the same house crossed
 *   between a red and a white as surely as inside one colour. A grape or a
 *   place stays on its own side.
 * - 피트 and 스파이시 gauges stay in their own kind.
 *
 * Everything carried weighs BORROWED of what it weighs at home, and the
 * likes on one taste or one aroma weigh together never more than one
 * answered like carries (badge_for_bottle.ts): at home a second bottle
 * makes a like whole, but bottles of another side that sat at their kind's
 * commonest step say no more of this side for being many. For the same
 * reason a guess is 잘 맞을 것 같아요 only on matches heavy enough to count.
 *
 * A guess answers 낯설 것 같아요 only for a character strong enough to
 * divide drinkers that the reader has not met ([isDivisive], and the smoke
 * of a peated malt in badge_for_bottle.ts). A bottle merely unlike the
 * recorded ones is not that: it is a plain guess, which says what differs.
 */
import { catalogLevelOf } from "../record_reading/facts/facts.ts";
import { kindOfStyle } from "../record_reading/facts/kind_of_style.ts";
import {
  type AromaFamily,
  type KindGroup,
  type PlaceAxis,
  type PlaceDimension,
  placeOfLevel,
} from "../record_reading/facts/kind_place.ts";
import { gaugeSheet } from "../record_reading/record/questionnaire.ts";
import { type FitBottle, placedBottle } from "./fit_bottle.ts";
import {
  type AromaPreference,
  type BottlePreference,
  IMPLIED,
  type KindPreferences,
  type Preferences,
  type TastePreference,
} from "./preferences_from_records.ts";

/** What a record of another side weighs for a bottle of a side the reader has none of. */
export const BORROWED = 0.5;

/** The groups that are wines, by their keys (kind_place.ts). */
const WINES: ReadonlySet<string> = new Set([
  "wine",
  "sweet_wine",
  "sparkling_wine",
  "fortified_wine",
]);

/** The groups that are distilled. */
const DISTILLED: ReadonlySet<string> = new Set(["whisky", "distilled_soju"]);

const kindOf = (bottle: FitBottle) =>
  kindOfStyle(bottle.style_key ?? bottle.region_entry);

/** The catalog levels a record of the bottle's kind is asked a gauge of. */
function levelsAsked(bottle: FitBottle): ReadonlySet<string> {
  const sheet = gaugeSheet(bottle.category, kindOf(bottle));
  return new Set(
    [...sheet.palate, ...sheet.finish].flatMap((gauge) => {
      const level = catalogLevelOf(gauge.axis);
      return level ? [level] : [];
    }),
  );
}

/** Whether a taste recorded in the group [from] says something of a bottle of [to]. */
function carries(
  axis: PlaceAxis,
  from: string,
  to: KindGroup,
  asked: ReadonlySet<string>,
): boolean {
  if (!asked.has(axis) || axis === "finish_length") return false;
  if (axis === "sweetness") {
    return !DISTILLED.has(from) && !DISTILLED.has(to.key);
  }
  if (axis === "body") return !(WINES.has(from) && WINES.has(to.key));
  return true;
}

/** The line at the level of the bottle's kind that stands nearest to where the drunk bottle stood. */
function carriedTo(
  line: TastePreference,
  placed: ReturnType<typeof placedBottle>,
): TastePreference | null {
  let nearest: { level: number; gap: number } | null = null;
  for (let level = 1; level <= 5; level++) {
    const place = placeOfLevel(
      line.axis as PlaceDimension,
      placed.style_key,
      placed.category_key,
      level,
    );
    if (!place) continue;
    const gap = Math.abs(place.standing - line.standing!);
    if (!nearest || gap < nearest.gap) nearest = { level, gap };
  }
  return nearest ? { ...line, level: nearest.level } : null;
}

/**
 * The reader's records of the other sides, read for this bottle's kind; null
 * for a reader with no record.
 */
export function borrowed(
  bottle: FitBottle,
  group: KindGroup,
  preferences: Preferences,
): { mine: KindPreferences; from: string[] } | null {
  const placed = placedBottle(bottle);
  const asked = levelsAsked(bottle);
  const tastes: TastePreference[] = [];
  const aromas: AromaPreference[] = [];
  const bottles: BottlePreference[] = [];
  const met = new Set<AromaFamily>();
  const from: string[] = [];
  for (const [key, other] of preferences) {
    if (!from.includes(other.name)) from.push(other.name);
    for (const answered of other.tastes) {
      const line = answered.asRead ?? answered;
      // Only what the reader answered is carried to another side.
      if (line.standing === undefined || line.implied) continue;
      if (!carries(line.axis, key, group, asked)) continue;
      const carried = carriedTo(line, placed);
      if (!carried) continue;
      tastes.push({
        ...carried,
        weight: line.weight * BORROWED,
        from: other.name,
      });
    }
    for (const line of other.aromas) {
      aromas.push({ ...line, weight: line.weight * BORROWED });
    }
    for (const one of other.bottles) {
      // Of a bottle only its maker crosses.
      bottles.push({
        ...one,
        weight: one.weight * BORROWED,
        facts: one.facts.filter((fact) => fact.kind === "producer"),
        families: new Set(),
      });
      if (
        one.side === "like" && one.groupSide === "red_wine" &&
        group.side === "white_wine" && one.families.has("effect_wood")
      ) {
        aromas.push({
          family: "effect_wood",
          side: "like",
          weight: one.weight * IMPLIED * BORROWED,
          implied: true,
        });
      }
    }
    for (const family of other.met) met.add(family);
  }
  if (from.length === 0) return null;
  return {
    mine: {
      name: group.name,
      tastes,
      aromas,
      peat_spice: [],
      bottles,
      recorded: [],
      met,
      sides: new Set(),
    },
    from,
  };
}

/** Kinds that divide drinkers as a whole: an orange wine's grip and funk, a sherry's flor and oxidative ageing. */
const DIVISIVE_KINDS: ReadonlySet<string> = new Set([
  "orange_wine",
  "sherry_wine",
]);

/** Makings that do so in a sake: long ageing, and the wild, sharp kimoto and yamahai starters. */
const DIVISIVE_SAKE_MAKINGS: ReadonlySet<string> = new Set([
  "extended_maturation",
  "kimoto_starter",
  "yamahai_starter",
]);

/**
 * Whether the bottle is of a style the trade's own writing calls a divider
 * of drinkers. Asked only of a bottle that is guessed at, whose side the
 * reader has by then no record of: once they record one, their record
 * speaks. A character no catalog field marks (how strongly a yakju smells
 * of nuruk) cannot be asked.
 */
export function isDivisive(bottle: FitBottle): boolean {
  const kind = kindOf(bottle);
  return (kind !== null && DIVISIVE_KINDS.has(kind)) ||
    (bottle.category === "sake" &&
      bottle.processes.some((key) => DIVISIVE_SAKE_MAKINGS.has(key)));
}
