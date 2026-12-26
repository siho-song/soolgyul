// 내 술 취향: what a member's records of a 주종 say of their taste, and when it
// changed. The whiskies are the catalog's own rows (fixtures/whisky_bottles.json).
import "../dictionary_help_fixture.ts";
import "../producer_styles_fixture.ts";
import { assert, assertEquals } from "jsr:@std/assert@1";
import { readRecord } from "../../_shared/record_reading/read_record.ts";
import type { LoadedRecord } from "../../_shared/record_reading/load_record_readings.ts";
import type { SensoryProduct } from "../../_shared/record_reading/record/sensory_record.ts";
import {
  type TasteRecord,
  tasteRecord,
} from "../../_shared/taste_fit/my_taste/kind_taste.ts";
import { tasteChanges } from "../../_shared/taste_fit/my_taste/moments.ts";
import {
  myTaste,
  type MyTasteStore,
} from "../../_shared/taste_fit/my_taste/service.ts";
import { styleOf } from "../../_shared/taste_fit/my_taste/styles.ts";
import { bottleFacts } from "../../_shared/record_reading/bottle.ts";
import { handleTasteFitRequest } from "../../taste-fit/index.ts";
import type { Drink } from "../../_shared/contract/api.g.ts";
import { recordFrom } from "../helpers/card_fixture_record.ts";
import whiskies from "../fixtures/whisky_bottles.json" with { type: "json" };

function product(
  name: string,
  category: SensoryProduct["category"],
  styleKey: string,
  extra: Partial<SensoryProduct> = {},
): SensoryProduct {
  return {
    name,
    category,
    styleKey,
    regionKey: null,
    abv: null,
    ingredients: [],
    processes: [],
    grapeVarietyKeys: [],
    levels: {},
    levelSources: {},
    levelRefs: {},
    descriptors: [],
    ...extra,
  };
}

function whisky(name: string): SensoryProduct {
  const row = whiskies.find((each) => each.name === name);
  if (!row) throw new Error(`no such bottle in the fixture: ${name}`);
  return product(name, "whisky", row.style, {
    abv: row.abv,
    processes: row.processes,
    producerKey: row.producer,
  });
}

const AGAIN = "revisit:wantAgain";
const NEVER = "revisit:doNotWantAgain";

const reading = (bottle: SensoryProduct, keys: string[]) =>
  readRecord(
    recordFrom(
      bottle.name,
      keys.some((key) => key.startsWith("revisit:")) ? keys : [AGAIN, ...keys],
      bottle,
    ),
  );
const taken = (bottle: SensoryProduct, ...keys: string[]): TasteRecord => {
  const { answers, bottle: facts } = reading(bottle, keys);
  return tasteRecord(answers, facts)!;
};
const nicknames = (records: TasteRecord[]) =>
  tasteChanges(records).map(({ taste }) =>
    `${taste.words} ${taste.style.name}`
  );

const SOFT = ["level:spice:2:liked", "level:body:2:liked"];
const HEAVY = [
  "level:sweetness:4:liked",
  "level:body:5:liked",
  "level:finish_length:5:liked",
];
const BLENDED = whisky("발렌타인 파이니스트");
const SHERRY = whisky("더 글렌드로낙 12년");

Deno.test("a style is read from the catalog's facts: smoke before casks, a grape, a grade, a kind", () => {
  const name = (bottle: SensoryProduct) => styleOf(bottleFacts(bottle)).name;
  assertEquals(name(SHERRY), "셰리파");
  assertEquals(name(whisky("메이커스 마크")), "버번파");
  assertEquals(name(BLENDED), "블렌디드파");
  assertEquals(name(whisky("글렌피딕 12년")), "싱글몰트파");
  assertEquals(name(whisky("라프로익 10년")), "피트파");
  assertEquals(
    name({ ...whisky("라프로익 10년"), regionKey: "gb_islay" }),
    "아일라파",
  );
  const wine = (kind: string, grape: string) =>
    name(product("와인", "wine", kind, { grapeVarietyKeys: [grape] }));
  assertEquals(wine("red_wine", "pinot_noir"), "피노파");
  assertEquals(wine("white_wine", "sauvignon_blanc"), "소비뇽파");
  assertEquals(wine("sparkling_wine", "glera"), "프로세코파");
  assertEquals(
    name(product("샴페인", "wine", "sparkling_wine", {
      regionKey: "fr_cote_des_bar",
      grapeVarietyKeys: ["pinot_noir"],
    })),
    "샴페인파",
  );
  // A grape nothing is written of goes by its first name, without a line.
  const zinfandel = styleOf(bottleFacts(
    product("와인", "wine", "red_wine", { grapeVarietyKeys: ["zinfandel"] }),
  ));
  assertEquals(zinfandel, {
    name: "진판델파",
    like: "진판델로 만든 레드 와인",
    note: null,
  });
  assertEquals(name(product("사케", "sake", "junmai_daiginjo")), "다이긴조파");
  const takju = (extra: Partial<SensoryProduct>) =>
    name(product("탁주", "korean_traditional", "takju", extra));
  assertEquals(takju({ processes: ["unpasteurised"] }), "생막걸리파");
  assertEquals(takju({ abv: 12 }), "진한탁주파");
  assertEquals(takju({ abv: 6 }), "막걸리파");
});

Deno.test("a nickname is the two clearest liked tastes and the style taken best", () => {
  const [now] = tasteChanges([taken(SHERRY, ...HEAVY)]);
  assertEquals(now.taste.words, "묵직하고 달콤한");
  assertEquals(now.taste.style.like, "셰리 캐스크에서 익힌 싱글 몰트");
  assertEquals(now.taste.headline, "꽤 묵직하고, 오래 남는 맛");
  assertEquals(now.changes, []);
});

Deno.test("a taste typical of the kind is no word: a middling single malt is 균형 잡힌", () => {
  const [now] = tasteChanges([
    taken(SHERRY, "level:sweetness:3:liked", "level:finish_length:4:liked"),
  ]);
  assertEquals(now.taste.words, "균형 잡힌");
  assertEquals(now.taste.headline, "어느 쪽으로도 치우치지 않은 맛");
});

Deno.test("the band holds the liked steps, and a minded step is drawn only outside it", () => {
  const records = [
    taken(SHERRY, "level:body:4:liked", "level:peat:4:disliked"),
    taken(SHERRY, "level:body:5:liked", "level:peat:1:liked"),
    taken(SHERRY, "level:body:4:disliked"),
  ];
  const gauges = tasteChanges(records).at(-1)!.taste.gauges();
  assertEquals(
    gauges.map(({ axis, liked, minded }) => ({ axis, liked, minded })),
    [
      { axis: "body", liked: { from: 4, to: 5 }, minded: [] },
      { axis: "peat", liked: { from: 1, to: 1 }, minded: [4] },
    ],
  );
  assertEquals(gauges[0].ends, ["라이트", "헤비"]);
});

Deno.test("a changed nickname says since which record and what moved", () => {
  const records = [
    taken(BLENDED, ...SOFT),
    taken(SHERRY, ...HEAVY),
    taken(SHERRY, ...HEAVY),
    taken(SHERRY, ...HEAVY),
  ];
  const changes = tasteChanges(records);
  assertEquals(changes[0].at, 0);
  assertEquals(changes[0].taste.words, "가볍고 순한");
  const last = changes.at(-1)!;
  assertEquals(last.taste.style.name, "셰리파");
  assertEquals(last.taste.words, "묵직하고 달콤한");
  assert(
    changes.slice(1).some((each) => each.changes.includes("더 묵직해요")),
    JSON.stringify(changes.map((each) => each.changes)),
  );
});

Deno.test("one odd bottle that the next record undoes is no change of taste", () => {
  const soft = () => taken(BLENDED, ...SOFT);
  const steady = [soft(), soft()];
  const odd = taken(SHERRY, ...HEAVY);
  assertEquals(
    tasteChanges([...steady, odd]).length,
    2,
    "the nickname does change while the odd bottle is the newest",
  );
  // The two words may stand the other way round: that is the same nickname.
  assertEquals(
    nicknames([...steady, odd, soft(), soft()]),
    ["순하고 가벼운 블렌디드파"],
  );
  // Liked as well as each other, two styles do not take turns.
  const plain = (bottle: SensoryProduct) => taken(bottle, ...SOFT);
  assertEquals(
    nicknames(
      [BLENDED, SHERRY, BLENDED, SHERRY, BLENDED, SHERRY].map(plain),
    ),
    ["가볍고 순한 블렌디드파"],
  );
});

Deno.test("unlike kinds of a 주종 are not mixed: the one liked most speaks", () => {
  const takju = product("막걸리", "korean_traditional", "takju");
  const soju = product("소주", "korean_traditional", "distilled_soju");
  const { taste } = tasteChanges([
    taken(soju, "level:spice:5:liked"),
    taken(takju, "level:acidity:5:liked"),
    taken(takju, "level:acidity:5:liked"),
  ]).at(-1)!;
  assertEquals(`${taste.words} ${taste.style.name}`, "새콤한 막걸리파");
  assertEquals(taste.gauges().map(({ axis }) => axis), ["acidity"]);
});

Deno.test("a liked bottle whose gauges were skipped speaks by the catalog's own levels", () => {
  const { taste } = tasteChanges([
    taken(
      {
        ...SHERRY,
        levels: { body: 5 },
        levelSources: { body: 1 },
      },
      "aroma:nose:vanilla:liked",
    ),
  ])[0];
  assertEquals(taste.words, "묵직한");
  assertEquals(taste.aromas().map(({ label }) => label), ["바닐라"]);
});

/* ------------------------------------------------------------ the endpoint */

const DRONACH = "11111111-1111-4111-8111-111111111111";
const FINEST = "22222222-2222-4222-8222-222222222222";

function loaded(
  drinkId: string,
  day: number,
  bottle: SensoryProduct,
  ...keys: string[]
): LoadedRecord {
  return {
    record_id: `record-${day}`,
    drink_id: drinkId,
    recorded_at: `2026-12-0${day}T09:00:00Z`,
    reading: reading(bottle, keys),
  } as LoadedRecord;
}

function store(records: LoadedRecord[], active = true): MyTasteStore {
  return {
    loadReader: () => Promise.resolve({ active, display_name: "민지" }),
    loadRecords: () => Promise.resolve(records),
    loadDrinks: (ids) =>
      Promise.resolve(
        ids.map((id) => ({ id, photo_url: `/photos/${id}.webp` }) as Drink),
      ),
  };
}

Deno.test("GET /taste answers the 주종 that have a record, opened on the newest, moments newest first", async () => {
  const answer = await myTaste(
    store([
      loaded(FINEST, 1, BLENDED, ...SOFT),
      loaded(DRONACH, 2, SHERRY, ...HEAVY),
      loaded(DRONACH, 3, SHERRY, ...HEAVY),
      loaded(
        FINEST,
        4,
        product("준마이", "sake", "junmai"),
        NEVER,
        "level:body:3:disliked",
      ),
    ]),
    "user",
  );
  assertEquals(answer.opening_kind, "sake");
  assertEquals(answer.kinds.map(({ kind, records }) => [kind, records]), [
    ["whisky", 3],
    ["sake", 1],
  ]);
  // Records, but none taken well: no nickname yet.
  assertEquals(answer.kinds[1].taste, null);
  const { taste } = answer.kinds[0];
  assertEquals(taste!.name, "셰리파");
  assertEquals(
    taste!.moments[0].nickname,
    `${taste!.words} ${taste!.name}`,
  );
  assertEquals(taste!.moments[0].photo_url, `/photos/${DRONACH}.webp`);
  assertEquals(taste!.moments[0].note, "더 글렌드로낙 12년을 드신 날부터");
  const first = taste!.moments.at(-1)!;
  assertEquals(first.note, "발렌타인 파이니스트가 첫 위스키 기록이었어요");
  assertEquals(first.recorded_at, "2026-12-01T09:00:00Z");
  assertEquals(first.changes, []);
});

Deno.test("GET /taste is read signed in and by an active account only", async () => {
  const ask = (method: string, signedIn: boolean, active = true) =>
    handleTasteFitRequest(
      new Request("https://x.test/functions/v1/taste-fit/taste", { method }),
      undefined,
      () =>
        Promise.resolve(
          signedIn ? { mode: "authenticated", user_id: "user" } as never : null,
        ),
      undefined,
      undefined,
      undefined,
      store([], active),
    );
  const none = await ask("GET", true);
  assertEquals(none.status, 200);
  assertEquals(await none.json(), { opening_kind: null, kinds: [] });
  assertEquals((await ask("GET", false)).status, 401);
  assertEquals((await ask("GET", true, false)).status, 403);
  assertEquals((await ask("POST", true)).status, 405);
});
