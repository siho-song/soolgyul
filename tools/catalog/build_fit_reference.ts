/**
 * Rebuilds catalog/fit/<group>_reference.json: the bottles of one group as
 * the likeness verdict reads them, which a liked bottle's 딱 맞음 line is
 * drawn against (supabase/functions/_shared/taste_fit/likeness/line.ts).
 * Only the facts a sheet is read from are kept, and of each maker only what
 * a sheet reads of it.
 *
 *   deno run --allow-read --allow-write tools/catalog/build_fit_reference.ts <group> <bottles.json> <makers.json> <YYYY-MM-DD>
 *
 * bottles.json  every public bottle of the group as the fit check reads it:
 *               [{ "bottle": FitBottle }] (the rows loadProducts gives)
 * makers.json   the group's producer_styles rows by producer key, each the
 *               row's style: { "<key>": { "peat": …, "house_casks": … } },
 *               or the same under "producers"
 *
 * Rebuild it when the group's catalog has grown or changed much: the line
 * asks what share of the group lies near a bottle, not which bottles.
 */
type Bottle = {
  name: string;
  style_key: string | null;
  region_key?: string | null;
  producer: string | null;
  producer_key: string | null;
  processes: string[];
  ingredients: string[];
  abv: { of: string; percent: number } | null;
  age_years?: number | null;
  tags: { key: string }[];
};
/** What a sheet reads of a maker (likeness/sheet.ts, MakerFacts). */
const MAKER_FACTS = ["peat", "bottler", "house_casks"] as const;

const [group, bottlesPath, makersPath, readOn] = Deno.args;
if (!group || !bottlesPath || !makersPath || !readOn) {
  console.error(
    "usage: build_fit_reference.ts <group> <bottles.json> <makers.json> <YYYY-MM-DD>",
  );
  Deno.exit(1);
}
const rows = JSON.parse(await Deno.readTextFile(bottlesPath)) as {
  bottle: Bottle;
}[];
const read = JSON.parse(await Deno.readTextFile(makersPath));
const styles = (read.producers ?? read) as Record<
  string,
  Record<string, unknown> | null
>;

const bottles = rows.map(({ bottle }) => {
  const row: Record<string, unknown> = { name: bottle.name };
  if (bottle.style_key) row.style_key = bottle.style_key;
  if (bottle.region_key) row.region_key = bottle.region_key;
  if (bottle.producer_key) row.producer_key = bottle.producer_key;
  else if (bottle.producer) row.producer = bottle.producer;
  if (bottle.processes.length > 0) row.processes = bottle.processes;
  if (bottle.ingredients.length > 0) row.ingredients = bottle.ingredients;
  if (bottle.abv?.of === "bottle") row.abv = bottle.abv.percent;
  if (typeof bottle.age_years === "number") row.age_years = bottle.age_years;
  if (bottle.tags.length > 0) row.tags = bottle.tags.map((tag) => tag.key);
  return row;
}).sort((a, b) => String(a.name).localeCompare(String(b.name), "ko"));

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

const lines = (entries: [string, unknown][] | unknown[], keyed: boolean) =>
  entries.map((entry) =>
    keyed
      ? `    ${JSON.stringify((entry as [string, unknown])[0])}: ${
        JSON.stringify((entry as [string, unknown])[1])
      }`
      : `    ${JSON.stringify(entry)}`
  ).join(",\n");
await Deno.writeTextFile(
  new URL(`../../catalog/fit/${group}_reference.json`, import.meta.url),
  `{\n  "read_on": ${JSON.stringify(readOn)},\n  "makers": {\n${
    lines(
      Object.entries(makers).sort(([a], [b]) => a.localeCompare(b)),
      true,
    )
  }\n  },\n  "bottles": [\n${lines(bottles, false)}\n  ]\n}\n`,
);
console.log(
  `${bottles.length} bottles and ${
    Object.keys(makers).length
  } makers of ${group}`,
);
