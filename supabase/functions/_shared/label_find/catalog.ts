// The catalog searches a label is found with, asked of the database with
// the service role: the line search, as a typed name is searched and a
// letter or two off, the word search, by the words of the drinks' names,
// and the picture search, by how the catalog's photos look.
import type { Drink } from "../contract/api.g.ts";
import {
  boundedFetch,
  postgrestJson,
  serviceRoleHeaders,
} from "../supabase.ts";
import {
  type LabelCandidate,
  type LabelDrink,
  labelFactsFrom,
} from "./drink.ts";
import { type LabelCatalog, LabelSearchFailed } from "./line_search.ts";
import type { PhotoVector } from "./photo_alike.ts";
import { LINE_ANSWERS } from "./score.ts";

/** A drink one line names, as soolgyul_find_label_line_drinks answers it. */
type LineRow = { line: number; drink: Drink; label_facts: unknown };

/** A drink whose name words look like words read, as soolgyul_find_label_word_drinks answers it. */
type WordRow = {
  drink: Drink;
  label_facts: unknown;
  name_rarity: Record<string, number>;
  found: number;
};

export class SupabaseLabelCatalog implements LabelCatalog {
  constructor(
    private readonly supabaseUrl: string,
    private readonly serviceRoleKey: string,
    private readonly fetchImpl: typeof fetch = boundedFetch,
  ) {}

  async byLines(lines: readonly string[]): Promise<LabelDrink[][]> {
    const answers: LabelDrink[][] = lines.map(() => []);
    if (lines.length === 0) return answers;
    const rows = await this.call<LineRow[]>(
      "soolgyul_find_label_line_drinks",
      { p_lines: lines },
    );
    for (const row of Array.isArray(rows) ? rows : []) {
      const answer = answers[row.line];
      if (answer === undefined || answer.length >= LINE_ANSWERS) continue;
      answer.push({ drink: row.drink, facts: labelFactsFrom(row.label_facts) });
    }
    return answers;
  }

  async byWords(
    words: readonly string[],
    alsoIds: readonly string[],
    most: number,
  ): Promise<LabelCandidate[]> {
    if (words.length === 0 && alsoIds.length === 0) return [];
    const rows = await this.call<WordRow[]>(
      "soolgyul_find_label_word_drinks",
      { p_words: words, p_also_ids: alsoIds, p_limit: most },
    );
    return (Array.isArray(rows) ? rows : []).map((row) => ({
      drink: { drink: row.drink, facts: labelFactsFrom(row.label_facts) },
      kind: row.drink.category_key,
      nameRarity: new Map(Object.entries(row.name_rarity ?? {})),
      found: row.found,
    }));
  }

  async byPhotoVector(vector: PhotoVector, most: number): Promise<Drink[]> {
    const drinks = await this.call<Drink[]>(
      "soolgyul_find_alike_photo_drinks",
      {
        p_model_key: vector.model,
        // The database reads a vector as text: [0.12,-0.03,...].
        p_photo: `[${Array.from(vector.values).join(",")}]`,
        p_limit: most,
      },
    );
    return Array.isArray(drinks) ? drinks : [];
  }

  private async call<T>(
    name: string,
    parameters: Record<string, unknown>,
  ): Promise<T> {
    return await postgrestJson<T>(
      this.fetchImpl,
      `${this.supabaseUrl}/rest/v1/rpc/${name}`,
      {
        method: "POST",
        headers: serviceRoleHeaders(this.serviceRoleKey),
        body: JSON.stringify(parameters),
      },
      (code, message) =>
        new LabelSearchFailed(`${name}_${code}: ${message}`, code),
    );
  }
}
