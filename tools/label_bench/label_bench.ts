// Replays label photos through the server's label line search and grades
// what it finds. The photos are kept as what a phone read off them
// (`data/`), and the catalog as what it answered each search when recorded,
// so a run needs no network and gives the same scores until the code
// changes.
//
//   bunx deno run --allow-read tools/label_bench/label_bench.ts
//       the scores
//   … label_bench.ts --explain shelf/006/iphone
//       one photo: what was read, each drink found and why
//   … label_bench.ts --weights staple=0,known=0
//       the scores with some of the weights changed, to see what a weight is
//       worth before changing it in `score.ts`
//   SB_URL=… SB_KEY=… bunx deno run --allow-read --allow-write --allow-net
//     --allow-env tools/label_bench/label_bench.ts --record
//       also asks the catalog for searches the recording lacks, and keeps the
//       answers (needed after a change to which lines are searched); SB_KEY
//       is the project's secret key, since the row search the bench reads is
//       the server's alone
//
// `supabase/functions/_tests/label_find/label_bench_test.ts` runs the same
// scores as a test and fails when one falls below what it holds.
import type { Drink } from "../../supabase/functions/_shared/contract/api.g.ts";
import {
  type LabelCandidate,
  type LabelDrink,
  labelFactsFrom,
} from "../../supabase/functions/_shared/label_find/drink.ts";
import type { ReadLine } from "../../supabase/functions/_shared/label_find/layout.ts";
import {
  type LabelCatalog,
  type LabelFind,
  LabelSearchFailed,
  LINES_PER_CALL,
  type PhotoSearch,
  searchCatalogByPhoto,
} from "../../supabase/functions/_shared/label_find/line_search.ts";
import {
  LABEL_WEIGHTS,
  type LabelWeights,
  LINE_ANSWERS,
} from "../../supabase/functions/_shared/label_find/score.ts";

export const DATA = new URL("./data/", import.meta.url);

/** One photo as one device read it, and the drink it shows. */
export type BenchPhoto = {
  /** `shelf` (a bottle among others in a shop), `bottle` (a product photo of one bottle) or `menu` (a wine list). */
  set: string;
  id: string;
  device: string;
  lines: ReadLine[];
  /** The drinks the photo is of, by name without the year: one for a bottle, every entry for a menu. */
  truth: string[];
  /** The catalog has the drink; a photo of one it lacks should find none. */
  inCatalog: boolean;
  name: string;
};

/** Lines as the bench keeps them: `[text, left, top, width, height, confidence]`. */
export function benchLines(reads: unknown): ReadLine[] {
  return (reads as unknown[][]).map((read) => ({
    text: read[0] as string,
    left: read[1] as number,
    top: read[2] as number,
    width: read[3] as number,
    height: read[4] as number,
    confidence: read[5] as number,
  }));
}

const YEAR = /\s+(?:19|20)\d\d$/;

/** A catalog name without its year. */
export const benchName = (name: string) => name.trim().replace(YEAR, "");

async function readJson(file: string): Promise<Record<string, unknown>> {
  return JSON.parse(await Deno.readTextFile(new URL(file, DATA)));
}

export async function readGzipJson(url: URL): Promise<unknown> {
  const file = await Deno.open(url);
  const text = await new Response(
    file.readable.pipeThrough(new DecompressionStream("gzip")),
  ).text();
  return JSON.parse(text);
}

async function writeGzipJson(url: URL, value: unknown): Promise<void> {
  const zipped = await new Response(
    new Blob([JSON.stringify(value)]).stream().pipeThrough(
      new CompressionStream("gzip"),
    ),
  ).arrayBuffer();
  await Deno.writeFile(url, new Uint8Array(zipped));
}

/** Every photo of the bench, a photo once per device that read it. */
export async function loadBenchPhotos(): Promise<BenchPhoto[]> {
  const photos: BenchPhoto[] = [];
  const add = (set: string, id: string, photo: Record<string, unknown>) => {
    const truth = photo.truth;
    for (
      const [device, reads] of Object.entries(
        photo.reads as Record<string, unknown>,
      )
    ) {
      photos.push({
        set,
        id,
        device,
        lines: benchLines(reads),
        truth: (Array.isArray(truth) ? truth : [truth]).map((name) =>
          (name as string).trim().replace(YEAR, "")
        ),
        inCatalog: (photo.in_catalog as boolean | undefined) ?? true,
        name: `${set}/${id}/${device}`,
      });
    }
  };
  for (const [id, photo] of Object.entries(await readJson("shelf.json"))) {
    add("shelf", id, photo as Record<string, unknown>);
  }
  for (const [id, photo] of Object.entries(await readJson("bottles.json"))) {
    add("bottle", id, photo as Record<string, unknown>);
  }
  add("menu", "wine-list", await readJson("menu.json"));
  return photos;
}

/** A drink of the recording as the label search reads it. */
function recordedDrink(row: Record<string, unknown>): LabelDrink {
  const drink: Drink = {
    id: row.id as string,
    name: row.name_ko as string,
    name_en: (row.name_en as string | undefined) ?? null,
    category: "other",
    category_key: "",
    style_key: null,
    style_label: null,
    abv: (row.abv_percent as number | undefined) ?? null,
    country_code: (row.country_code as string | undefined) ?? null,
    region: null,
    photo_url: null,
  };
  return { drink, facts: labelFactsFrom(row.label_facts) };
}

const RECORDED_FIELDS = [
  "id",
  "name_ko",
  "name_en",
  "abv_percent",
  "country_code",
  "label_facts",
];

/**
 * The catalog as it answered when recorded: every label search by its line.
 * With [record], a line it lacks is asked of the catalog at `SB_URL` and kept.
 */
export class RecordedCatalog implements LabelCatalog {
  private readonly drinks: Record<string, unknown>[] = [];
  private readonly indexOf = new Map<string, number>();
  /** A line's drinks as indexes into [drinks]; `null` for a line the catalog failed to answer in time. */
  private readonly answers = new Map<string, number[] | null>();
  asked = 0;

  private constructor(
    readonly file: string,
    readonly record: boolean,
  ) {}

  static async open(
    file = "answers.json.gz",
    record = false,
  ): Promise<RecordedCatalog> {
    const catalog = new RecordedCatalog(file, record);
    let saved: Record<string, unknown>;
    try {
      saved = await readGzipJson(new URL(file, DATA)) as Record<
        string,
        unknown
      >;
    } catch (error) {
      if (error instanceof Deno.errors.NotFound) return catalog;
      throw error;
    }
    catalog.drinks.push(...saved.drinks as Record<string, unknown>[]);
    catalog.drinks.forEach((drink, index) =>
      catalog.indexOf.set(drink.id as string, index)
    );
    for (
      const [line, found] of Object.entries(
        saved.answers as Record<string, number[] | null>,
      )
    ) {
      catalog.answers.set(line, found);
    }
    return catalog;
  }

  async save(): Promise<void> {
    const lines = [...this.answers.keys()].sort();
    await writeGzipJson(new URL(this.file, DATA), {
      drinks: this.drinks,
      answers: Object.fromEntries(
        lines.map((line) => [line, this.answers.get(line)]),
      ),
    });
  }

  async byLines(queries: readonly string[]): Promise<LabelDrink[][]> {
    const missing = queries.filter((line) => !this.answers.has(line));
    if (missing.length > 0) {
      if (!this.record) {
        throw new Error(
          `no recorded answer for ${
            JSON.stringify(missing)
          }: run with --record`,
        );
      }
      await this.ask([...new Set(missing)]);
    }
    if (queries.some((line) => this.answers.get(line) === null)) {
      throw new LabelSearchFailed();
    }
    return queries.map((line) =>
      this.answers.get(line)!.slice(0, LINE_ANSWERS).map((index) =>
        recordedDrink(this.drinks[index])
      )
    );
  }

  byWords(): Promise<LabelCandidate[]> {
    throw new Error("the bench searches by lines only");
  }

  byPhotoVector(): Promise<Drink[]> {
    throw new Error("the bench searches by lines only");
  }

  private async ask(lines: string[]): Promise<void> {
    const base = Deno.env.get("SB_URL");
    const key = Deno.env.get("SB_KEY");
    if (!base || !key) throw new Error("--record needs SB_URL and SB_KEY");
    for (let start = 0; start < lines.length; start += LINES_PER_CALL) {
      await this.askBatch(
        lines.slice(start, start + LINES_PER_CALL),
        base,
        key,
      );
    }
  }

  private async askBatch(lines: string[], base: string, key: string) {
    for (let attempt = 0; attempt < 3; attempt++) {
      this.asked++;
      const response = await fetch(
        `${base}/rest/v1/rpc/soolgyul_search_alcohol_catalog_by_label`,
        {
          method: "POST",
          headers: {
            apikey: key,
            Authorization: `Bearer ${key}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({
            target_queries: lines,
            target_limit: LINE_ANSWERS,
          }),
        },
      );
      const body = await response.text();
      if (response.status !== 200) continue;
      const found: number[][] = lines.map(() => []);
      for (const row of JSON.parse(body) as Record<string, unknown>[]) {
        let index = this.indexOf.get(row.id as string);
        if (index === undefined) {
          this.drinks.push(Object.fromEntries(
            RECORDED_FIELDS.filter((field) =>
              row[field] !== null && row[field] !== undefined
            ).map((field) => [field, row[field]]),
          ));
          index = this.drinks.length - 1;
          this.indexOf.set(row.id as string, index);
        }
        found[(row.query_index as number) - 1].push(index);
      }
      lines.forEach((line, at) => this.answers.set(line, found[at]));
      return;
    }
    for (const line of lines) this.answers.set(line, null);
  }
}

const drinkName = (find: LabelFind) =>
  benchName(find.search.matches[0].drink.name);

/** How a photo's search came out. */
export type Outcome =
  /** The drink is the first of a row the photo lists. */
  | "top"
  /** The drink is among a listed row's candidates, not first. */
  | "candidate"
  /** Drinks are listed and none is the one. */
  | "wrong"
  /** Nothing is listed. */
  | "none"
  /** The search failed. */
  | "failed";

export class PhotoResult {
  constructor(
    readonly photo: BenchPhoto,
    /** `null` when the search failed. */
    readonly found: PhotoSearch | null,
  ) {}

  get listed(): LabelFind[] {
    return this.found?.listed ?? [];
  }

  get outcome(): Outcome {
    if (this.found === null) return "failed";
    const listed = this.listed;
    if (listed.length === 0) return "none";
    const truth = this.photo.truth[0];
    if (listed.some((find) => drinkName(find) === truth)) return "top";
    const among = listed.some((find) =>
      find.search.matches.slice(0, 5).some((drink) =>
        benchName(drink.drink.name) === truth
      )
    );
    return among ? "candidate" : "wrong";
  }

  /**
   * Rows listed without asking that are not the photo's drink. On a shelf a
   * neighbour's bottle is such a row and no mistake, so this counts for a
   * photo of one bottle only.
   */
  get sureAndWrong(): number {
    return this.listed.filter((find) =>
      find.search.sure && !this.photo.truth.includes(drinkName(find))
    ).length;
  }

  /** The menu entries found, each by the first drink of its row. */
  get entriesRight(): number {
    return this.photo.truth.filter((name) =>
      this.listed.some((find) => drinkName(find) === name)
    ).length;
  }
}

export async function runBench(
  catalog: LabelCatalog,
  photos: BenchPhoto[],
  weights: Readonly<LabelWeights> = LABEL_WEIGHTS,
): Promise<PhotoResult[]> {
  const results: PhotoResult[] = [];
  for (const photo of photos) {
    let found: PhotoSearch | null;
    try {
      found = await searchCatalogByPhoto(catalog, photo.lines, { weights });
    } catch (error) {
      if (!(error instanceof LabelSearchFailed)) throw error;
      found = null;
    }
    results.push(new PhotoResult(photo, found));
  }
  return results;
}

const OUTCOMES: Outcome[] = ["top", "candidate", "wrong", "none", "failed"];

/** The counts a change is judged by, one row per set and device. */
export class BenchScore {
  readonly photos: number;
  /** Photos the device read any text off. */
  readonly read: number;
  readonly outcomes: Record<Outcome, number>;
  readonly sureAndWrong: number;
  readonly rows: number;

  constructor(readonly name: string, results: PhotoResult[]) {
    const readable = results.filter((r) => r.photo.lines.length > 0);
    this.photos = results.length;
    this.read = readable.length;
    this.outcomes = Object.fromEntries(
      OUTCOMES.map((outcome) => [
        outcome,
        readable.filter((r) => r.outcome === outcome).length,
      ]),
    ) as Record<Outcome, number>;
    this.sureAndWrong = results.reduce((sum, r) => sum + r.sureAndWrong, 0);
    this.rows = results.reduce((sum, r) => sum + r.listed.length, 0);
  }

  get top() {
    return this.outcomes.top;
  }
  get candidate() {
    return this.outcomes.candidate;
  }
  get wrong() {
    return this.outcomes.wrong;
  }

  toString(): string {
    const pad = (value: number, width: number) => String(value).padStart(width);
    return `${this.name.padEnd(22)} 사진 ${pad(this.read, 3)}` +
      ` | 첫 줄 정답 ${pad(this.top, 3)}` +
      ` | 후보 안 ${pad(this.candidate, 2)} | 엉뚱한 술 ${pad(this.wrong, 2)}` +
      ` | 없음 ${pad(this.outcomes.none, 2)} | 실패 ${this.outcomes.failed}` +
      ` | 묻지 않고 틀림 ${pad(this.sureAndWrong, 2)}` +
      ` | 줄 수 평균 ${(this.rows / this.photos).toFixed(1)}`;
  }
}

/**
 * The bench's scores by set and device: `shelf/iphone` holds the shelf photos
 * whose drink the catalog has, `shelf-absent/…` those it lacks.
 */
export function scoreBench(results: PhotoResult[]): Map<string, BenchScore> {
  const groups = new Map<string, PhotoResult[]>();
  for (const result of results) {
    const photo = result.photo;
    if (photo.set === "menu") continue;
    const set = photo.inCatalog ? photo.set : `${photo.set}-absent`;
    const name = `${set}/${photo.device}`;
    groups.set(name, [...groups.get(name) ?? [], result]);
  }
  return new Map(
    [...groups].map(([name, group]) => [name, new BenchScore(name, group)]),
  );
}

function explain(result: PhotoResult): string {
  const { photo, found } = result;
  const out = [
    `${photo.name}  정답: ${photo.truth.join(", ")}`,
    `결과: ${
      photo.set === "menu"
        ? `${result.entriesRight}/${photo.truth.length}`
        : result.outcome
    }`,
  ];
  if (found === null) return [...out, "검색 실패"].join("\n");
  for (const find of [...found.finds, ...found.unnamed]) {
    const mark = found.listed.includes(find)
      ? "●"
      : found.finds.includes(find)
      ? "○"
      : "✗";
    out.push(
      "",
      `${mark} ${find.group.lines.map((line) => line.text).join(" / ")}`,
      `  sure=${find.search.sure} tied=${find.search.tied}` +
        ` main=${find === found.main} queries=${
          JSON.stringify(find.search.queries)
        }`,
      ...find.search.explained.map((line) => `  ${line}`),
    );
  }
  return out.join("\n");
}

/** The weights with those named in [changes] ("staple=0,known=0") set. */
function weightsWith(changes: string): LabelWeights {
  const weights: LabelWeights = { ...LABEL_WEIGHTS };
  for (const change of changes.split(",")) {
    const [name, value] = change.split("=");
    if (!(name in weights)) throw new Error(`no such weight: ${name}`);
    weights[name as keyof LabelWeights] = Number(value);
  }
  return weights;
}

if (import.meta.main) {
  const args = Deno.args;
  const catalog = await RecordedCatalog.open(
    "answers.json.gz",
    args.includes("--record"),
  );
  let photos = await loadBenchPhotos();
  const changed = args.indexOf("--weights");
  const weights = changed < 0 ? LABEL_WEIGHTS : weightsWith(args[changed + 1]);
  const only = args.indexOf("--explain");
  if (only >= 0) {
    photos = photos.filter((photo) => photo.name.startsWith(args[only + 1]));
    for (const result of await runBench(catalog, photos, weights)) {
      console.log(explain(result) + "\n");
    }
    Deno.exit(0);
  }
  const results = await runBench(catalog, photos, weights);
  if (catalog.record) {
    await catalog.save();
    console.error(`catalog calls: ${catalog.asked}`);
  }
  for (const score of scoreBench(results).values()) console.log(`${score}`);
  for (const result of results.filter((r) => r.photo.set === "menu")) {
    console.log(
      `${
        result.photo.name.padEnd(22)
      } 항목 ${result.entriesRight}/${result.photo.truth.length}` +
        ` | 줄 수 ${result.listed.length}`,
    );
  }
  if (args.includes("--photos")) {
    for (const result of results.filter((r) => r.photo.set !== "menu")) {
      if (result.photo.lines.length === 0) continue;
      console.log(
        `${result.photo.name} ${result.outcome} ${
          result.listed.map((find) =>
            `${find.search.matches[0].drink.name}${
              find.search.sure ? "!" : find.search.tied ? "?" : ""
            }`
          ).join(" | ")
        }`,
      );
    }
  }
}
