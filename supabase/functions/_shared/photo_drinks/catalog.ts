// The catalog searches a drink named on a photo is looked up with: the
// name search members type into, and the search for drinks most of whose
// name the words say, in any order; the other names the candidates go by;
// and the drinks found, as the contract's Drinks the app is answered with.
import {
  boundedFetch,
  postgrestJson,
  serviceRoleHeaders,
} from "../supabase.ts";

/** A catalog drink as the name search answers it, for the model to pick from. */
export type CatalogRow = {
  id: string;
  name_ko: string | null;
  name_en: string | null;
  style_label: string | null;
  abv_percent: number | null;
  [field: string]: unknown;
};

export type NameSearchAnswer = {
  rows: CatalogRow[];
  /** Whether the first row is named as typed, not a guess at a look-alike. */
  exact: boolean;
};

export interface PhotoDrinkCatalog {
  /** The drinks the name search answers [query] with, at most [limit]. */
  byName(query: string, limit: number): Promise<NameSearchAnswer>;

  /**
   * The drinks at least half of whose name [query] says, the most said
   * first, at most [limit]. With [fromFront] the first word of [query]
   * that is no number and no common word has to be in the name.
   */
  byWords(
    query: string,
    limit: number,
    fromFront?: boolean,
  ): Promise<CatalogRow[]>;

  /**
   * The names each of the drinks [ids] goes by besides its catalog names
   * (the name its own market sells it under: 山崎), by its id; a drink with
   * none is left out.
   */
  otherNames(ids: readonly string[]): Promise<Map<string, string[]>>;
}

/** Drinks one read of other names asks for: an address holds only so many ids. */
const IDS_A_READ = 60;

export class SupabasePhotoDrinkCatalog implements PhotoDrinkCatalog {
  constructor(
    private readonly supabase_url: string,
    private readonly service_role_key: string,
    private readonly fetch_impl: typeof fetch = boundedFetch,
  ) {}

  async byName(query: string, limit: number): Promise<NameSearchAnswer> {
    const answer = await this.call<Record<string, unknown>>(
      "soolgyul_catalog_name_search",
      { target_query: query, target_limit: limit, target_offset: 0 },
    );
    const rows = Array.isArray(answer?.results)
      ? (answer.results as Record<string, unknown>[]).filter(isRow)
      : [];
    return {
      rows: rows.map(withoutMatchKind),
      exact: rows[0]?.match_kind === "exact",
    };
  }

  async byWords(
    query: string,
    limit: number,
    // A shop line starts with a grape or a place as often as with a name.
    fromFront = false,
  ): Promise<CatalogRow[]> {
    const rows = await this.call<unknown[]>(
      "soolgyul_catalog_partial_matches",
      { target_query: query, target_limit: limit, first_word_held: fromFront },
    );
    return Array.isArray(rows) ? rows.filter(isRow) : [];
  }

  async otherNames(ids: readonly string[]): Promise<Map<string, string[]>> {
    const reads: Promise<unknown[]>[] = [];
    for (let start = 0; start < ids.length; start += IDS_A_READ) {
      const some = ids.slice(start, start + IDS_A_READ);
      reads.push(postgrestJson<unknown[]>(
        this.fetch_impl,
        `${this.supabase_url}/rest/v1/alcohol_items` +
          `?id=in.(${some.map(encodeURIComponent).join(",")})` +
          "&other_names=neq.%7B%7D&select=id,other_names",
        { headers: serviceRoleHeaders(this.service_role_key) },
        (code, message) =>
          new Error(`photo_drinks_other_names_${code}: ${message}`),
      ));
    }
    const names = new Map<string, string[]>();
    for (const row of (await Promise.all(reads)).flat()) {
      if (!isRow(row) || !Array.isArray(row.other_names)) continue;
      names.set(
        row.id,
        row.other_names.filter((name): name is string =>
          typeof name === "string"
        ),
      );
    }
    return names;
  }

  private call<T>(name: string, parameters: Record<string, unknown>) {
    return postgrestJson<T>(
      this.fetch_impl,
      `${this.supabase_url}/rest/v1/rpc/${name}`,
      {
        method: "POST",
        headers: serviceRoleHeaders(this.service_role_key),
        body: JSON.stringify(parameters),
      },
      (code, message) => new Error(`photo_drinks_${name}_${code}: ${message}`),
    );
  }
}

function isRow(value: unknown): value is CatalogRow {
  return !!value && typeof value === "object" &&
    typeof (value as Record<string, unknown>).id === "string";
}

function withoutMatchKind(row: CatalogRow): CatalogRow {
  const { match_kind: _kind, ...rest } = row;
  return rest as CatalogRow;
}
