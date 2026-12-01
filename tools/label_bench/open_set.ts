// The open set: photos of wine and whisky that Open Food Facts users posted
// (images CC BY-SA, data ODbL; each photo keeps its barcode), and of sake and
// Korean liquor from Wikimedia Commons (free licences; each photo keeps its
// file title), read on a Mac with the app's Vision settings at the app
// camera's size (`1280`) and at the size posted (`full`). Each bottle a
// person can name in a photo is answered: a catalog drink (`same`), another
// bottle of a producer the catalog has (`sibling`), or a drink the catalog
// lacks (`absent`). Photos are graded by quality (`상` every condition good,
// `하` at least one bad: back label, glare or a hidden name, a small or
// heavily blurred name).
//
// About 30% of the photos are check photos (`split`), kept apart by kind and
// answer, with every photo of one catalog drink on one side. Rules are worked
// out on the tune photos only; the check photos are scored but never opened
// one by one, so their scores say how a rule does on photos it was not made
// for. The shop photos (`shop`) are shelves and counters in shops,
// screenshots no larger than the app camera's size, so read once; they are
// checked only, like the check photos.
//
// Each group is scored the way a search that may meet an unknown bottle is:
// for photos of a catalog drink, how often it comes first, is among the
// candidates, is shown as sure, and how often another drink is; for photos of
// a drink the catalog lacks, how often a drink is shown as sure anyway; and
// of all the drinks shown as sure, how many the photo holds.
//
//   bunx deno run --allow-read tools/label_bench/open_set.ts
//       the scores by size, side and kind
//   … open_set.ts --photos wine/
//       each tune photo of a kind (or one photo id) as it came out
//   SB_URL=… SB_KEY=… … open_set.ts --record   (with --allow-write --allow-net --allow-env)
//       asks the catalog for searches the recording lacks
//   … --answers <file under data/>
//       replays (or records into) another recording, such as one of a
//       changed catalog
//   … --dump <file>
//       each photo's result as a line of JSON
import type { ReadLine } from "../../supabase/functions/_shared/label_find/layout.ts";
import {
  type LabelCatalog,
  type LabelFind,
  LabelSearchFailed,
  type PhotoSearch,
  searchCatalogByPhoto,
} from "../../supabase/functions/_shared/label_find/line_search.ts";
import {
  benchLines,
  benchName,
  DATA,
  readGzipJson,
  RecordedCatalog,
} from "./label_bench.ts";

/** One bottle a person can name in a photo. */
export type OpenBottle = {
  /** `same`, `sibling` or `absent`. */
  answer: string;
  /**
   * For `same`, the catalog drinks without their years it may be shown as:
   * one, or several when the photo cannot tell them apart.
   */
  names: string[];
};

/** One photo of the open set as one size of it read. */
export type OpenPhoto = {
  id: string;
  /** `wine`, `whisky`, `sake` or `korean_traditional`. */
  kind: string;
  /** `상`, `중` or `하`. */
  grade: string;
  /** `tune`, `check` or `shop`. */
  split: string;
  /** `1280` or `full`. */
  size: string;
  lines: ReadLine[];
  /** The registered bottle first. */
  bottles: OpenBottle[];
};

const known = (photo: OpenPhoto) =>
  photo.bottles.filter((bottle) => bottle.answer === "same");
const drinksOf = (photo: OpenPhoto) =>
  new Set(known(photo).flatMap((bottle) => bottle.names));

export async function loadOpenPhotos(): Promise<OpenPhoto[]> {
  const saved = await readGzipJson(new URL("open.json.gz", DATA)) as Record<
    string,
    Record<string, unknown>
  >;
  return Object.entries(saved).flatMap(([id, photo]) =>
    Object.entries(photo.reads as Record<string, unknown>).map((
      [size, reads],
    ) => ({
      id,
      kind: photo.kind as string,
      grade: photo.grade as string,
      split: photo.split as string,
      size,
      lines: benchLines(reads),
      bottles: (photo.bottles as string[][]).map(([answer, ...names]) => ({
        answer,
        names: names.map(benchName),
      })),
    }))
  );
}

/** How the registered bottle came out. */
export type OpenOutcome =
  | "top"
  | "candidate"
  | "wrong"
  | "none"
  /** Not in the catalog, and nothing shown as sure. */
  | "quiet"
  /** Not in the catalog, and another drink shown as sure. */
  | "claimed"
  | "failed";

const firstName = (find: LabelFind) =>
  benchName(find.search.matches[0].drink.name);

export class OpenResult {
  constructor(readonly photo: OpenPhoto, readonly found: PhotoSearch | null) {}

  get listed(): LabelFind[] {
    return this.found?.listed ?? [];
  }

  private shows(bottle: OpenBottle): boolean {
    return this.listed.some((find) => bottle.names.includes(firstName(find)));
  }

  private offers(bottle: OpenBottle): boolean {
    return this.listed.some((find) =>
      find.search.matches.slice(0, 5).some((drink) =>
        bottle.names.includes(benchName(drink.drink.name))
      )
    );
  }

  get outcome(): OpenOutcome {
    if (this.found === null) return "failed";
    const registered = this.photo.bottles[0];
    if (registered.answer !== "same") {
      return this.sureAndWrong > 0 ? "claimed" : "quiet";
    }
    if (this.shows(registered)) return "top";
    if (this.listed.length === 0) return "none";
    return this.offers(registered) ? "candidate" : "wrong";
  }

  /** Drinks shown as sure that the photo does not hold. */
  get sureAndWrong(): number {
    const drinks = drinksOf(this.photo);
    return this.listed.filter((find) =>
      find.search.sure && !drinks.has(firstName(find))
    ).length;
  }

  /** Drinks shown as sure. */
  get sureShown(): number {
    return this.listed.filter((find) => find.search.sure).length;
  }

  /** The registered bottle, a catalog drink, shown as sure. */
  get registeredSure(): boolean {
    const registered = this.photo.bottles[0];
    return registered.answer === "same" &&
      this.listed.some((find) =>
        find.search.sure && registered.names.includes(firstName(find))
      );
  }

  /** The bottles of the photo the catalog has shown first in a row. */
  get drinksShown(): number {
    return known(this.photo).filter((bottle) => this.shows(bottle)).length;
  }
}

export async function runOpenSet(
  catalog: LabelCatalog,
  photos: OpenPhoto[],
  progress?: (done: number) => Promise<void> | void,
): Promise<OpenResult[]> {
  const results: OpenResult[] = [];
  for (const photo of photos) {
    let found: PhotoSearch | null;
    try {
      found = await searchCatalogByPhoto(catalog, photo.lines);
    } catch (error) {
      if (!(error instanceof LabelSearchFailed)) throw error;
      found = null;
    }
    results.push(new OpenResult(photo, found));
    await progress?.(results.length);
  }
  return results;
}

const pct = (n: number, of: number) =>
  (of === 0 ? "-" : `${Math.round(100 * n / of)}%`).padStart(4);

/** The scores of one group of photos. */
export class OpenScore {
  known = 0;
  top = 0;
  candidate = 0;
  sureRight = 0;
  knownClaimed = 0;
  unknown = 0;
  unknownClaimed = 0;
  sureShown = 0;
  sureWrong = 0;
  failed = 0;

  constructor(readonly name: string, results: OpenResult[]) {
    for (const result of results) {
      if (result.photo.bottles[0].answer === "same") {
        this.known += 1;
        if (result.outcome === "top") this.top += 1;
        if (result.outcome === "candidate") this.candidate += 1;
        if (result.registeredSure) this.sureRight += 1;
        if (result.sureAndWrong > 0) this.knownClaimed += 1;
      } else {
        this.unknown += 1;
        if (result.sureAndWrong > 0) this.unknownClaimed += 1;
      }
      if (result.found === null) this.failed += 1;
      this.sureShown += result.sureShown;
      this.sureWrong += result.sureAndWrong;
    }
  }

  toString(): string {
    return `${this.name.padEnd(6)}` +
      ` 있는 술 ${String(this.known).padStart(3)}` +
      ` | 첫 줄 정답 ${pct(this.top, this.known)}` +
      ` | 후보 안 ${pct(this.candidate, this.known)}` +
      ` | 확신해서 맞힘 ${pct(this.sureRight, this.known)}` +
      ` | 다른 술로 확신 ${pct(this.knownClaimed, this.known)}` +
      ` || 없는 술 ${String(this.unknown).padStart(3)}` +
      ` | 잘못 받아들임 ${pct(this.unknownClaimed, this.unknown)}` +
      ` || 확신 정밀도 ${
        pct(this.sureShown - this.sureWrong, this.sureShown)
      }` +
      ` (${this.sureShown - this.sureWrong}/${this.sureShown})` +
      (this.failed === 0 ? "" : ` | 실패 ${this.failed}`);
  }
}

const KIND_NAMES: [string, string][] = [
  ["wine", "와인"],
  ["whisky", "위스키"],
  ["sake", "사케"],
  ["korean_traditional", "전통주"],
];

const SPLIT_NAMES: [string, string][] = [
  ["tune", "맞추기용"],
  ["check", "확인용"],
  ["shop", "매장 사진"],
];

/** The scores of one size and side, by kind, then of all kinds. */
export function scoreOpenSet(results: OpenResult[]): OpenScore[] {
  return [
    ...KIND_NAMES.map(([kind, name]) =>
      new OpenScore(name, results.filter((r) => r.photo.kind === kind))
    ),
    new OpenScore("전체", results),
  ];
}

function dumpLine(r: OpenResult): string {
  const lines = (find: LabelFind) => find.group.lines.map((l) => l.text);
  const names = (find: LabelFind) =>
    find.search.matches.slice(0, 5).map((d) => d.drink.name);
  return JSON.stringify({
    id: r.photo.id,
    size: r.photo.size,
    outcome: r.outcome,
    queries: r.found?.queries ?? null,
    listed: r.listed.map((find) => ({
      sure: find.search.sure,
      tied: find.search.tied,
      lines: lines(find),
      matches: names(find),
      explained: find.search.explained,
    })),
    // Found and not shown: neither the main drink nor sure.
    unlisted: (r.found?.finds ?? []).filter((find) => !r.listed.includes(find))
      .map((find) => ({ lines: lines(find), matches: names(find) })),
    groups: (r.found?.finds.length ?? 0) + (r.found?.unnamed.length ?? 0),
  });
}

if (import.meta.main) {
  const args = Deno.args;
  const answers = args.indexOf("--answers");
  const catalog = await RecordedCatalog.open(
    answers >= 0 ? args[answers + 1] : "open_answers.json.gz",
    args.includes("--record"),
  );
  let photos = await loadOpenPhotos();
  const only = args.indexOf("--photos");
  if (only >= 0) {
    const wanted = args[only + 1];
    photos = photos.filter((p) =>
      p.split === "tune" && `${p.kind}/${p.id}/${p.size}`.includes(wanted)
    );
  }
  const results = await runOpenSet(
    catalog,
    photos,
    catalog.record
      ? async (done) => {
        if (done % 100 !== 0) return;
        await catalog.save();
        console.error(`${done}/${photos.length}, calls ${catalog.asked}`);
      }
      : undefined,
  );
  if (catalog.record) await catalog.save();
  const dump = args.indexOf("--dump");
  if (dump >= 0) {
    await Deno.writeTextFile(args[dump + 1], results.map(dumpLine).join("\n"));
  }
  if (only >= 0) {
    for (const result of results) {
      const photo = result.photo;
      console.log(
        `${photo.kind}/${photo.id}/${photo.size} ${photo.grade} ${result.outcome}` +
          `  정답: ${
            photo.bottles.map((b) => b.names[0] ?? b.answer).join(", ")
          }` +
          `  보임: ${
            result.listed.map((find) =>
              `${find.search.matches[0].drink.name}${
                find.search.sure ? "!" : find.search.tied ? "?" : ""
              }`
            ).join(" | ")
          }`,
      );
    }
    Deno.exit(0);
  }
  for (const size of ["1280", "full"]) {
    for (const [split, splitName] of SPLIT_NAMES) {
      const side = results.filter((r) =>
        r.photo.size === size && r.photo.split === split
      );
      if (side.length === 0) continue;
      console.log(`\n── ${size} · ${splitName} ${side.length}장 ──`);
      for (const score of scoreOpenSet(side)) console.log(`${score}`);
      const multi = side.filter((r) =>
        r.photo.bottles.length > 1 && known(r.photo).length > 0
      );
      const drinks = multi.reduce((sum, r) => sum + known(r.photo).length, 0);
      const shown = multi.reduce((sum, r) => sum + r.drinksShown, 0);
      console.log(
        `여러 병 사진 ${multi.length}장: 목록에 있는 술 ${shown}/${drinks} 보임`,
      );
    }
  }
}
