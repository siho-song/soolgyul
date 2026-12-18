/**
 * Rebuilds catalog/fit/<group>_reference.json from a project's catalog:
 * reads every published bottle of the group as the fit check reads a bottle
 * and writes the file build_fit_reference.ts describes.
 *
 * The likeness verdict draws a liked bottle's 딱 맞음 line against this file
 * and lends a bottle that states no cask the casks of the bottles in it. It
 * reads neither from the database. So a fact filled in the catalog (a cask,
 * peat, a region, a maker, a new bottle) reaches other bottles' verdicts
 * only once it is live on production, this has rebuilt the file from
 * production, and the functions that import the file are deployed again.
 * Run it after every live change of the group's catalog.
 *
 *   SUPABASE_URL=… SUPABASE_SERVICE_ROLE_KEY=… \
 *     deno run --allow-env --allow-net --allow-read --allow-write \
 *     tools/catalog/refresh_fit_reference.ts <group> [--dry-run] [--keep <folder>]
 *
 * --dry-run  prints how the file would change and writes nothing
 * --keep     also saves what was read, with the bottles' ids and the makers'
 *            rows, as <folder>/<group>_<YYYY-MM-DD>.json: a later
 *            measurement compares a bottle before and after it was filled
 *
 * The group's name is its catalog category's key. A read that gives fewer
 * bottles than it listed writes nothing.
 */
import { serviceRest } from "../../supabase/functions/_shared/database/service_rest.ts";
import { producerRow } from "../../supabase/functions/_shared/record_reading/dictionary/dictionary.ts";
import { readAllPages } from "../../supabase/functions/_shared/supabase.ts";
import type { ReferenceFile } from "../../supabase/functions/_shared/taste_fit/likeness/reference.ts";
import { SupabaseTasteFitRepository } from "../../supabase/functions/_shared/taste_fit/repository.ts";
import {
  fitReference,
  referenceChanges,
  referencePath,
  referenceText,
} from "./build_fit_reference.ts";

/** How many changed lines a run prints before it only counts the rest. */
const LINES_SHOWN = 40;

function stop(message: string): never {
  console.error(message);
  Deno.exit(1);
}

const [group, ...flags] = Deno.args;
if (!group || group.startsWith("--")) {
  stop(
    "usage: refresh_fit_reference.ts <group> [--dry-run] [--keep <folder>]",
  );
}
const dryRun = flags.includes("--dry-run");
const keep = flags.includes("--keep")
  ? flags[flags.indexOf("--keep") + 1]
  : null;
if (keep === undefined || keep?.startsWith("--")) stop("--keep needs a folder");
const url = Deno.env.get("SUPABASE_URL") ?? stop("SUPABASE_URL is not set");
const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ??
  stop("SUPABASE_SERVICE_ROLE_KEY is not set");
const project = new URL(url).host;

const rest = serviceRest(url, key);
const categories = await rest<{ id: string }[]>(
  `alcohol_categories?category_key=eq.${encodeURIComponent(group)}&select=id`,
);
if (categories.length !== 1) stop(`${project} has no category ${group}`);
// A wine's vintages are rows under it, not bottles of their own.
const listed = await readAllPages((page) =>
  rest<{ id: string }[]>(
    `alcohol_items?alcohol_category_id=eq.${categories[0].id}` +
      "&publish_status=eq.published&wine_item_id=is.null" +
      "&select=id&order=id.asc" + page,
  )
);
const ids = [...new Set(listed.map((row) => row.id))];
console.log(`${project}: ${ids.length} published bottles of ${group}`);

const rows = await new SupabaseTasteFitRepository(url, key).loadProducts(ids);
if (rows.length !== ids.length) {
  stop(`read ${rows.length} of ${ids.length} bottles: nothing written`);
}
// Reading the bottles handed their makers' rows to the dictionary.
const makers = Object.fromEntries(
  [...new Set(rows.map((row) => row.bottle.producer_key))]
    .flatMap((maker) => maker ? [[maker, producerRow(group, maker)]] : []),
);
const readOn = new Date().toISOString().slice(0, 10);
const reference = fitReference(rows, makers, readOn);

if (keep) {
  await Deno.mkdir(keep, { recursive: true });
  const kept = `${keep}/${group}_${readOn}.json`;
  await Deno.writeTextFile(
    kept,
    JSON.stringify({
      read_on: readOn,
      project,
      bottles: rows.map(({ id, bottle }) => ({ id, bottle })),
      makers,
    }),
  );
  console.log(`kept as read: ${kept}`);
}

const path = referencePath(group);
const file = await Deno.readTextFile(path).then(
  (text) => JSON.parse(text) as ReferenceFile,
  () => null,
);
const changes = referenceChanges(
  file ?? { read_on: "", makers: {}, bottles: [] },
  reference,
);
const count = (sign: string, of: (line: string) => boolean) =>
  changes.filter((line) => line.startsWith(sign) && of(line)).length;
const maker = (line: string) => line.slice(2).startsWith("maker ");
const bottle = (line: string) => !maker(line);
console.log(
  file
    ? `the file, read on ${file.read_on}: ${file.bottles.length} bottles, ` +
      `${Object.keys(file.makers).length} makers`
    : "no file yet",
);
console.log(
  `the project today: ${reference.bottles.length} bottles, ` +
    `${Object.keys(reference.makers).length} makers`,
);
console.log(
  `bottle lines: ${count("-", bottle)} only in the file, ` +
    `${count("+", bottle)} only in the project; maker lines: ` +
    `${count("-", maker)} only in the file, ${
      count("+", maker)
    } only in the project`,
);
for (const line of changes.slice(0, LINES_SHOWN)) console.log(line);
if (changes.length > LINES_SHOWN) {
  console.log(`… ${changes.length - LINES_SHOWN} more lines`);
}

if (changes.length === 0) {
  console.log("the file already holds the project's bottles: nothing written");
} else if (dryRun) {
  console.log("dry run: nothing written");
} else {
  await Deno.writeTextFile(path, referenceText(reference));
  console.log(`written: catalog/fit/${group}_reference.json`);
}
