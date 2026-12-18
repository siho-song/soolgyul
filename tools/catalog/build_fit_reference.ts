/**
 * Writes catalog/fit/<group>_reference.json: the bottles of one group as
 * the likeness verdict reads them. A liked bottle's 딱 맞음 line is drawn
 * against them (supabase/functions/_shared/taste_fit/likeness/line.ts), and
 * a bottle that states no cask is lent one from them (whisky_sheet.ts).
 * Only the facts a sheet is read from are kept, and of each maker only what
 * a sheet reads of it.
 *
 * refresh_fit_reference.ts reads the bottles from a project and is the way
 * the file is kept up with the catalog. This builds it from saved rows:
 *
 *   deno run --allow-read --allow-write tools/catalog/build_fit_reference.ts <group> <bottles.json> <makers.json> <YYYY-MM-DD>
 *
 * bottles.json  every public bottle of the group as the fit check reads it:
 *               [{ "bottle": FitBottle }] (the rows loadProducts gives)
 * makers.json   the group's producer_styles rows by producer key, each the
 *               row's style: { "<key>": { "peat": …, "house_casks": … } },
 *               or the same under "producers"
 */
import type { FitBottle } from "../../supabase/functions/_shared/taste_fit/fit_bottle.ts";
import type { ReferenceFile } from "../../supabase/functions/_shared/taste_fit/likeness/reference.ts";

/** The facts the file keeps of a bottle, as the fit check reads them. */
export type ReadBottle = Pick<
  FitBottle,
  | "name"
  | "style_key"
  | "region_key"
  | "producer"
  | "producer_key"
  | "processes"
  | "ingredients"
  | "abv"
  | "age_years"
  | "tags"
>;
type ReferenceBottle = ReferenceFile["bottles"][number];

/** What a sheet reads of a maker (likeness/sheet.ts, MakerFacts). */
const MAKER_FACTS = ["peat", "bottler", "house_casks"] as const;

const byText = (a: string, b: string) => a < b ? -1 : a > b ? 1 : 0;

/** The group's file. */
export const referencePath = (group: string) =>
  new URL(`../../catalog/fit/${group}_reference.json`, import.meta.url);

/**
 * The reference of these bottles: each bottle's facts with the empty ones
 * left out, by name, and what a sheet reads of each bottle's maker. Two
 * bottles of one name stand in the order of their facts, so the same
 * bottles always give the same file.
 */
export function fitReference(
  rows: readonly { bottle: ReadBottle }[],
  styles: Readonly<Record<string, Record<string, unknown> | null>>,
  readOn: string,
): ReferenceFile {
  const bottles = rows.map(({ bottle }) => {
    const row: ReferenceBottle = { name: bottle.name };
    if (bottle.style_key) row.style_key = bottle.style_key;
    if (bottle.region_key) row.region_key = bottle.region_key;
    if (bottle.producer_key) row.producer_key = bottle.producer_key;
    else if (bottle.producer) row.producer = bottle.producer;
    if (bottle.processes.length > 0) row.processes = [...bottle.processes];
    if (bottle.ingredients.length > 0) {
      row.ingredients = [...bottle.ingredients];
    }
    if (bottle.abv?.of === "bottle") row.abv = bottle.abv.percent;
    if (typeof bottle.age_years === "number") row.age_years = bottle.age_years;
    if (bottle.tags.length > 0) row.tags = bottle.tags.map((tag) => tag.key);
    return { row, text: JSON.stringify(row) };
  }).sort((a, b) =>
    a.row.name.localeCompare(b.row.name, "ko") || byText(a.text, b.text)
  ).map(({ row }) => row);

  const makers: Record<string, Record<string, unknown>> = {};
  for (const key of new Set(rows.map(({ bottle }) => bottle.producer_key))) {
    const style = key ? styles[key] : null;
    if (!key || !style) continue;
    const facts = Object.fromEntries(
      MAKER_FACTS.filter((fact) => style[fact] != null).map((
        fact,
      ) => [fact, style[fact]]),
    );
    if (Object.keys(facts).length > 0) makers[key] = facts;
  }
  return {
    read_on: readOn,
    makers: makers as ReferenceFile["makers"],
    bottles,
  };
}

const makerLine = ([key, facts]: [string, unknown]) =>
  `${JSON.stringify(key)}: ${JSON.stringify(facts)}`;
const makerLines = (reference: ReferenceFile) =>
  Object.entries(reference.makers).sort(([a], [b]) => a.localeCompare(b))
    .map(makerLine);

/** The file's text: a maker a line, then a bottle a line, so a change reads as its lines. */
export function referenceText(reference: ReferenceFile): string {
  const lines = (all: string[]) => all.map((line) => `    ${line}`).join(",\n");
  return `{\n  "read_on": ${JSON.stringify(reference.read_on)},\n` +
    `  "makers": {\n${lines(makerLines(reference))}\n  },\n` +
    `  "bottles": [\n${
      lines(reference.bottles.map((row) => JSON.stringify(row)))
    }\n  ]\n}\n`;
}

/**
 * How two references differ, the day they were read aside: the lines only
 * the first holds (`-`) and those only the second holds (`+`). The makers
 * come first, then the bottles by name, so a changed bottle's two lines
 * stand together, the old one above the new.
 */
export function referenceChanges(
  before: ReferenceFile,
  after: ReferenceFile,
): string[] {
  type Line = { of: string; text: string };
  const linesOf = (reference: ReferenceFile): Line[] => [
    ...Object.entries(reference.makers).map((maker) => ({
      of: ` ${maker[0]}`,
      text: `maker ${makerLine(maker)}`,
    })),
    ...reference.bottles.map((row) => ({
      of: row.name,
      text: JSON.stringify(row),
    })),
  ];
  const held = new Map<string, Line[]>();
  for (const line of linesOf(before)) {
    held.set(line.text, [...held.get(line.text) ?? [], line]);
  }
  const changes: (Line & { sign: "-" | "+" })[] = [];
  for (const line of linesOf(after)) {
    // The same line in both is no change: one of the first's is taken off.
    if (!held.get(line.text)?.pop()) changes.push({ ...line, sign: "+" });
  }
  for (const lines of held.values()) {
    for (const line of lines) changes.push({ ...line, sign: "-" });
  }
  return changes
    .sort((a, b) =>
      byText(a.of, b.of) || byText(b.sign, a.sign) || byText(a.text, b.text)
    )
    .map(({ sign, text }) => `${sign} ${text}`);
}

if (import.meta.main) {
  const [group, bottlesPath, makersPath, readOn] = Deno.args;
  if (!group || !bottlesPath || !makersPath || !readOn) {
    console.error(
      "usage: build_fit_reference.ts <group> <bottles.json> <makers.json> <YYYY-MM-DD>",
    );
    Deno.exit(1);
  }
  const rows = JSON.parse(await Deno.readTextFile(bottlesPath)) as {
    bottle: ReadBottle;
  }[];
  const read = JSON.parse(await Deno.readTextFile(makersPath));
  const reference = fitReference(rows, read.producers ?? read, readOn);
  await Deno.writeTextFile(referencePath(group), referenceText(reference));
  console.log(
    `${reference.bottles.length} bottles and ${
      Object.keys(reference.makers).length
    } makers of ${group}`,
  );
}
