/**
 * The questionnaire a record of one drink is answered with, as the app shows
 * it: which aromas the nose's menu offers, which gauges 맛 and 여운 ask, and
 * what of the look the drink's kind may note. The server chooses all of it
 * by the drink's category and kind; the app only draws what it is given.
 */
import menusFile from "../../../../../catalog/sensory/aroma-menus.json" with {
  type: "json",
};
import type {
  LookChoice,
  QuestionGauge,
  Questionnaire,
} from "../../contract/api.g.ts";
import { catalogAssignments } from "../../catalog/assignment.ts";
import { senseChoices } from "../../record_reading/dictionary/aromas.ts";
import { kindCalledNow } from "../../record_reading/facts/kind_of_style.ts";
import {
  type GaugeRow,
  gaugeSheet,
  SENSORY_QUESTIONNAIRE_VERSION,
} from "../../record_reading/record/questionnaire.ts";
import { lookGroups } from "../summary/note.ts";

type AromaMenu = {
  label: string;
  groups: { title: string; aromas: string[] }[];
};
const MENUS: Readonly<Record<string, AromaMenu>> = menusFile.menus;

const PALE_WINES = new Set([
  "white_wine",
  "sparkling_wine",
  "rose_wine",
  "orange_wine",
  "sweet_white_wine",
]);
const FORTIFIED_WINES = new Set([
  "fortified_wine",
  "port_wine",
  "sherry_wine",
  "madeira_wine",
  "vermouth",
]);
const AMERICAN_WHISKIES = new Set([
  "bourbon",
  "rye_whisky",
  "tennessee_whisky",
  "corn_whisky",
  "wheat_whisky",
  "american_whisky",
]);

/**
 * The menu of a drink's category and kind. A kind not singled out here, or
 * no kind, gets its category's widest menu: red wine, malt whisky, 탁주·약주.
 * An unknown category gets the malt whisky menu, whose words fit most
 * spirits.
 */
export function aromaMenuName(
  category: string | null,
  kind: string | null,
): string {
  switch (category) {
    case "wine":
      if (kind !== null && PALE_WINES.has(kind)) {
        return "wine_white_sparkling_rose";
      }
      if (kind !== null && FORTIFIED_WINES.has(kind)) return "wine_fortified";
      return "wine_red";
    case "sake":
      return "sake";
    case "korean_traditional":
      // A diluted soju is asked as a soju.
      if (kind === "distilled_soju" || kind === "diluted_soju") {
        return "korean_distilled_soju";
      }
      return kind === "korean_fruit_wine"
        ? "korean_fruit_wine"
        : "korean_takju_yakju";
    case "whisky":
      return kind !== null && AMERICAN_WHISKIES.has(kind)
        ? "whisky_american"
        : "whisky_malt_blended";
    default:
      return "whisky_malt_blended";
  }
}

/** Every menu, by name: what the app may be asked to draw. */
export function aromaMenus(): Readonly<Record<string, AromaMenu>> {
  return MENUS;
}

/**
 * The category and kind a catalog bottle is asked by, or null for a
 * category no questionnaire knows. A kind kept under an older key is asked
 * as the kind it is called now; a kind that does not belong to the
 * bottle's category is dropped, and the bottle is asked by its category
 * alone.
 */
export function questionPlace(
  categoryKey: unknown,
  styleKey: unknown,
): { category: string; kind: string | null } | null {
  const kind = typeof styleKey === "string" && styleKey !== ""
    ? kindCalledNow(styleKey)
    : null;
  const placed = catalogAssignments.validate({
    category_key: categoryKey,
    style_key: kind,
  });
  if (placed.value) {
    return { category: placed.value.categoryKey, kind: placed.value.styleKey };
  }
  const alone = catalogAssignments.validate({
    category_key: categoryKey,
    style_key: null,
  });
  return alone.value ? { category: alone.value.categoryKey, kind: null } : null;
}

/** The questionnaire of drink [drinkId], of [category] and [kind]. */
export function questionnaireFor(
  drinkId: string,
  category: string,
  kind: string | null,
): Questionnaire {
  const sheet = gaugeSheet(category, kind);
  return {
    drink_id: drinkId,
    version: SENSORY_QUESTIONNAIRE_VERSION,
    aromas: senseChoices()
      .filter((choice) =>
        choice.of === "descriptor" && choice.said_of.includes("aroma")
      )
      .map(({ key, label }) => ({ key, label })),
    aroma_menu: MENUS[aromaMenuName(category, kind)].groups.map((group) => ({
      title: group.title,
      aroma_keys: [...group.aromas],
    })),
    gauges: {
      palate: sheet.palate.map(questionGauge),
      finish: sheet.finish.map(questionGauge),
    },
    look: lookGroups(category, kind).map((group): LookChoice => ({
      field: group.key,
      label: group.label,
      prompt: group.prompt,
      options: group.options.map((option) => ({
        key: option.key,
        label: option.label,
        swatch: option.swatch ?? null,
        icon: option.icon ?? null,
      })),
    })),
  };
}

function questionGauge(row: GaugeRow): QuestionGauge {
  return {
    axis: row.axis,
    label: row.label,
    levels: row.terms.map((term, step) => ({
      term,
      hint: row.hints[step] ?? null,
    })),
    ends: row.ends ? [...row.ends] : null,
  };
}
