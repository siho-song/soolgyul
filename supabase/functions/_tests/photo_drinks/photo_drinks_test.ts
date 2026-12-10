import { assertEquals } from "jsr:@std/assert@1";
import {
  type CatalogRow,
  type PhotoDrinkCatalog,
  SupabasePhotoDrinkCatalog,
} from "../../_shared/photo_drinks/catalog.ts";
import {
  drinksToPick,
  type DrinkToPick,
  linesAsRead,
  listInstruction,
  type NamedDrink,
  type PhotoDrinkModel,
  PhotoDrinkModelUnavailable,
  picksFrom,
} from "../../_shared/photo_drinks/model.ts";
import {
  drinkByName,
  findPhotoDrinks,
  inScriptCatalogLacks,
  nameToSearch,
  nameWordsSaid,
  shownName,
  wrappedNamesJoined,
} from "../../_shared/photo_drinks/service.ts";
import {
  ALBUM_LIST_LINES,
  findAlbumDrinks,
} from "../../_shared/photo_drinks/album.ts";
import type { PhotoCheck } from "../../_shared/label_find/find.ts";
import { handlePhotoDrinksRequest } from "../../photo-drinks/index.ts";
import type { FitListRow } from "../../_shared/contract/api.g.ts";
import { judgeBy, JUDGMENT, MemoryFitListStore } from "../fit_list/fakes.ts";
import { candidate, FakeLabelCatalog, line } from "../label_find/helpers.ts";

const USAGE = { input_tokens: 1000, output_tokens: 100 };

function row(name: string): CatalogRow {
  return {
    id: `id-${name}`,
    name_ko: name,
    name_en: null,
    style_label: "와인",
    abv_percent: 13,
  };
}

/** The line of a photo every test catalog finds a drink in. */
const DRINK_LINE = "닷사이 준마이 다이긴죠";

/**
 * A catalog that answers each query from [names] and [words], exactly when
 * [exact] names it; [others] are the other names its drinks go by, by the
 * drink's name.
 */
function catalogOf(
  names: Record<string, string[]>,
  words: Record<string, string[]> = {},
  exact: string[] = [],
  others: Record<string, string[]> = {},
): PhotoDrinkCatalog & { asked: string[] } {
  const asked: string[] = [];
  return {
    asked,
    byName: (query) => {
      asked.push(`name ${query}`);
      return Promise.resolve({
        rows: (names[query] ?? []).map(row),
        exact: exact.includes(query),
      });
    },
    byWords: (query) => {
      asked.push(`words ${query}`);
      const said = query.startsWith(DRINK_LINE) ? [DRINK_LINE] : [];
      return Promise.resolve((words[query] ?? said).map(row));
    },
    otherNames: (ids) =>
      Promise.resolve(
        new Map(
          Object.entries(others)
            .map(([name, goesBy]): [string, string[]] => [
              `id-${name}`,
              goesBy,
            ])
            .filter(([id]) => ids.includes(id)),
        ),
      ),
  };
}

/** A model that lists [drinks] and picks by [pick] (the drink's name to its pick); `null` fails the picking. */
function modelSaying(
  drinks: NamedDrink[],
  pick: ((drink: DrinkToPick) => number) | null,
): PhotoDrinkModel & { asked: DrinkToPick[][]; read: string[][] } {
  const asked: DrinkToPick[][] = [];
  const read: string[][] = [];
  return {
    asked,
    read,
    listDrinks: (lines, kind) => {
      read.push([kind, ...lines.map((line) => line.text)]);
      return Promise.resolve({ drinks, usage: USAGE });
    },
    pickCandidates: (question) => {
      asked.push([...question]);
      return pick === null
        ? Promise.reject(new PhotoDrinkModelUnavailable("api_529"))
        : Promise.resolve({ picks: question.map(pick), usage: USAGE });
    },
  };
}

const LINE = [{ text: DRINK_LINE, left: 0.1, top: 0.1 }];

Deno.test("a printed name is searched without the tags, volume and marks a list adds", () => {
  const cases: Array<[string, string, string]> = [
    [
      "[블프특가][세금포함] 닷사이 준마이 다이긴죠 39",
      "닷사이 준마이 다이긴죠 39",
      "닷사이 준마이 다이긴죠 39",
    ],
    ["돔 페리뇽 블랑 2012 750ml", "돔 페리뇽 블랑 2012", "돔 페리뇽 블랑"],
    [
      "Macallan 12 Years Old Sherry Oak / Triple Cask",
      "Macallan 12 Sherry Oak",
      "Macallan 12 Sherry Oak",
    ],
    ["Glenfarclas 105 (CS) 70cl", "Glenfarclas 105", "Glenfarclas 105"],
    [
      "야마자키 12y, 싱글 몰트",
      "야마자키 12 싱글 몰트",
      "야마자키 12 싱글 몰트",
    ],
  ];
  for (const [printed, withYear, withoutYear] of cases) {
    assertEquals(nameToSearch(printed), withYear, printed);
    assertEquals(nameToSearch(printed, false), withoutYear, printed);
  }
  // A member reads the name as printed, tags and volume left out.
  assertEquals(
    shownName("[블프특가][세금포함] 닷사이 준마이 다이긴죠 39 720ml"),
    "닷사이 준마이 다이긴죠 39",
  );
  assertEquals(shownName("Glenfarclas 105 (CS) 70cl"), "Glenfarclas 105 (CS)");
  assertEquals(shownName("쿠보타 만 # 720ml"), "쿠보타 만");
  assertEquals(shownName("시그나토리 에디션 #11"), "시그나토리 에디션 #11");
});

Deno.test("the questions show the lines in reading order and take only a drink's own candidates", () => {
  assertEquals(
    linesAsRead([
      { text: "₩39,000", left: 0.8, top: 0.301 },
      { text: "닷사이 39", left: 0.2, top: 0.3 },
      { text: "장바구니", left: 0.1, top: 0.05 },
    ]),
    "x=0.10 y=0.05 | 장바구니\nx=0.20 y=0.30 | 닷사이 39\nx=0.80 y=0.30 | ₩39,000",
  );
  assertEquals(
    drinksToPick([{
      name: "Dassai 39",
      other: "닷사이 39",
      candidates: ["a", "b"],
    }]),
    "drink 1: Dassai 39 (닷사이 39)\n  1a. a\n  1b. b",
  );
  // "2=1b" names the first drink's candidate: no answer for the second.
  assertEquals(picksFrom("1=1b\n2=1b\n3=0\n9=9a", 3), [2, 0, 0]);
});

Deno.test("a drink one candidate is named as, or the name search names alone and exactly, is taken without asking the model", async () => {
  const catalog = catalogOf(
    {
      // A shop's shorter name, which the search still names alone.
      "몬테스 알파 까베르네": ["몬테스 알파 카베르네 소비뇽"],
      "돔 페리뇽 블랑 2012": [],
      "돔 페리뇽 블랑": [],
      "닷사이 39": ["닷사이 39", "닷사이 39 하나비에"],
    },
    { "돔 페리뇽 블랑 2012": ["돔 페리뇽 2012", "돔 페리뇽 1973"] },
    ["몬테스 알파 까베르네", "닷사이 39"],
  );
  const model = modelSaying(
    [
      { name: "몬테스 알파 까베르네 750ml", other: "" },
      { name: "돔 페리뇽 블랑 2012", other: "" },
      { name: "닷사이 39", other: "" },
      { name: "모르는 술", other: "" },
    ],
    (drink) => drink.name === "돔 페리뇽 블랑 2012" ? 1 : 0,
  );
  const { drinks, trace } = await findPhotoDrinks(catalog, model, LINE, "cart");
  assertEquals(
    drinks.map((drink) => [drink.name, drink.drink?.name_ko ?? null]),
    [
      ["몬테스 알파 까베르네", "몬테스 알파 카베르네 소비뇽"],
      ["돔 페리뇽 블랑 2012", "돔 페리뇽 2012"],
      // Of two exact answers the one named just so.
      ["닷사이 39", "닷사이 39"],
      ["모르는 술", null],
    ],
  );
  // A drink with no candidate is not asked about either.
  assertEquals(
    model.asked.map((question) => question.map((drink) => drink.name)),
    [["돔 페리뇽 블랑 2012"]],
  );
  assertEquals(model.asked[0][0].candidates, [
    "돔 페리뇽 2012 |  | 와인 | 13%",
    "돔 페리뇽 1973 |  | 와인 | 13%",
  ]);
  assertEquals(trace, {
    lines: 1,
    names_a_drink: true,
    listed: 4,
    by_name: 1,
    by_search: 1,
    asked: 1,
    found: 3,
    input_tokens: 2000,
    output_tokens: 200,
  });
});

Deno.test("a printed name is one candidate's own name, or the name its market sells it under, and never a brand's", () => {
  const named = (
    name_ko: string,
    name_en: string | null = null,
  ): CatalogRow => ({ ...row(name_ko), name_en });
  const plain = named("글렌피딕 12년", "Glenfiddich 12 Year Old");
  const finish = named("글렌피딕 12년 셰리 캐스크 피니시");
  const none = new Map<string, string[]>();
  // The age's word, the article and the spacing are the list's.
  for (
    const printed of [
      "글렌피딕 12",
      "Glenfiddich 12y",
      "The Glenfiddich 12 Years Old 700ml",
    ]
  ) {
    assertEquals(drinkByName(printed, [finish, plain], none), plain, printed);
  }
  assertEquals(drinkByName("글렌피딕", [finish, plain], none), null);
  assertEquals(drinkByName("글렌피딕 12 셰리", [finish, plain], none), null);
  // Two rows of one name are two bottles to choose from.
  assertEquals(
    drinkByName("글렌피딕 12", [plain, named("글렌피딕 12")], none),
    null,
  );
  assertEquals(drinkByName("#", [plain], none), null);

  const reserve = named("야마자키 디스틸러스 리저브");
  const twelve = named("야마자키 12년", "Yamazaki 12 Year Old");
  const others = new Map([
    [reserve.id, ["山崎"]],
    [twelve.id, ["山崎12年"]],
  ]);
  assertEquals(drinkByName("山崎", [twelve, reserve], others), reserve);
  assertEquals(drinkByName("山崎 12年", [twelve, reserve], others), twelve);
  assertEquals(drinkByName("山崎18年", [twelve, reserve], others), null);

  // A distillery's name kept on another bottle to search by names no bottle.
  const lagg = named("라그 만자니야 쉐리 피니쉬");
  const arran = named("아란 10년");
  const kept = new Map([[lagg.id, ["아란"]]]);
  assertEquals(drinkByName("아란", [arran, lagg], kept), null);
  assertEquals(drinkByName("아란", [lagg], kept), lagg);
});

Deno.test("on a menu a drink is taken by its name without the model, and the other names of every candidate are read at once", async () => {
  const asked: string[][] = [];
  const catalog: PhotoDrinkCatalog = {
    ...catalogOf(
      {
        "山崎": ["야마자키 12년", "야마자키 디스틸러스 리저브"],
        "맥캘란 12": ["맥캘란 12년 셰리 오크", "맥캘란 12년 더블 캐스크"],
      },
      {},
      ["山崎", "맥캘란 12"],
    ),
    otherNames: (ids) => {
      asked.push([...ids]);
      return Promise.resolve(
        new Map([["id-야마자키 디스틸러스 리저브", ["山崎"]]]),
      );
    },
  };
  const model = modelSaying(
    [{ name: "山崎", other: "Yamazaki" }, { name: "맥캘란 12", other: "" }],
    () => 0,
  );
  const { drinks, trace } = await findPhotoDrinks(
    catalog,
    model,
    [{ text: "山崎 1,800円", left: 0.1, top: 0.1 }],
    "menu",
  );
  assertEquals(
    drinks.map((drink) => drink.drink?.name_ko ?? null),
    ["야마자키 디스틸러스 리저브", null],
  );
  // The brand and an age fit two bottles: the model is asked, of that drink only.
  assertEquals(
    model.asked.map((question) => question.map((drink) => drink.name)),
    [["맥캘란 12"]],
  );
  assertEquals(asked, [[
    "id-야마자키 12년",
    "id-야마자키 디스틸러스 리저브",
    "id-맥캘란 12년 셰리 오크",
    "id-맥캘란 12년 더블 캐스크",
  ]]);
  assertEquals([trace.by_name, trace.by_search, trace.asked], [1, 0, 1]);
});

Deno.test("a shop's product name cut onto the next line is joined back, and nothing else is", () => {
  const at = (text: string, left: number, top: number) => ({ text, left, top });
  const joined = wrappedNamesJoined([
    at("[블프특가][세금포함] 닷사이 준마이 다이긴", 0.4006, 0.1730),
    at("# 39 720ml", 0.4005, 0.1916),
    at("주문수량 : 1", 0.4006, 0.2151),
    at("52,900원", 0.4006, 0.2455),
    at("쿠보타 만", 0.4006, 0.4331),
    at("쥬 720ml", 0.4006, 0.4519),
    at("택배", 0.4006, 0.4700),
    at("몬테스 알파", 0.4006, 0.6000),
    at("18", 0.7000, 0.6150),
  ]).map((line) => line.text);
  assertEquals(joined, [
    "[블프특가][세금포함] 닷사이 준마이 다이긴 # 39 720ml",
    "주문수량 : 1",
    "52,900원",
    "쿠보타 만 쥬 720ml",
    "택배",
    "몬테스 알파",
    "18",
  ]);
});

Deno.test("a cart's cut names reach the model joined, a menu's lines as read, each with its own question", async () => {
  const lines = [
    { text: DRINK_LINE, left: 0.4, top: 0.17 },
    { text: "# 39", left: 0.4, top: 0.19 },
  ];
  const model = modelSaying([], () => 0);
  await findPhotoDrinks(catalogOf({}), model, lines, "cart");
  await findPhotoDrinks(catalogOf({}), model, lines, "menu");
  assertEquals(model.read, [
    ["cart", `${DRINK_LINE} # 39`],
    ["menu", DRINK_LINE, "# 39"],
  ]);
  const menu = listInstruction("menu");
  const cart = listInstruction("cart");
  assertEquals(menu.includes("photographed"), true);
  assertEquals(menu.includes("[세금포함]"), false);
  assertEquals(cart.includes("screenshot of a shopping app"), true);
  assertEquals(cart.includes("[세금포함]"), true);
});

Deno.test("on a menu the model judges a drink even when the name search names it alone and exactly", async () => {
  const catalog = catalogOf({ "Riesling": ["리슬링 트로켄"] }, {}, [
    "Riesling",
  ]);
  const model = modelSaying([{ name: "Riesling", other: "" }], () => 0);
  const menu = await findPhotoDrinks(catalog, model, LINE, "menu");
  assertEquals(menu.drinks, [{ name: "Riesling", drink: null }]);
  assertEquals(model.asked.length, 1);
  const cart = await findPhotoDrinks(catalog, model, LINE, "cart");
  assertEquals(cart.drinks[0].drink?.name_ko, "리슬링 트로켄");
  assertEquals(model.asked.length, 1);
});

Deno.test("a line names a drink in two words of its name or more, spaces aside", () => {
  const named = (name_ko: string, name_en: string | null = null) => ({
    ...row(name_ko),
    name_en,
  });
  assertEquals(nameWordsSaid("몽키숄더 700ml", named("몽키 숄더")), 2);
  assertEquals(nameWordsSaid("카테고리", named("홀스 카테고리")), 1);
  assertEquals(
    nameWordsSaid("Bottle", named("블랙 보틀", "Black Bottle Blended")),
    1,
  );
  assertEquals(
    nameWordsSaid("Springbank 15", named("스프링뱅크 15년", "Springbank 15")),
    2,
  );
  assertEquals(nameWordsSaid("글렌피딕 12", named("글렌피딕 12년")), 2);
  // A Latin word is said as a word, not inside another.
  assertEquals(
    nameWordsSaid("made by farmers", named("샤또 드 비", "Chateau de By")),
    0,
  );
});

Deno.test("a photo no line of which says a catalog drink's name is not put to the model", async () => {
  // "카테고리" says half of 홀스 카테고리, in one word only.
  const catalog = catalogOf({}, { "카테고리": ["홀스 카테고리"] });
  const model = modelSaying([{ name: "아무 술", other: "" }], () => 1);
  const { drinks, trace } = await findPhotoDrinks(catalog, model, [
    { text: "카테고리", left: 0.1, top: 0.05 },
    { text: "오늘 저녁 7시에 만나", left: 0.1, top: 0.1 },
    { text: "합계 12,000원", left: 0.1, top: 0.2 },
    { text: "1", left: 0.1, top: 0.3 },
  ], "menu");
  assertEquals(drinks, []);
  assertEquals(model.read, []);
  assertEquals(trace.names_a_drink, false);
  // A line of fewer than two letters is not looked up.
  assertEquals(catalog.asked, [
    "words 카테고리",
    "words 오늘 저녁 7시에 만나",
    "words 합계 12 000원",
  ]);
});

Deno.test("a menu printed in Japanese is put to the model, and a drink is found by the Latin name it gives", async () => {
  const lines = [
    { text: "ウイスキー", left: 0.1, top: 0.05 },
    { text: "山崎12年 2,400円", left: 0.1, top: 0.1 },
    { text: "白州 ハイボール", left: 0.1, top: 0.2 },
  ];
  assertEquals(inScriptCatalogLacks(lines), true);
  // A Korean menu with a kanji or two is still checked against the catalog.
  assertEquals(
    inScriptCatalogLacks([{
      text: "야마자키 12년 山崎 하이볼",
      left: 0,
      top: 0,
    }]),
    false,
  );
  const catalog = catalogOf({ "Yamazaki 12": ["야마자키 12년"] });
  const model = modelSaying(
    [{ name: "山崎12年", other: "Yamazaki 12" }],
    () => 1,
  );
  const { drinks, trace } = await findPhotoDrinks(
    catalog,
    model,
    lines,
    "menu",
  );
  assertEquals(trace.names_a_drink, true);
  // The catalog was not checked line by line first.
  assertEquals(
    catalog.asked.some((query) => query.includes("ウイスキー")),
    false,
  );
  assertEquals(drinks, [{ name: "山崎12年", drink: row("야마자키 12년") }]);
});

Deno.test("each drink's candidates take one answer of every search in turn, six at most", async () => {
  const catalog = catalogOf(
    {
      "Dassai 39": ["A", "B", "C"],
      "닷사이 39": ["A", "D", "E"],
    },
    { "Dassai 39 닷사이 39": ["F", "G", "H"] },
  );
  const model = modelSaying(
    [{ name: "Dassai 39", other: "닷사이 39" }],
    () => 0,
  );
  await findPhotoDrinks(catalog, model, LINE, "cart");
  assertEquals(
    model.asked[0][0].candidates.map((line) => line.split(" |")[0]),
    ["A", "F", "B", "D", "G", "C"],
  );
});

Deno.test("drinks are asked about four to a question, and a failed question leaves only its drinks unfound", async () => {
  const names: Record<string, string[]> = {};
  const listed: NamedDrink[] = [];
  for (let n = 1; n <= 9; n++) {
    names[`술 ${n}`] = [`술 ${n} 오크`, `술 ${n} 리저브`];
    listed.push({ name: `술 ${n}`, other: "" });
  }
  let questions = 0;
  const model: PhotoDrinkModel = {
    listDrinks: () => Promise.resolve({ drinks: listed, usage: USAGE }),
    pickCandidates: (question) => {
      questions += 1;
      return question[0].name === "술 5"
        ? Promise.reject(new PhotoDrinkModelUnavailable("api_529"))
        : Promise.resolve({ picks: question.map(() => 1), usage: USAGE });
    },
  };
  const { drinks } = await findPhotoDrinks(
    catalogOf(names),
    model,
    LINE,
    "cart",
  );
  assertEquals(questions, 3);
  assertEquals(
    drinks.map((drink) => drink.drink?.name_ko ?? null),
    [
      "술 1 오크",
      "술 2 오크",
      "술 3 오크",
      "술 4 오크",
      null,
      null,
      null,
      null,
      "술 9 오크",
    ],
  );
});

Deno.test("the catalog is asked through the project's search functions, and for other names sixty drinks a read", async () => {
  const calls: Array<[string, unknown]> = [];
  const reads: string[] = [];
  const catalog = new SupabasePhotoDrinkCatalog(
    "https://project.test",
    "service-key",
    ((input: string | URL | Request, init?: RequestInit) => {
      const url = String(input);
      if (url.includes("/rest/v1/alcohol_items?")) {
        reads.push(url.split("/rest/v1/")[1]);
        const body = url.includes("id-1,")
          ? [
            { id: "id-1", other_names: ["山崎", 7] },
            { id: "id-2", other_names: null },
          ]
          : [{ id: "id-61", other_names: ["白州"] }];
        return Promise.resolve(new Response(JSON.stringify(body)));
      }
      calls.push([url.split("/rpc/")[1], JSON.parse(String(init?.body))]);
      const body = url.endsWith("soolgyul_catalog_name_search")
        ? {
          results: [{ ...row("닷사이 39"), match_kind: "exact" }],
          not_carried: null,
        }
        : [row("닷사이 39 하나비에")];
      return Promise.resolve(new Response(JSON.stringify(body)));
    }) as typeof fetch,
  );
  assertEquals(await catalog.byName("닷사이 39", 5), {
    rows: [row("닷사이 39")],
    exact: true,
  });
  assertEquals(await catalog.byWords("닷사이 39", 6), [
    row("닷사이 39 하나비에"),
  ]);
  assertEquals(calls, [
    ["soolgyul_catalog_name_search", {
      target_query: "닷사이 39",
      target_limit: 5,
      target_offset: 0,
    }],
    ["soolgyul_catalog_partial_matches", {
      target_query: "닷사이 39",
      target_limit: 6,
      first_word_held: false,
    }],
  ]);

  const ids = Array.from({ length: 61 }, (_, index) => `id-${index + 1}`);
  assertEquals(
    [...await catalog.otherNames(ids)],
    [["id-1", ["山崎"]], ["id-61", ["白州"]]],
  );
  assertEquals(reads, [
    `alcohol_items?id=in.(${
      ids.slice(0, 60).join(",")
    })&other_names=neq.%7B%7D&select=id,other_names`,
    "alcohol_items?id=in.(id-61)&other_names=neq.%7B%7D&select=id,other_names",
  ]);
  assertEquals([...await catalog.otherNames([])], []);
  assertEquals(reads.length, 2);
});

function photoDrinksCall(body: unknown): Request {
  return new Request("https://example.test/functions/v1/photo-drinks", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
}

Deno.test("the endpoint adds the drinks a photo names to the member's list and answers it, and refuses anyone else and a malformed call", async () => {
  const member = () => Promise.resolve({ user_id: "member" });
  const catalog = catalogOf({ "닷사이 39": ["닷사이 39"] }, {}, ["닷사이 39"]);
  const listing = [{ name: "닷사이 39", other: "" }];
  const store = new MemoryFitListStore();
  const fitList = {
    judge: () => judgeBy({ "id-닷사이 39": "star" }),
    store,
  };
  const answered = await handlePhotoDrinksRequest(
    photoDrinksCall({ judgment_id: JUDGMENT, lines: LINE, kind: "cart" }),
    catalog,
    modelSaying(listing, () => 0),
    member,
    fitList,
  );
  assertEquals(answered.status, 200);
  const list = await answered.json();
  assertEquals(list.rows.map((row: FitListRow) => row.drink.id), [
    "id-닷사이 39",
  ]);
  // A cart is kept as an album judgment.
  assertEquals(store.lists.get(JUDGMENT)?.source, "album");

  const unlisted = await handlePhotoDrinksRequest(
    photoDrinksCall({ judgment_id: "nope", lines: LINE, kind: "cart" }),
    catalog,
    modelSaying(listing, () => 0),
    member,
    fitList,
  );
  assertEquals(unlisted.status, 404);

  const anonymous = await handlePhotoDrinksRequest(
    photoDrinksCall({ lines: LINE, kind: "cart" }),
    catalog,
    modelSaying(listing, () => 0),
    () => Promise.resolve(null),
  );
  assertEquals(anonymous.status, 401);

  const refusals: unknown[] = [
    {},
    { lines: [] },
    { lines: [{ text: "닷사이", left: 1.5, top: 0 }] },
    { lines: [{ text: 39, left: 0, top: 0 }] },
    { lines: [{ text: "x".repeat(201), left: 0, top: 0 }] },
  ];
  for (const body of refusals) {
    const response = await handlePhotoDrinksRequest(
      photoDrinksCall({
        judgment_id: JUDGMENT,
        kind: "cart",
        ...body as object,
      }),
      catalog,
      modelSaying(listing, () => 0),
      member,
    );
    assertEquals(response.status, 400, JSON.stringify(body));
    assertEquals(await response.json(), { error_code: "lines_invalid" });
  }
  for (const kind of [undefined, "label"]) {
    const response = await handlePhotoDrinksRequest(
      photoDrinksCall({ judgment_id: JUDGMENT, lines: LINE, kind }),
      catalog,
      modelSaying(listing, () => 0),
      member,
    );
    assertEquals(response.status, 400, String(kind));
    assertEquals(await response.json(), { error_code: "kind_invalid" });
  }

  const down = await handlePhotoDrinksRequest(
    photoDrinksCall({ judgment_id: JUDGMENT, lines: LINE, kind: "cart" }),
    catalog,
    {
      listDrinks: () =>
        Promise.reject(new PhotoDrinkModelUnavailable("api_529")),
      pickCandidates: () => Promise.reject(new Error("not asked")),
    },
    member,
  );
  assertEquals(down.status, 503);
  assertEquals(await down.json(), { error_code: "photo_drinks_unavailable" });
});

/** A reading as a list that listed [listed] drinks and found [names] of them in the catalog. */
function listRead(listed: number, names: string[] = []) {
  const calls = { list: 0 };
  const asList = () => {
    calls.list += 1;
    return Promise.resolve({
      drinks: names.map((name) => ({ name, drink: row(name) })),
      trace: {
        lines: 0,
        names_a_drink: listed > 0,
        listed,
        by_name: 0,
        by_search: 0,
        asked: listed,
        found: names.length,
        input_tokens: 0,
        output_tokens: 0,
      },
    });
  };
  return { asList, calls };
}

Deno.test("an album photo of few lines is found as a bottle and of many as a list; a list that names nothing was a bottle with much print", async () => {
  const bottle = () => Promise.resolve<string | null>("id-병");

  const few = listRead(2, ["닷사이 39"]);
  assertEquals(
    await findAlbumDrinks(ALBUM_LIST_LINES - 1, few.asList, bottle),
    { drink_ids: ["id-병"], way: "bottle", list: null },
  );
  // The list was not read, and so not paid for.
  assertEquals(few.calls.list, 0);

  let asked = 0;
  const many = await findAlbumDrinks(
    ALBUM_LIST_LINES,
    listRead(2, ["닷사이 39", "닷사이 39", "닷사이 23"]).asList,
    () => {
      asked += 1;
      return bottle();
    },
  );
  assertEquals(many.way, "list");
  // A drink the photo names twice is one drink.
  assertEquals(many.drink_ids, ["id-닷사이 39", "id-닷사이 23"]);
  assertEquals(asked, 0);

  // Much print, no drink of the catalog and one drink named at most.
  for (const listed of [0, 1]) {
    const printed = await findAlbumDrinks(40, listRead(listed).asList, bottle);
    assertEquals(printed.way, "list_then_bottle", String(listed));
    assertEquals(printed.drink_ids, ["id-병"]);
  }
  const unsure = await findAlbumDrinks(
    40,
    listRead(0).asList,
    () => Promise.resolve(null),
  );
  assertEquals(unsure.drink_ids, []);

  // A list of drinks the catalog lacks is not shown a look-alike bottle.
  const lacking = await findAlbumDrinks(40, listRead(2).asList, () => {
    asked += 1;
    return bottle();
  });
  assertEquals([lacking.way, lacking.drink_ids, asked], ["list", [], 0]);
});

Deno.test("an album photo sent without its reading as a bottle is a list however few its lines", async () => {
  const read = listRead(1, ["닷사이 39"]);
  assertEquals(
    (await findAlbumDrinks(3, read.asList, null)).drink_ids,
    ["id-닷사이 39"],
  );
  const none = await findAlbumDrinks(3, listRead(0).asList, null);
  assertEquals([none.way, none.drink_ids], ["list", []]);
});

const PHOTO = "/9j/4AAQSkZJRg==";
const GRANT_12 = "11111111-1111-4111-8111-111111111111";
const grant12 = candidate(GRANT_12, "글렌그란트 12년", "Glengrant 12 Year Old");
const LABEL = [
  line("GLENGRANT", { height: 0.1 }),
  line("12 YEARS", { top: 0.55 }),
];

/** A model no test of a bottle's photo may reach. */
const unasked: PhotoDrinkModel = {
  listDrinks: () => Promise.reject(new Error("not asked")),
  pickCandidates: () => Promise.reject(new Error("not asked")),
};

Deno.test("the endpoint finds the bottle of an album photo as the camera's list does, keeps it as an album judgment and counts the find or miss", async () => {
  const member = () => Promise.resolve({ user_id: "member" });
  const store = new MemoryFitListStore();
  const fitList = { judge: () => judgeBy({ [GRANT_12]: "star" }), store };
  const labelParts = (answer: string | null) => {
    const asked: string[][] = [];
    const check: PhotoCheck = (_photo, ids) => {
      asked.push(ids);
      return Promise.resolve(answer);
    };
    return {
      asked,
      parts: {
        catalog: new FakeLabelCatalog({ "GLENGRANT": [grant12.drink] }, [
          grant12,
        ]),
        check,
      },
    };
  };
  const few = [
    { text: "GLENGRANT", left: 0.2, top: 0.4 },
    { text: "12 YEARS", left: 0.2, top: 0.55 },
  ];
  const bottle = { lines: LABEL, cut: false, photo: PHOTO };

  const found = labelParts(GRANT_12);
  const answered = await handlePhotoDrinksRequest(
    photoDrinksCall({
      judgment_id: JUDGMENT,
      kind: "cart",
      lines: few,
      bottle,
    }),
    catalogOf({}),
    unasked,
    member,
    fitList,
    found.parts,
  );
  assertEquals(answered.status, 200);
  assertEquals(
    (await answered.json()).rows.map((row: FitListRow) => row.drink.id),
    [GRANT_12],
  );
  assertEquals(store.lists.get(JUDGMENT)?.source, "album");
  // The model saw the bottle's photo with the label match's candidates.
  assertEquals(found.asked, [[GRANT_12]]);

  // The model says the photo is none of them: nothing joins the list.
  const missed = await handlePhotoDrinksRequest(
    photoDrinksCall({
      judgment_id: JUDGMENT,
      kind: "cart",
      lines: few,
      bottle,
    }),
    catalogOf({}),
    unasked,
    member,
    fitList,
    labelParts(null).parts,
  );
  assertEquals((await missed.json()).rows.length, 1);
  assertEquals(store.recorded, [
    {
      user: "member",
      kind: "label_match",
      drink: GRANT_12,
      query: "GLENGRANT",
    },
    { user: "member", kind: "label_miss", drink: null, query: "GLENGRANT" },
  ]);

  // A bottle's photo is heavier than a list's lines were allowed to be.
  const heavy = await handlePhotoDrinksRequest(
    photoDrinksCall({
      judgment_id: JUDGMENT,
      kind: "cart",
      lines: few,
      bottle: { ...bottle, photo: `/9j/${"A".repeat(200 * 1024)}` },
    }),
    catalogOf({}),
    unasked,
    member,
    fitList,
    labelParts(GRANT_12).parts,
  );
  assertEquals(heavy.status, 200);
});

Deno.test("the endpoint reads a menu as a menu whatever came with it, takes a reading without lines for none, and refuses a malformed one", async () => {
  const member = () => Promise.resolve({ user_id: "member" });
  const catalog = catalogOf({ "닷사이 39": ["닷사이 39"] }, {}, ["닷사이 39"]);
  const listing = [{ name: "닷사이 39", other: "" }];
  const fitList = () => ({
    judge: () => judgeBy({ "id-닷사이 39": "star" }),
    store: new MemoryFitListStore(),
  });
  const noLabel = {
    catalog: new FakeLabelCatalog(),
    check: () => Promise.reject(new Error("not asked")),
  };
  const bottle = { lines: LABEL, cut: false, photo: PHOTO };

  for (
    const body of [
      { kind: "menu", bottle },
      { kind: "cart", bottle: { lines: [], cut: false } },
      { kind: "cart", bottle: null },
    ]
  ) {
    // On a menu the model picks; a cart's exact name needs no picking.
    const model = modelSaying(listing, () => 1);
    const response = await handlePhotoDrinksRequest(
      photoDrinksCall({ judgment_id: JUDGMENT, lines: LINE, ...body }),
      catalog,
      model,
      member,
      fitList(),
      noLabel,
    );
    assertEquals(response.status, 200, JSON.stringify(body));
    assertEquals(
      (await response.json()).rows.map((row: FitListRow) => row.drink.id),
      ["id-닷사이 39"],
    );
    assertEquals(model.read.length, 1);
  }

  const refusals: [unknown, string][] = [
    [{ lines: "GLENGRANT", cut: false }, "lines_invalid"],
    [{ lines: LABEL }, "lines_invalid"],
    [{ lines: [{ text: "GLENGRANT" }], cut: false }, "lines_invalid"],
    [{ lines: LABEL, cut: false, photo: "not a jpeg" }, "photo_invalid"],
  ];
  for (const [bottle, code] of refusals) {
    const response = await handlePhotoDrinksRequest(
      photoDrinksCall({
        judgment_id: JUDGMENT,
        kind: "cart",
        lines: LINE,
        bottle,
      }),
      catalog,
      modelSaying(listing, () => 0),
      member,
      fitList(),
      noLabel,
    );
    assertEquals(response.status, 400, JSON.stringify(bottle));
    assertEquals(await response.json(), { error_code: code });
  }
});
