// The line search: which lines are searched, how a photo's lines split
// into labels and list entries, and what 94 labels read on a phone answer.
import scans from "../fixtures/label_scans.json" with { type: "json" };
import { rejects, same } from "../helpers/assert.ts";
import {
  labelPairQueries,
  labelProductName,
  labelSearchQueries,
  productNameQueries,
} from "../../_shared/label_find/queries.ts";
import {
  LabelSearchFailed,
  searchCatalogByLabel,
  searchCatalogByPhoto,
} from "../../_shared/label_find/line_search.ts";
import type { LabelDrink } from "../../_shared/label_find/drink.ts";
import { drink, FakeLabelCatalog, line } from "./helpers.ts";

const named = (name: string, nameEn: string | null = null) =>
  drink(name, name, nameEn);
const at = (
  text: string,
  left: number,
  top: number,
  { width = 0.3, height = 0.02 } = {},
) => line(text, { left, top, width, height });
const names = (drinks: LabelDrink[]) => drinks.map((one) => one.drink.name);

Deno.test("line search: keeps the naming lines in label order and drops the rest", () => {
  same(
    labelSearchQueries([
      "THE BALVENIE",
      "  12  ",
      "DoubleWood",
      "ALC. 40% VOL.",
      "700ml",
      "알코올 17도",
      "40%",
      "",
      "the balvenie",
      "Matured in two distinct casks and bottled by hand at the distillery.",
    ]),
    ["BALVENIE", "DoubleWood"],
  );
  same(
    labelSearchQueries([
      "Glenfiddich",
      "SINGLE MALT",
      "SCOTCH WHISKY",
      "AGED 12 YEARS",
      "Glen Grant Single Malt Scotch Whisky",
      "風の森",
      "純米大吟醸",
      "風の森 純米大吟醸",
      "日高見純米",
      "식품유형: 청주",
      "제품명: 닷사이 45",
    ]),
    ["Glenfiddich", "Glen Grant", "風の森", "日高見", "닷사이 45"],
  );
  same(
    labelSearchQueries([
      "BY APPOINTMENT TO HER MAJESTY THE QUEEN",
      "JOHN WALKER & SONS LIMITED, LONDON",
      "JOHNNIE WALKER",
      "수입원 (주)니혼슈코리아",
      "간바레 오또상(GANBARE TOUCHAN PACK)",
    ]),
    ["JOHNNIE WALKER", "간바레 오또상", "GANBARE TOUCHAN PACK"],
  );
  same(
    labelSearchQueries(["참이슬   후레쉬", "진로", "처음처럼"], { limit: 2 }),
    ["참이슬 후레쉬", "진로"],
  );
  // A dotted capital I lowers to a plain i, as the app's Dart lowered it.
  same(labelSearchQueries(["GLENLIVET", "WHİSKY"]), ["GLENLIVET"]);
});

Deno.test("line search: reads a back label's product name up to its next field", () => {
  const name = (text: string) => labelProductName(["경고", text]);
  same(
    name("1.제품명:그란츠 트리플우드 2.,식품유형:위스키 •반품 및 교환"),
    "그란츠 트리플우드",
  );
  same(
    name("제품명조니워커 블랙 레이블™에탄올 함량 40%"),
    "조니워커 블랙 레이블",
  );
  same(
    name("1 제품명:발베니12년 2, 식품유형:위스키 3업소명 및 소재지"),
    "발베니12년",
  );
  same(name("*제품명 :닷사이 준마이다이긴죠 45"), "닷사이 준마이다이긴죠 45");
  same(name("제품 명》 화요 25"), "화요 25");
  same(
    name(
      "제품명: 옐로우 테일 쉬라즈 YELLOW TAIL SHIRAZ / 식품의 유형 : 과실주",
    ),
    "옐로우 테일 쉬라즈 YELLOW TAIL SHIRAZ",
  );
  same(labelProductName(["제품명", "용기 상단 표기일까지"]), null);
  same(labelProductName(["품명", "제품 유형 청주"]), null);
  same(labelProductName(["Grants", "TRIPLE WOOD"]), null);
  same(labelProductName(["제품문의 02-123-4567"]), null);
  same(productNameQueries("칸티 모스카토 다스티 디오씨지"), [
    "칸티 모스카토 다스티 디오씨지",
    "칸티 모스카토 다스티",
  ]);
  same(productNameQueries("옐로우 테일 쉬라즈 YELLOW TAIL SHIRAZ"), [
    "옐로우 테일 쉬라즈 YELLOW TAIL SHIRAZ",
    "옐로우 테일 쉬라즈",
    "옐로우 테일 쉬라즈 YELLOW TAIL",
    "옐로우 테일",
  ]);
  same(labelPairQueries(["A1", "B2", "C3", "D4"]), [
    "A1 B2",
    "B2 C3",
    "C3 D4",
    "A1 C3",
    "B2 D4",
  ]);
});

Deno.test("line search: a label is searched by its largest line, alone and with each other line", async () => {
  const viuCabernet = named(
    "뷰 마넨 싱글 빈야드 까베르네 소비뇽",
    "Viu Manent Single Vineyard Cabernet Sauvignon",
  );
  const viuMalbec = named(
    "뷰 마넨 싱글 빈야드 말벡",
    "Viu Manent Single Vineyard Malbec",
  );
  const hahn = named("한 까베르네 소비뇽", "Hahn Cabernet Sauvignon");
  const catalog = new FakeLabelCatalog({
    "VIU MANENT": [viuMalbec],
    "VIU MANENT CABERNET SAUVIGNON": [viuCabernet],
    "CABERNET SAUVIGNON": [hahn],
  });
  const found = await searchCatalogByPhoto(catalog, [
    // A neck sticker above the label is read first.
    at("JAMESSUCKLING.COM", 0.40, 0.05, { width: 0.2, height: 0.012 }),
    at("CABERNET SAUVIGNON", 0.34, 0.54, { width: 0.32 }),
    at("SINGLE VINEYARD", 0.36, 0.50, { width: 0.28 }),
    at("VIU MANENT", 0.30, 0.40, { width: 0.4, height: 0.06 }),
  ]);
  same(found.finds.map((find) => find.search.matches[0].drink.name), [
    viuCabernet.drink.name,
  ]);
  same(names(found.finds[0].search.matches), [
    viuCabernet.drink.name,
    viuMalbec.drink.name,
  ]);

  const grapeAlone = await searchCatalogByPhoto(
    new FakeLabelCatalog({ "CABERNET SAUVIGNON": [hahn] }),
    [at("CABERNET SAUVIGNON", 0.3, 0.5)],
  );
  same(grapeAlone.finds, [], "a grape alone names no drink");
  same(grapeAlone.queries, ["CABERNET SAUVIGNON"]);
});

Deno.test("line search: a menu is searched a line at a time, without its prices, and a name in two languages is one entry", async () => {
  const duckhorn = named(
    "덕혼 디코이 까베르네 소비뇽",
    "Duckhorn Decoy Cabernet Sauvignon",
  );
  const oyster = named(
    "오이스터 베이 소비뇽 블랑",
    "Oyster Bay Sauvignon Blanc",
  );
  const clicquot = named(
    "뵈브 클리코 옐로우 라벨 브뤼",
    "Veuve Clicquot Yellow Label Brut",
  );
  const catalog = new FakeLabelCatalog({
    "덕혼 디코이 까베르네 소비뇽": [duckhorn],
    "Duckhorn Decoy Cabernet Sauvignon 미국": [duckhorn],
    "오이스터 베이 쇼비뇽 블랑": [oyster],
    "Oyster Bay Sauvignon 뉴질랜드": [oyster],
    "뵈브 클리코 옐로우 라벨": [clicquot],
    "Veuve Clicquot Yellow Label 프랑스": [clicquot],
  });
  const found = await searchCatalogByPhoto(catalog, [
    at("WINE LIST", 0.35, 0.10, { height: 0.04 }),
    at("- 덕혼 디코이 까베르네 소비뇽 B 89.0", 0.21, 0.20, { width: 0.5 }),
    at("Duckhorn Decoy Cabernet Sauvignon, 미국)", 0.23, 0.225),
    at("- 오이스터 베이 쇼비뇽 블랑", 0.21, 0.28),
    at("Oyster Bay Sauvignon Blanc, 뉴질랜드)", 0.23, 0.305),
    at("- 뵈브 클리코 옐로우 라벨", 0.21, 0.36),
    at("Veuve Clicquot Yellow Label, 프랑스)", 0.23, 0.385),
    at("B 45.0 / G 10.0", 0.72, 0.28, { width: 0.12 }),
  ]);
  same(found.finds.map((find) => find.search.matches[0].drink.name), [
    duckhorn.drink.name,
    oyster.drink.name,
    clicquot.drink.name,
  ]);
  same(found.finds.every((find) => find.group.listEntry), true);
  same(found.finds[0].group.lines.length, 2);
  same(catalog.lineCalls.flat().some((query) => query.includes("89")), false);
});

Deno.test("line search: one label whose search failed leaves the others to show, and all failing fails", async () => {
  const makers = named("메이커스 마크", "Maker's Mark");
  const catalog = new FakeLabelCatalog(
    { "Maker's Mark": [makers] },
    [],
    0,
    new Set(["TEACHERS"]),
  );
  const lines = [
    at("Maker's Mark", 0.05, 0.30, { width: 0.3, height: 0.05 }),
    at("TEACHERS", 0.60, 0.30, { width: 0.3, height: 0.05 }),
  ];
  const found = await searchCatalogByPhoto(catalog, lines);
  same(names(found.finds.map((find) => find.search.matches[0])), [
    makers.drink.name,
  ]);
  await rejects(
    () => searchCatalogByPhoto(catalog, lines.slice(1)),
    new LabelSearchFailed().message,
  );
});

// What the phone's reader made of 94 label photos, front and back of fifty
// bottles, with what the catalog answered each search then.
Deno.test("line search: label photos read on a phone answer the drink they did", async () => {
  const catalog = new FakeLabelCatalog(
    Object.fromEntries(
      Object.entries(scans.catalog as Record<string, (string | null)[][]>).map((
        [query, rows],
      ) => [query, rows.map(([name, nameEn]) => named(name!, nameEn))]),
    ),
  );
  for (const scan of scans.scans) {
    const found = await searchCatalogByLabel(catalog, scan.lines);
    same(
      found.matches[0]?.drink.name ?? null,
      scan.first ?? null,
      scan.label,
    );
  }
});
