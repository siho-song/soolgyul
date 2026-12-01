// Searches each cut-out object of a photo as a photo of its own (the object
// found by a detector, cut out and enlarged, then read) and keeps the drinks
// found, the one nearest the cut-out's middle first.
//
//   bunx deno run --allow-read --allow-write tools/label_bench/stage_search.ts \
//     <reads.json> <out.json> [--record] [--answers <file under data/>]
//   (--record also needs --allow-net --allow-env, SB_URL and SB_KEY)
import {
  type LabelFind,
  LabelSearchFailed,
  type PhotoSearch,
  searchCatalogByPhoto,
} from "../../supabase/functions/_shared/label_find/line_search.ts";
import { benchLines, RecordedCatalog } from "./label_bench.ts";

if (import.meta.main) {
  const args = Deno.args;
  const reads = JSON.parse(await Deno.readTextFile(args[0])) as Record<
    string,
    unknown[]
  >;
  const answers = args.indexOf("--answers");
  const catalog = await RecordedCatalog.open(
    answers >= 0 ? args[answers + 1] : "stage_answers.json.gz",
    args.includes("--record"),
  );
  const find = (found: LabelFind) => ({
    sure: found.search.sure,
    tied: found.search.tied,
    share: found.search.share,
    score: found.search.score,
    offCentre: found.group.offCentre,
    matches: found.search.matches.slice(0, 5).map((d) => d.drink.name),
  });
  const out: Record<string, unknown> = {};
  for (const [id, lines] of Object.entries(reads)) {
    if (lines.length === 0) continue;
    let found: PhotoSearch | null;
    try {
      found = await searchCatalogByPhoto(catalog, benchLines(lines));
    } catch (error) {
      if (!(error instanceof LabelSearchFailed)) throw error;
      found = null;
    }
    const main = found?.main ?? null;
    out[id] = found === null ? null : {
      main: main === null ? null : find(main),
      finds: found.finds.map(find),
    };
    if (Object.keys(out).length % 100 === 0) {
      if (catalog.record) await catalog.save();
      console.error(`${Object.keys(out).length}, calls ${catalog.asked}`);
    }
  }
  if (catalog.record) await catalog.save();
  await Deno.writeTextFile(args[1], JSON.stringify(out));
}
