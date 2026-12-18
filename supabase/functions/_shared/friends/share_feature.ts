/**
 * The one row a share card adds after 가격대, named by the drink's kind and
 * read only from the catalog: a wine's grapes (품종), a whisky's casks (숙성),
 * a 전통주's ingredients (원료). Sake and every other kind have none.
 */
import type { ShareCardRow } from "../contract/api.g.ts";
import {
  caskOrMethodByKey,
  grapeByKey,
  grapeKeyOf,
  ingredientByKey,
} from "../record_reading/dictionary/dictionary.ts";
import { FACT_WORDS } from "../taste_fit/copy.ts";

/** The catalog fields the row reads. */
export type FeatureFacts = {
  category_key: string | null;
  grape_keys: readonly string[];
  /** Each grape's share of the blend, by key. */
  grape_shares: Readonly<Record<string, number>>;
  process_keys: readonly string[];
  ingredient_keys: readonly string[];
};

const GRAPES_MAX = 3;
const CASKS_MAX = 2;
const INGREDIENTS_MAX = 3;

/** The casks a whisky is named by, in the order they come first. A plain "wooden cask" or "cask finish" names none. */
const CASK_PRIORITY = [
  "ex_bourbon_cask",
  "ex_sherry_cask",
  "ex_port_cask",
  "ex_wine_cask",
  "ex_rum_cask",
  "ex_brandy_cask",
  "ex_rye_cask",
  "ex_beer_cask",
  "new_oak_cask",
  "charred_cask",
  "toasted_cask",
  "mizunara_oak",
  "american_oak",
  "european_oak",
];

/** What is no ingredient to name: water, yeast and lactic bacteria, and the 누룩 starter, which is named last. */
const NOT_NAMED = new Set(["water_material", "yeast", "lactic_bacteria"]);
const NURUK = "nuruk_starter";

const unique = (names: (string | undefined)[]) => [
  ...new Set(names.filter((name): name is string => !!name)),
];

function grapes(facts: FeatureFacts): string[] {
  const share = (key: string) =>
    facts.grape_shares[key] ?? facts.grape_shares[grapeKeyOf(key)] ?? 0;
  const names = unique(
    [...facts.grape_keys]
      .map((key, order) => ({ key, order }))
      .sort((a, b) => share(b.key) - share(a.key) || a.order - b.order)
      .map(({ key }) => grapeByKey(key)?.names.ko),
  );
  return names.length > GRAPES_MAX ? [] : names;
}

function casks(facts: FeatureFacts): string[] {
  return unique(
    CASK_PRIORITY.filter((key) => facts.process_keys.includes(key))
      .slice(0, CASKS_MAX)
      .map((key) => caskOrMethodByKey(key)?.names.ko),
  );
}

function ingredients(facts: FeatureFacts): string[] {
  const keys = facts.ingredient_keys.filter((key) =>
    !NOT_NAMED.has(key) && key !== NURUK
  );
  // The 누룩 is always named when there: it takes the last of the places.
  const hasNuruk = facts.ingredient_keys.includes(NURUK);
  const named = hasNuruk
    ? [...keys.slice(0, INGREDIENTS_MAX - 1), NURUK]
    : keys.slice(0, INGREDIENTS_MAX);
  return unique(named.map((key) => ingredientByKey(key)?.names.ko));
}

/** The kind's row, or null when the kind has none or the catalog names nothing for it. */
export function featureRow(facts: FeatureFacts): ShareCardRow | null {
  const kind = facts.category_key;
  const [label, names] = kind === "wine"
    ? [FACT_WORDS.grape, grapes(facts)]
    : kind === "whisky"
    ? [FACT_WORDS.cask, casks(facts)]
    : kind === "korean_traditional"
    ? [FACT_WORDS.ingredient, ingredients(facts)]
    : ["", []];
  return names.length
    ? { label: label as string, text: names.join(" · ") }
    : null;
}
