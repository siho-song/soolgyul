/**
 * The reference bottles of a group: the group's catalog as it stood on one
 * day, kept as the facts a sheet is read from (catalog/fit, rebuilt from
 * production by tools/catalog/refresh_fit_reference.ts after the catalog
 * changes there). A liked bottle's 딱 맞음 line is drawn against them
 * (line.ts): how many bottles lie as near to it as the one asked about.
 *
 * The file holds facts, not sheets, so the sheets are always what today's
 * reader makes of them. They are made once, when a line is first asked for.
 */
import whisky from "../../../../../catalog/fit/whisky_reference.json" with {
  type: "json",
};
import type { MakerFacts, Sheet, SheetBottle } from "./sheet.ts";

/** A reference bottle as the file writes it: empty facts are left out. */
type ReferenceBottle = {
  name: string;
  style_key?: string;
  region_key?: string;
  /** The maker's name, where the catalog links the bottle to no maker's key. */
  producer?: string;
  producer_key?: string;
  processes?: string[];
  ingredients?: string[];
  /** The bottle's own strength. */
  abv?: number;
  age_years?: number;
  tags?: string[];
};

export type ReferenceFile = {
  read_on: string;
  /** What a sheet reads of each maker, by the maker's key. */
  makers: Record<string, MakerFacts>;
  bottles: ReferenceBottle[];
};

export const WHISKY_REFERENCE = whisky as unknown as ReferenceFile;

/** A reader of the file's bottles as sheets, made on the first call and kept. */
export function referenceSheets(
  file: ReferenceFile,
  sheet: (bottle: SheetBottle, maker: MakerFacts | null) => Sheet,
): () => readonly Sheet[] {
  let made: readonly Sheet[] | null = null;
  return () =>
    made ??= file.bottles.map((row) =>
      sheet(
        {
          name: row.name,
          style_key: row.style_key ?? null,
          region_key: row.region_key ?? null,
          producer: row.producer ?? null,
          producer_key: row.producer_key ?? null,
          processes: row.processes ?? [],
          ingredients: row.ingredients ?? [],
          abv: typeof row.abv === "number"
            ? { of: "bottle", percent: row.abv }
            : null,
          age_years: row.age_years ?? null,
          tags: (row.tags ?? []).map((key) => ({ key })),
        },
        (row.producer_key && file.makers[row.producer_key]) || null,
      )
    );
}
