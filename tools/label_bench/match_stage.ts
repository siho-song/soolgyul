// Runs the label match (supabase/functions/_shared/label_find/match.ts) on
// read units whose catalog answers were recorded: each unit's read lines,
// what the line search made of it, and the rows the label word search
// answered (match/ask_db.py). Writes what the match decided for each unit,
// for match/grade.py.
//
//   bunx deno run --allow-read --allow-write tools/label_bench/match_stage.ts \
//     [units.json.gz] [rows.json.gz] [out.json]
//
// By default the units of data/match_units.json.gz, the rows of
// match/.cache/rows.json.gz and match/.cache/port_out.json.
//
// A unit is {"id", "set": "one" | "cut", "lines": [[text, left, top, width,
// height, confidence]], "app": [{"names", "first", "sure", "tied"}]}; the
// rows are {unit id: [row as the search function answers it]}.
import type { LabelCandidate } from "../../supabase/functions/_shared/label_find/drink.ts";
import { labelFactsFrom } from "../../supabase/functions/_shared/label_find/drink.ts";
import {
  drinkOfName,
  type LineFind,
  rankLabelMatch,
} from "../../supabase/functions/_shared/label_find/match.ts";
import { benchLines, readGzipJson } from "./label_bench.ts";

/** A row of the word search as the label match reads it. */
export function candidateOf(row: Record<string, unknown>): LabelCandidate {
  return {
    drink: {
      drink: {
        id: row.id as string,
        name: row.name_ko as string,
        name_en: (row.name_en as string | undefined) ?? null,
        category: "other",
        category_key: row.category_key as string,
        style_key: null,
        style_label: null,
        abv: (row.abv_percent as number | undefined) ?? null,
        country_code: null,
        region: null,
        photo_url: null,
      },
      facts: labelFactsFrom(row.label_facts),
    },
    kind: row.category_key as string,
    nameRarity: new Map(
      Object.entries((row.name_rarity ?? {}) as Record<string, number>),
    ),
    found: row.found as number,
  };
}

type Unit = {
  id: string;
  set: string;
  lines: unknown;
  app?: { names: string[]; first?: boolean; sure?: boolean; tied?: boolean }[];
};

if (import.meta.main) {
  const here = new URL("./", import.meta.url);
  const arg = (index: number, fallback: string) =>
    Deno.args.length > index
      ? new URL(Deno.args[index], `file://${Deno.cwd()}/`)
      : new URL(fallback, here);
  const units = await readGzipJson(
    arg(0, "data/match_units.json.gz"),
  ) as Unit[];
  const rows = await readGzipJson(
    arg(1, "match/.cache/rows.json.gz"),
  ) as Record<string, Record<string, unknown>[]>;
  const out: Record<string, unknown> = {};
  const started = Date.now();
  for (const unit of units) {
    const lineFinds: LineFind[] = unit.set === "cut"
      // A cut-out is not line-searched (fold.py line_finds).
      ? []
      : (unit.app ?? []).map((find) => ({
        names: find.names,
        first: find.first === true,
        sure: find.sure === true,
        tied: find.tied === true,
      }));
    const match = rankLabelMatch(
      benchLines(unit.lines),
      (rows[unit.id] ?? []).map(candidateOf),
      { lineFinds, cut: unit.set === "cut" },
    );
    out[unit.id] = {
      state: match.state,
      sureness: match.sureness,
      drinks: match.drinks.slice(0, 5).map((d) => drinkOfName(d.drink.name)),
    };
  }
  console.error(
    `${units.length} units, ${(Date.now() - started) / units.length} ms a unit`,
  );
  await Deno.writeTextFile(
    arg(2, "match/.cache/port_out.json"),
    JSON.stringify(out),
  );
}
