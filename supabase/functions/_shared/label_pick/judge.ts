// The two questions a label photo is put to the model with: which of the
// label match's candidates the bottle is, and whether it is the product the
// catalog's own photo of one candidate shows.
import Anthropic from "npm:@anthropic-ai/sdk@1.14.0";
import type { LabelCandidate } from "./candidates.ts";

/**
 * What one question was billed by. The instruction is in one of the two cache
 * counts and never in `input_tokens`.
 */
export type JudgeUsage = {
  /** What follows the instruction (the photos, the candidates), at the full price. */
  input_tokens: number;
  /** The instruction when this call stored it, at a quarter over the full price. */
  cache_creation_input_tokens: number;
  /** The instruction when an earlier call had stored it, at a tenth of the price. */
  cache_read_input_tokens: number;
  output_tokens: number;
};

export type CandidatePick = {
  /** The place of the picked candidate, counted from one; 0 for none of them. */
  pick: number;
  /** Whether the label settles [pick], as the model reads it. */
  sure: boolean;
  usage: JudgeUsage;
};

export type CatalogPhotoMatch = {
  /** Whether the two photos show one product, and the model is sure of it. */
  same: boolean;
  usage: JudgeUsage;
};

export interface LabelJudge {
  /** Which of [candidates] the bottle in [photo] (a base64 JPEG) is. */
  pickCandidate(
    photo: string,
    candidates: readonly LabelCandidate[],
  ): Promise<CandidatePick>;

  /** Whether the bottle in [photo] is what the catalog's photo at [catalogPhotoUrl] of [candidate] shows. */
  matchCatalogPhoto(
    photo: string,
    candidate: LabelCandidate,
    catalogPhotoUrl: string,
  ): Promise<CatalogPhotoMatch>;
}

/** The model did not answer, or answered what cannot be read. */
export class LabelJudgeUnavailable extends Error {
  constructor(reason: string) {
    super(reason);
    this.name = "LabelJudgeUnavailable";
  }
}

export const MODEL = "claude-haiku-5-5";

const PICK_INSTRUCTION =
  `You match one bottle to a drinks catalog. The message holds a photo of the bottle and up to ten \`candidates\` (\`n\`, then name | maker). The candidates were picked by a text reader that often misreads ornate letters. Read the label yourself, and use what you know about the product as well: its bottle shape, label design and colours can tell which product it is even when the name is not printed.

The right drink may be anywhere in the list, or not in the list at all: about half of these bottles are not in the catalog, and then the list holds only look-alikes (other wines of the same maker, same grape, same region).

The product is the same maker's same wine or bottling; the vintage year does not count. A sibling is NOT the product: another grape, another cuvée or range, another colour, another age statement of the same maker.

The catalog's names are not copies of the label. Importers and shops wrote them: a name often leaves out words the label prints (a range or series name, a slogan under the brand, the estate's place, a phrase such as Special Reserve), holds words no label prints (a bottling's trade name or nickname, a cuvée's name), is spelled or ordered another way, and may give the company that owns the brand as the maker. So a difference between the label and a candidate is one of two things:
- A conflict: the label and the candidate each say something different of the same kind: another grape, colour, age, vineyard, cuvée, classification or product name. Or the label prints another maker for a name that many makers share (an appellation, a grape, a vineyard). A candidate in conflict with the label is not the product.
- A word on one side only: the label prints it and the name lacks it, or the name holds it and the label does not print it. That alone does not make another product, and does not make it the same product either: its own label would tell.

- \`read\`: the main words on the front label as printed (maker, name, grape, cuvée, colour, age, region), written before you pick. Write what you see on the label, not what a candidate's name says.
- \`pick\`: the \`n\` of the candidate that is this product: the one that agrees with the label in maker and product name and is in no conflict with it, also when it differs from the label in words on one side only. Among several such candidates, the one closest to the label word for word: a name the label matches as it stands comes before one that needs a word explained away, and one that carries a word of the label before one that lacks it. When two candidates are one product (the same name twice, or spelled or ordered two ways), pick the first of them. \`0\` when every candidate is in conflict with the label, or none shares its product name.
- \`sure\`: whether the label settles it. A sure pick is shown to the member at once; an unsure pick is first compared with the catalog's own photo of that drink, and that settles it; a sure \`0\` ends the search. For a pick, true when the label shows the candidate's maker or brand, and the words that set the candidate apart from its siblings (cuvée, vineyard, grape, colour, a classification such as 1er Cru, an age) are the same on both sides: each one in the name is on the label, and the label carries none the name lacks. False when such a word is on one side only, or when the pick is your best guess from the bottle's look. A colour is the commonest case: a label that says Rosé or Blanc against a name without a colour, or two candidates that differ only in a colour the label does not print, is never sure. For \`0\`, true when every candidate is plainly in conflict with the label; false when one of them might still be the product.`;

/** `read` comes first: the model writes what the label says before it picks. */
const PICK_FORM = {
  type: "object",
  additionalProperties: false,
  required: ["read", "pick", "sure"],
  properties: {
    read: { type: "string" },
    pick: { type: "integer" },
    sure: { type: "boolean" },
  },
} as const;

const CATALOG_PHOTO_INSTRUCTION =
  `You get two photos. The first is a bottle a member photographed in a shop. The second is a drinks catalog's product photo of one drink, whose catalog name is in the message. Decide whether the member's bottle is that very product: the same maker's same wine or bottling (ignore the vintage year).

Siblings of one maker share the label design and differ in a word or a colour (grape, cuvée, vineyard, classification, age, red or white): compare those words and the design carefully, and say \`same\` false when the member's label carries such a word the catalog photo's label does not, or the other way round. The catalog photo is small; when its words cannot be read and the design alone does not settle it, \`sure\` is false.

The catalog photo may be years older or newer than the member's bottle, or made for another market. A maker redraws its label from time to time (other artwork, colours, layout or slogan) and the product stays the same, so a different design is no difference by itself, and then the words alone decide. When both labels can be read and print the same maker name, the same product name and the same sibling words, it is the same product and the design is no reason to hold back \`sure\`. But a differently designed label can also be a sibling in the maker's range, or another maker's wine from the same place: when the designs differ and one label lacks the other's maker name, or the catalog name carries a sibling word the member's label does not print, \`sure\` is false.

The catalog name is not a label. It often carries a word that no label prints (the age of a standard bottling, a grape, a colour, a cuvée's trade name), leaves out words the label prints, or spells them another way. Go by the two labels: when they share one design, a word that is in the catalog name and on neither label is no difference, and no reason to hold back \`sure\`.

- \`differs\`: a few words on what differs, or "nothing".
- \`same\`: whether it is the same product.
- \`sure\`: true only when you would stake your name on \`same\`.`;

const CATALOG_PHOTO_FORM = {
  type: "object",
  additionalProperties: false,
  required: ["differs", "same", "sure"],
  properties: {
    differs: { type: "string" },
    same: { type: "boolean" },
    sure: { type: "boolean" },
  },
} as const;

/** A candidate as both questions name it. */
function nameAndMaker(candidate: LabelCandidate): string {
  return `${candidate.name} | maker: ${candidate.maker}`;
}

function jpeg(photo: string): Anthropic.ImageBlockParam {
  return {
    type: "image",
    source: { type: "base64", media_type: "image/jpeg", data: photo },
  };
}

export class AnthropicLabelJudge implements LabelJudge {
  private readonly client: Anthropic;

  constructor(apiKey: string, fetchImpl?: typeof fetch) {
    // A member is waiting on the answer: one quick second try, then give up.
    this.client = new Anthropic({
      apiKey,
      maxRetries: 1,
      timeout: 6_000,
      fetch: fetchImpl,
    });
  }

  async pickCandidate(
    photo: string,
    candidates: readonly LabelCandidate[],
  ): Promise<CandidatePick> {
    const { answer, usage } = await this.ask(
      PICK_INSTRUCTION,
      PICK_FORM,
      [
        jpeg(photo),
        {
          type: "text",
          text: JSON.stringify({
            candidates: candidates.map((candidate, index) => ({
              n: index + 1,
              name: nameAndMaker(candidate),
            })),
          }),
        },
      ],
    );
    const pick = answer.pick;
    if (
      typeof pick !== "number" || !Number.isInteger(pick) || pick < 0 ||
      pick > candidates.length
    ) {
      throw new LabelJudgeUnavailable("pick_out_of_range");
    }
    return { pick, sure: answer.sure === true, usage };
  }

  async matchCatalogPhoto(
    photo: string,
    candidate: LabelCandidate,
    catalogPhotoUrl: string,
  ): Promise<CatalogPhotoMatch> {
    const { answer, usage } = await this.ask(
      CATALOG_PHOTO_INSTRUCTION,
      CATALOG_PHOTO_FORM,
      [
        jpeg(photo),
        { type: "image", source: { type: "url", url: catalogPhotoUrl } },
        {
          type: "text",
          text: `Catalog name of the second photo: ${nameAndMaker(candidate)}`,
        },
      ],
    );
    return { same: answer.same === true && answer.sure === true, usage };
  }

  private ask(
    instruction: string,
    form: Record<string, unknown>,
    content: Anthropic.ContentBlockParam[],
  ) {
    // Both questions need the label compared word by word: at low effort the
    // catalog photo was called the same product without that, for a sibling
    // and for a back label too.
    return askForJson(this.client, instruction, form, content, "medium");
  }
}

/**
 * One question to the model, answered as the JSON object [form] describes.
 * The instruction is the same on every call and most of what a call sends:
 * stored, it is billed at a tenth for calls within five minutes of the last.
 */
export async function askForJson(
  client: Anthropic,
  instruction: string,
  form: Record<string, unknown>,
  content: Anthropic.ContentBlockParam[],
  effort: "low" | "medium",
): Promise<{ answer: Record<string, unknown>; usage: JudgeUsage }> {
  let message: Anthropic.Message;
  try {
    message = await client.messages.create({
      model: MODEL,
      max_tokens: 3000,
      system: [{
        type: "text",
        text: instruction,
        cache_control: { type: "ephemeral" },
      }],
      output_config: {
        effort,
        format: { type: "json_schema", schema: form },
      },
      messages: [{ role: "user", content }],
    });
  } catch (error) {
    if (error instanceof Anthropic.APIError) {
      throw new LabelJudgeUnavailable(`api_${error.status ?? "unreachable"}`);
    }
    throw error;
  }
  if (message.stop_reason !== "end_turn") {
    throw new LabelJudgeUnavailable(`stopped_${message.stop_reason}`);
  }
  const written = message.content
    .flatMap((block) => block.type === "text" ? [block.text] : [])
    .join("");
  let answer: unknown;
  try {
    answer = JSON.parse(written);
  } catch {
    throw new LabelJudgeUnavailable("answer_unreadable");
  }
  if (!answer || typeof answer !== "object" || Array.isArray(answer)) {
    throw new LabelJudgeUnavailable("answer_unreadable");
  }
  return {
    answer: answer as Record<string, unknown>,
    usage: {
      input_tokens: message.usage.input_tokens,
      cache_creation_input_tokens: message.usage.cache_creation_input_tokens ??
        0,
      cache_read_input_tokens: message.usage.cache_read_input_tokens ?? 0,
      output_tokens: message.usage.output_tokens,
    },
  };
}
