// What the line search makes of the bench's photos (tools/label_bench): shop
// shelves, product photos and a wine list, as phones read them, with the
// catalog as it answered when recorded. Each number is what the search
// reaches now; a change that lowers one fails here, and one that raises one
// moves the number up with it.
import {
  type BenchScore,
  loadBenchPhotos,
  type PhotoResult,
  RecordedCatalog,
  runBench,
  scoreBench,
} from "../../../../tools/label_bench/label_bench.ts";

let ran: { scores: Map<string, BenchScore>; results: PhotoResult[] } | null =
  null;

async function bench() {
  if (ran === null) {
    const results = await runBench(
      await RecordedCatalog.open(),
      await loadBenchPhotos(),
    );
    ran = { scores: scoreBench(results), results };
  }
  return ran;
}

function atLeast(value: number, least: number, what: string) {
  if (value < least) throw new Error(`${what}: ${value} < ${least}`);
}

function atMost(value: number, most: number, what: string) {
  if (value > most) throw new Error(`${what}: ${value} > ${most}`);
}

Deno.test("label bench: a shelf photo lists the bottle it is of", async () => {
  const { scores } = await bench();
  const iphone = scores.get("shelf/iphone")!;
  if (iphone.read !== 23) throw new Error(`read ${iphone.read}`);
  atLeast(iphone.top, 16, "shelf/iphone top");
  atMost(iphone.wrong, 4, "shelf/iphone wrong");
  const android = scores.get("shelf/android")!;
  atLeast(android.top, 10, "shelf/android top");
  atMost(android.wrong, 8, "shelf/android wrong");
});

Deno.test("label bench: a product photo finds its bottle, and seldom lists another without asking", async () => {
  const { scores } = await bench();
  const bottles = scores.get("bottle/iphone")!;
  if (bottles.read !== 132) throw new Error(`read ${bottles.read}`);
  atLeast(bottles.top, 66, "bottle top");
  atMost(bottles.wrong, 21, "bottle wrong");
  atMost(bottles.sureAndWrong, 6, "bottle sure and wrong");
});

Deno.test("label bench: a wine list lists its entries", async () => {
  const { results } = await bench();
  const entries = new Map(
    results.filter((r) => r.photo.set === "menu").map((
      r,
    ) => [r.photo.device, r.entriesRight]),
  );
  atLeast(entries.get("iphone")!, 8, "menu iphone");
  atLeast(entries.get("android")!, 7, "menu android");
});
