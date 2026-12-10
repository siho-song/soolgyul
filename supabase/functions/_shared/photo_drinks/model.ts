// The two questions the text read off a photo is put to the model with:
// which drinks the lines name, and which catalog candidate each of them is.
// The photo itself is never sent, only the lines the phone read.
import Anthropic from "npm:@anthropic-ai/sdk@1.14.0";

export type ModelUsage = { input_tokens: number; output_tokens: number };

/** A line the phone read, with where it starts on the photo (0 to 1 from the top left). */
export type ReadLine = { text: string; left: number; top: number };

/** A drink as the photo names it. */
export type NamedDrink = {
  /** The name as printed. */
  name: string;
  /**
   * The same drink's name in a second language when the photo prints one;
   * for a name printed in neither Korean nor Latin letters, the model's
   * Latin name for it; empty otherwise.
   */
  other: string;
};

/** A named drink with the catalog drinks it may be, each as one line. */
export type DrinkToPick = { name: string; other: string; candidates: string[] };

export interface PhotoDrinkModel {
  /** The drinks [lines] of a photo of [kind] name, in their order on the photo. */
  listDrinks(lines: readonly ReadLine[], kind: PhotoKind): Promise<{
    drinks: NamedDrink[];
    usage: ModelUsage;
  }>;

  /** For each of [drinks], the place of its candidate that is the same product, counted from one; 0 for none. */
  pickCandidates(drinks: readonly DrinkToPick[]): Promise<{
    picks: number[];
    usage: ModelUsage;
  }>;
}

/** The model did not answer, or answered what cannot be read. */
export class PhotoDrinkModelUnavailable extends Error {
  constructor(reason: string) {
    super(reason);
    this.name = "PhotoDrinkModelUnavailable";
  }
}

const MODEL = "claude-haiku-5-5";

/** What the photo is a list of: a menu shot at a bar, or a shopping app's screen. */
export type PhotoKind = "menu" | "cart";

const LIST_SOURCE: Record<PhotoKind, string> = {
  menu:
    "a drinks menu (a bar, restaurant or shop list) photographed with the phone",
  cart:
    "a screenshot of a shopping app (a cart, an order, a deal list, a product list)",
};

const LIST_JOINING: Record<PhotoKind, string> = {
  menu:
    `Join what belongs to one product: a brand or producer printed once as a heading goes in front of each expression under it ("Macallan" heading, "12Y Sherry" below it: "Macallan 12Y Sherry"); a producer and its wine printed on two lines are one name. A price printed under or beside a name is not part of it.`,
  cart:
    `A product name that runs onto the next line continues there, so a short line right under it (a number, an age, a word) is part of it, even when that line starts with a mark or ends with the volume ("Glen Moray Elgin" above "# 18 700ml" is "Glen Moray Elgin 18"). Leave out a shop's tags in brackets ("[세금포함]", "[25B]"), prices, discounts, quantities, coupons, delivery notes and the app's own buttons and menus.`,
};

/** The listing question for a photo of [kind]. */
export function listInstruction(kind: PhotoKind): string {
  return `You read lists of drinks. The message holds the text lines a phone's text reader found on ${
    LIST_SOURCE[kind]
  }; mostly Korean or English, sometimes Japanese or another language. Each line has where it sits on the photo: x (0 left to 1 right) and y (0 top to 1 bottom). The reader makes mistakes: letters can be wrong, one printed line can be split in two or read twice, and columns are interleaved, so use the positions to tell which lines belong together.

List every bottled alcoholic drink the photo offers: whisky and other spirits, wine, sake, liqueurs, Korean traditional drinks. For each give:

- \`n\`: the product name exactly as printed, in the script it is printed in. Copy; never translate, never write a Korean name in Latin letters or the other way round. ${
    LIST_JOINING[kind]
  } Keep an age, a cask type, an edition, a batch and a year. Leave out the price, the volume and tasting notes. Fix only an obvious misread letter. Never add a product the lines do not show.
- \`o\`: when the photo prints the same product's name in a second language as well (Korean and English, or kanji and Korean), that second name, copied the same way. When Korean is one of the two, \`n\` is the Korean one. When the photo prints the name only in a script that is neither Korean nor Latin letters (Japanese, Chinese, Thai and others), the name the product is sold under in Latin letters, with the same age, grade and edition ("山崎12年": "Yamazaki 12"; "獺祭 純米大吟醸 45": "Dassai 45 Junmai Daiginjo"); an empty string when you do not know that name. Otherwise an empty string.

One line that covers several bottlings of one product ("15y 2023 / 2024") is one drink. A wine or sake listed by its own name without a producer is still a drink. A product shown twice on a screen (in the cart and again in a summary) is one drink. Leave out cocktails, highballs, beer, cider, soft drinks, food, glasses and gifts, tasting sets, section headings, and a line that only names a grape or a style.

If the photo shows no such drink, give an empty list.`;
}

const LIST_FORM = {
  type: "object",
  additionalProperties: false,
  required: ["drinks"],
  properties: {
    drinks: {
      type: "array",
      items: {
        type: "object",
        additionalProperties: false,
        required: ["n", "o"],
        properties: { n: { type: "string" }, o: { type: "string" } },
      },
    },
  },
} as const;

const PICK_INSTRUCTION =
  `You match drinks read from a menu or a shop's list to a product catalog. The message lists the drinks, each with its number, its name as printed, and its own catalog candidates (a label made of the drink's number and a letter, then the Korean name, English name, style and strength). A drink is matched only against the candidates listed right under it.

For each drink say which candidate is the same product: the same brand or producer AND the same expression or wine (age statement, cask type, named edition; for a wine the same cuvée, appellation and colour; for sake the same grade and name). Shorthand counts as written ("12y" is 12 years, "CS" is cask strength). A year or batch number is ignored when the catalog holds the product without one; when the catalog holds a separate product for each year or batch, pick the one named. A plain name ("Glenfiddich 12") is the brand's standard bottling of that name, not a special finish or strength. A candidate of the same brand that is another expression is not a match. When no candidate is the same product, or you cannot tell, answer 0. A wrong match is worse than none.

Answer one line a drink and nothing else: "<drink number>=<candidate label>", for example "3=3b", or "<drink number>=0" when none is the same product.`;

const LETTERS = "abcdefgh";

/** The lines top to bottom, left to right within a band, each with its place. */
export function linesAsRead(lines: readonly ReadLine[]): string {
  return [...lines]
    .sort((a, b) =>
      Math.round(a.top * 40) - Math.round(b.top * 40) || a.left - b.left
    )
    .map((line) =>
      `x=${line.left.toFixed(2)} y=${line.top.toFixed(2)} | ${line.text}`
    )
    .join("\n");
}

/** The drinks as the picking question lists them. */
export function drinksToPick(drinks: readonly DrinkToPick[]): string {
  return drinks.map((drink, index) => {
    const n = index + 1;
    const other = drink.other ? ` (${drink.other})` : "";
    const candidates = drink.candidates.map((candidate, place) =>
      `  ${n}${LETTERS[place]}. ${candidate}`
    );
    return [`drink ${n}: ${drink.name}${other}`, ...candidates].join("\n");
  }).join("\n\n");
}

/** The picks an answer gives; a label from another drink's list is no answer. */
export function picksFrom(answer: string, drinks: number): number[] {
  const picks = new Array<number>(drinks).fill(0);
  for (const match of answer.matchAll(/(\d+)\s*=\s*(\d+)([a-h])/g)) {
    const drink = Number(match[1]);
    if (drink !== Number(match[2]) || drink < 1 || drink > drinks) continue;
    picks[drink - 1] = LETTERS.indexOf(match[3]) + 1;
  }
  return picks;
}

export class AnthropicPhotoDrinkModel implements PhotoDrinkModel {
  private readonly client: Anthropic;

  constructor(apiKey: string, fetchImpl?: typeof fetch) {
    // A member is waiting: one quick second try, then give up.
    this.client = new Anthropic({
      apiKey,
      maxRetries: 1,
      timeout: 20_000,
      fetch: fetchImpl,
    });
  }

  async listDrinks(lines: readonly ReadLine[], kind: PhotoKind) {
    // Without thinking the list comes in half the time and lists as much.
    const message = await this.ask({
      model: MODEL,
      max_tokens: 12_000,
      system: listInstruction(kind),
      thinking: { type: "disabled" },
      output_config: {
        effort: "low",
        format: { type: "json_schema", schema: LIST_FORM },
      },
      messages: [{ role: "user", content: linesAsRead(lines) }],
    });
    let answer: unknown;
    try {
      answer = JSON.parse(textOf(message));
    } catch {
      throw new PhotoDrinkModelUnavailable("list_unreadable");
    }
    const listed = (answer as { drinks?: unknown })?.drinks;
    if (!Array.isArray(listed)) {
      throw new PhotoDrinkModelUnavailable("list_unreadable");
    }
    const drinks = listed.flatMap((drink) => {
      const name = typeof drink?.n === "string" ? drink.n.trim() : "";
      const other = typeof drink?.o === "string" ? drink.o.trim() : "";
      return name ? [{ name, other }] : [];
    });
    return { drinks, usage: usageOf(message) };
  }

  async pickCandidates(drinks: readonly DrinkToPick[]) {
    // Picking without thinking took a neighbour's candidate four times as often.
    const message = await this.ask({
      model: MODEL,
      max_tokens: 4_000,
      system: PICK_INSTRUCTION,
      output_config: { effort: "low" },
      messages: [{ role: "user", content: drinksToPick(drinks) }],
    });
    return {
      picks: picksFrom(textOf(message), drinks.length),
      usage: usageOf(message),
    };
  }

  private async ask(
    request: Anthropic.MessageCreateParamsNonStreaming,
  ): Promise<Anthropic.Message> {
    let message: Anthropic.Message;
    try {
      message = await this.client.messages.create(request);
    } catch (error) {
      if (error instanceof Anthropic.APIError) {
        throw new PhotoDrinkModelUnavailable(
          `api_${error.status ?? "unreachable"}`,
        );
      }
      throw error;
    }
    if (message.stop_reason !== "end_turn") {
      throw new PhotoDrinkModelUnavailable(`stopped_${message.stop_reason}`);
    }
    return message;
  }
}

function textOf(message: Anthropic.Message): string {
  return message.content
    .flatMap((block) => block.type === "text" ? [block.text] : [])
    .join("");
}

function usageOf(message: Anthropic.Message): ModelUsage {
  return {
    input_tokens: message.usage.input_tokens,
    output_tokens: message.usage.output_tokens,
  };
}
