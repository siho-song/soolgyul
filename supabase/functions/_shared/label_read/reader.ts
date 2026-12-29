// The question a bottle's photo is put to the model with when the label
// search found no drink: what the label says the drink is, field by field,
// for a temporary drink or for research. Only the four kinds the catalog
// carries are answered; any other drink is `not_ours`.
import Anthropic from "npm:@anthropic-ai/sdk@1.14.0";
import { askForJson, type JudgeUsage } from "../label_pick/judge.ts";
import { CatalogStyleKey } from "../catalog/assignment_keys.g.ts";

/** What the model read off the label, as it answered. */
export type LabelReading = {
  /** A kind key of the catalog, `not_ours` or `unknown`. */
  style: string;
  maker: string;
  name: string;
  label_words: string[];
  /** 0 when not printed, as for vintage and age. */
  abv: number;
  vintage: number;
  age: number;
  /** The label alone names the product. */
  settled: boolean;
};

export interface LabelReader {
  /** What the label of the bottle in [photo] (a base64 JPEG) says. */
  readLabel(
    photo: string,
  ): Promise<{ reading: LabelReading; usage: JudgeUsage }>;
}

const STYLES = [...Object.values(CatalogStyleKey), "not_ours", "unknown"];

// Measured on 585 shop photos (2026-12-08): the kind matched the catalog on
// 395 of 447 held bottles and no whisky was called not ours; 1.2 s mid, 3.2 s
// at the slow tenth.
const INSTRUCTION =
  `You read the label of one bottle a member photographed. The drinks catalog does not hold this bottle yet; what you write is kept to add it. Write only what the label prints or the bottle plainly shows, never what you remember of the product, and leave a field empty when the photo does not show it.

- \`style\`: what kind of drink the bottle is, as one key. Wine: red_wine, white_wine, rose_wine, orange_wine, sparkling_wine, sweet_red_wine, sweet_white_wine, fortified_wine, port_wine, sherry_wine, madeira_wine, vermouth, flavored_wine. Whisky of any country (Scotch, Irish, Japanese, Canadian, American, and others): single_malt_whisky, blended_malt_whisky, blended_whisky, grain_whisky, single_pot_still_whisky, bourbon (the label says Bourbon), tennessee_whisky, rye_whisky, wheat_whisky, corn_whisky, american_whisky (an American whiskey that is none of those). Sake: junmai_daiginjo, daiginjo, junmai_ginjo, ginjo, junmai, honjozo, futsushu. Korean traditional drinks: takju (makgeolli), yakju, korean_cheongju, distilled_soju, diluted_soju (green-bottle soju), korean_fruit_wine, gwahaju. \`not_ours\` only for a drink of none of these four kinds: beer, cider, gin, vodka, rum, tequila, brandy and cognac, liqueur, shochu, baijiu, non-alcoholic. \`unknown\` when neither the label nor the bottle settles the style (a wine label that prints no colour, in a dark bottle, from a place that makes more than one colour).
- \`maker\`: the maker or brand as printed, in the label's own script; empty when not printed.
- \`name\`: the product's own name as printed (cuvée, range, bottling, age line), without the maker; empty when the label prints only the maker.
- \`label_words\`: the other words the label prints that say what the drink is: place and appellation, grape, classification (1er Cru, Riserva, Spätlese), cask or wood, sake grade and rice, ingredients, organic or natural. Each as printed, one per entry.
- \`abv\`: the alcohol strength printed, as a number; 0 when not visible.
- \`vintage\`: the harvest or distillation year printed; 0 when none.
- \`age\`: the age statement in years (12 for "12 Years Old"); 0 when none.
- \`settled\`: true when the label alone names this product: its maker (or brand) and its product name can be read, and \`style\` is not \`unknown\`. False when a word that sets it apart from its siblings cannot be read, or you rely on the look of the bottle rather than its words.`;

const FORM = {
  type: "object",
  additionalProperties: false,
  required: [
    "style",
    "maker",
    "name",
    "label_words",
    "abv",
    "vintage",
    "age",
    "settled",
  ],
  properties: {
    style: { type: "string", enum: STYLES },
    maker: { type: "string" },
    name: { type: "string" },
    label_words: { type: "array", items: { type: "string" } },
    abv: { type: "number" },
    vintage: { type: "integer" },
    age: { type: "integer" },
    settled: { type: "boolean" },
  },
} as const;

const text = (value: unknown) => typeof value === "string" ? value.trim() : "";
const amount = (value: unknown) =>
  typeof value === "number" && Number.isFinite(value) && value > 0 ? value : 0;

/** The answer as a reading; what is missing or of the wrong type is read as empty. */
export function readingOf(answer: Record<string, unknown>): LabelReading {
  return {
    style: STYLES.includes(answer.style as string)
      ? answer.style as string
      : "unknown",
    maker: text(answer.maker),
    name: text(answer.name),
    label_words: Array.isArray(answer.label_words)
      ? answer.label_words.map(text).filter(Boolean)
      : [],
    abv: amount(answer.abv),
    vintage: Number.isInteger(answer.vintage) ? amount(answer.vintage) : 0,
    age: Number.isInteger(answer.age) ? amount(answer.age) : 0,
    settled: answer.settled === true,
  };
}

export class AnthropicLabelReader implements LabelReader {
  private readonly client: Anthropic;

  constructor(apiKey: string, fetchImpl?: typeof fetch) {
    // A member is waiting: one quick second try, then the bottle stays 준비 중.
    this.client = new Anthropic({
      apiKey,
      maxRetries: 1,
      timeout: 8_000,
      fetch: fetchImpl,
    });
  }

  async readLabel(photo: string) {
    const { answer, usage } = await askForJson(
      this.client,
      INSTRUCTION,
      FORM,
      [{
        type: "image",
        source: { type: "base64", media_type: "image/jpeg", data: photo },
      }],
      // Reading what is printed needs no comparing; the measure above is at
      // low effort.
      "low",
    );
    return { reading: readingOf(answer), usage };
  }
}
