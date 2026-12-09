// The temporary drink a label reading settles, in the catalog's keys: its
// kind, and the place, grapes and making the label's words name through the
// dictionary. Nothing the label does not say is guessed, except what a kind
// is by its definition (a single malt is of malted barley, every whisky is
// matured in wood, a Champagne is fermented in its bottle).
import {
  drinkOfKind,
  givenMaking,
  regionsUpFrom,
  rowsNamedOnLabel,
} from "../record_reading/dictionary/dictionary.ts";
import type { LabelReading } from "./reader.ts";

/** A drink to publish from a reading, as soolgyul_keep_label_read takes it. */
export type TemporaryDrink = {
  category_key: string;
  style_key: string;
  name: string;
  maker: string;
  abv: number | null;
  vintage: number | null;
  age: number | null;
  country_code: string | null;
  region_key: string | null;
  grape_variety_keys: string[];
  ingredient_keys: string[];
  production_process_keys: string[];
};

const BY_KIND: Readonly<Record<string, string[]>> = {
  single_malt_whisky: ["malted_barley"],
  blended_malt_whisky: ["malted_barley"],
  bourbon: ["corn"],
  corn_whisky: ["corn"],
  rye_whisky: ["rye"],
  wheat_whisky: ["wheat"],
};

/** Names a sparkling wine's label prints that say how its bubbles were made. */
const BOTTLE_FERMENTED = [
  "champagne",
  "cava",
  "cremant",
  "franciacorta",
  "trentodoc",
  "corpinnat",
  "methode traditionnelle",
  "methode champenoise",
  "metodo classico",
  "traditional method",
  "fermented in this bottle",
];
const TANK_FERMENTED = ["prosecco", "asti"];

const plain = (text: string) =>
  ` ${
    text.normalize("NFKD").replace(/\p{M}/gu, "").toLowerCase().replace(
      /[^a-z0-9]+/g,
      " ",
    ).trim()
  } `;

/**
 * The drink a reading settles, or null: a reading not sure of its product,
 * of a drink the catalog does not carry, of no kind, or without a name.
 */
export function temporaryDrinkOf(reading: LabelReading): TemporaryDrink | null {
  if (!reading.settled) return null;
  const drink = drinkOfKind(reading.style);
  const name = [reading.maker, reading.name].filter(Boolean).join(" ").replace(
    /\s+/g,
    " ",
  ).trim();
  if (drink === null || name === "") return null;
  const words = [...reading.label_words, reading.name];
  const named = rowsNamedOnLabel(drink, words);
  const given = givenMaking(drink);
  // The catalog keeps no wine as fermented by cultured yeast though every one is.
  const processes = drink === "wine" ? [] : [...given.processes];
  if (drink === "whisky") processes.push("wooden_cask");
  if (reading.style === "sparkling_wine") {
    const text = plain(words.join(" "));
    if (BOTTLE_FERMENTED.some((word) => text.includes(` ${word} `))) {
      processes.push("bottle_secondary_fermentation");
    } else if (TANK_FERMENTED.some((word) => text.includes(` ${word} `))) {
      processes.push("tank_secondary_fermentation");
    }
  }
  const country = regionsUpFrom(named.region_key).at(-1)?.key ?? null;
  return {
    category_key: drink,
    style_key: reading.style,
    name,
    maker: reading.maker,
    abv: reading.abv || null,
    vintage: reading.vintage || null,
    age: reading.age || null,
    country_code: country && /^[a-z]{2}$/.test(country)
      ? country.toUpperCase()
      : null,
    region_key: named.region_key,
    grape_variety_keys: drink === "wine" ? named.grape_keys : [],
    ingredient_keys: [
      ...new Set([
        ...given.ingredients,
        ...(BY_KIND[reading.style] ?? []),
        ...named.ingredient_keys,
      ]),
    ],
    production_process_keys: [
      ...new Set([...processes, ...named.process_keys]),
    ],
  };
}
