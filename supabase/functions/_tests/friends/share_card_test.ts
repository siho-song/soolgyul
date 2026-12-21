// The share card of a member's own record: own record only, no words in the
// middle (they are written for a share), the kind line, the place, the detail
// lines (taste words, price band, pairing and serving), the tone, and nothing private.
import "../dictionary_help_fixture.ts";
import "../producer_styles_fixture.ts";
import { assert, same as equal } from "../helpers/assert.ts";
import type { Drink } from "../../_shared/contract/api.g.ts";
import type {
  FriendStore,
  SharedTastingNote,
  StoredCardNote,
} from "../../_shared/friends/store.ts";
import type { RecordReading } from "../../_shared/record_reading/read_record.ts";
import { priceBand } from "../../_shared/friends/share_card.ts";
import {
  contrastWithWhite,
  WHITE_CONTRAST_MIN,
} from "../../_shared/friends/share_tone.ts";
import { handleFriendsRequest } from "../../friends/index.ts";
import { NO_CATALOG, QUIET_STORE } from "./fakes.ts";

const ME = "a0000000-0000-4000-8000-000000000001";
const OTHER = "a0000000-0000-4000-8000-000000000002";
const DRINK = "b0000000-0000-4000-8000-000000000001";
const RECORD = "c0000000-0000-4000-8000-000000000001";

const WINE: Drink = {
  id: DRINK,
  name: "게브레 뉘",
  name_en: null,
  category: "red_wine",
  category_key: "wine",
  style_key: "red_wine",
  style_label: "레드 와인",
  abv: 13.5,
  country_code: "FR",
  region: "부르고뉴(Bourgogne) > 꼬뜨 드 뉘(Côte de Nuits)",
  photo_url: "https://img.test/bottle.jpg",
};

const readingOf = (revisit?: string) =>
  ({
    answers: { gauges: [], ...(revisit ? { revisit } : {}) },
    bottle: {
      producer: null,
      producer_key: null,
      region_key: null,
      grapes: [],
      processes: [],
      age_years: null,
      style_key: "red_wine",
      category: "wine",
    },
  }) as unknown as RecordReading;

const writtenOf = (over: Partial<SharedTastingNote>): SharedTastingNote => ({
  appearance: null,
  appearance_texture: null,
  serving: [],
  palate_aromas: [],
  finish_aromas: [],
  rating: null,
  pairing: null,
  vintage_year: null,
  ...over,
});

/** The catalog fields of a drink's making, as a loaded product carries them. */
type Making = {
  category_key: string;
  grapes?: string[];
  shares?: Record<string, number>;
  processes?: string[];
  ingredients?: string[];
};

const makingRow = (making: Making) => ({
  id: DRINK,
  bottle: {
    tags: [],
    processes: making.processes ?? [],
    ingredients: making.ingredients ?? [],
  },
  category_key: making.category_key,
  levels: {},
  product: { grapeVarietyKeys: making.grapes ?? [] },
  grape_shares: making.shares ?? {},
  // deno-lint-ignore no-explicit-any
} as any);

type World = {
  making?: Making;
  drink?: Drink | null;
  memo?: string | null;
  written?: SharedTastingNote;
  card?: StoredCardNote;
  price?: number | null;
  reading?: RecordReading | null;
  /** The catalog's levels of the drink, by dimension. */
  levels?: Record<string, number>;
  tags?: { key: string; section: string }[];
  /** Who owns the record. */
  owner?: string;
};

async function call(world: World, recordId: string | null = RECORD) {
  const owner = world.owner ?? ME;
  const asked: string[] = [];
  const store: FriendStore = {
    ...QUIET_STORE,
    of: () => Promise.resolve([]),
    end: () => Promise.resolve(),
    ownRecordLine: (userId, id) => {
      asked.push(`own:${userId}:${id}`);
      return Promise.resolve(
        userId === owner && id === RECORD
          ? { drink_id: DRINK, note: world.memo ?? null }
          : null,
      );
    },
    drinks: () =>
      Promise.resolve(world.drink === null ? [] : [world.drink ?? WINE]),
    recordsById: () =>
      Promise.resolve([{
        record_id: RECORD,
        drink_id: DRINK,
        recorded_at: "2026-12-01T00:00:00Z",
        reading: world.reading === undefined ? readingOf() : world.reading,
      }]),
    tastingNotes: () =>
      Promise.resolve(
        new Map(world.written ? [[RECORD, world.written]] : []),
      ),
    cardNotes: () =>
      Promise.resolve(new Map(world.card ? [[RECORD, world.card]] : [])),
    suggestedPrice: () => Promise.resolve(world.price ?? null),
  };
  const response = await handleFriendsRequest(
    new Request(
      `https://x.test/functions/v1/friends/share/card${
        recordId === null ? "" : `?record_id=${recordId}`
      }`,
    ),
    {
      fit: {
        ...NO_CATALOG.fit,
        loadProducts: () =>
          Promise.resolve(
            world.making ? [makingRow(world.making)] : [{
              id: DRINK,
              bottle: { tags: world.tags ?? [] },
              category_key: (world.drink ?? WINE).category_key,
              levels: world.levels ?? {},
              // deno-lint-ignore no-explicit-any
            } as any],
          ),
      },
      store,
      active: () => Promise.resolve(true),
    },
    () => Promise.resolve({ user_id: ME }),
  );
  // deno-lint-ignore no-explicit-any
  return { status: response.status, body: await response.json() as any, asked };
}

Deno.test("share card: the line, the bottle and the member's own note", async () => {
  const { status, body } = await call({
    memo: "  오래 기억에 남을 맛  ",
    written: writtenOf({
      rating: 4,
      pairing: "숙성 치즈",
      serving: ["decanting"],
    }),
    reading: readingOf("want_again"),
  });
  equal(status, 200);
  equal(body.record_id, RECORD);
  equal(body.drink_id, DRINK);
  equal(body.name, "게브레 뉘");
  equal(body.photo_url, "https://img.test/bottle.jpg");
  equal(body.line, "레드 와인 · 13.5%");
  equal(body.place, "프랑스 부르고뉴");
  // The sender's own text field is the app's; the preview carries no words.
  for (const key of ["quote", "quote_kind", "footer"]) {
    equal(key in body, false, key);
  }
  // What the sender ate with it and how they drank it is not on the card.
  equal(body.details, []);
  equal(body.rating, 4);
  equal(body.revisit, "want_again");
});

Deno.test("share card: only the member's own record; another's or an unknown one is not found", async () => {
  const theirs = await call({ owner: OTHER });
  equal([theirs.status, theirs.body.error_code], [404, "record_not_found"]);
  const unknown = await call({}, "c0000000-0000-4000-8000-0000000000ff");
  equal(unknown.status, 404);
  const none = await call({}, null);
  equal([none.status, none.body.error_code], [400, "note_invalid"]);
  const bad = await call({}, "not-an-id");
  equal(bad.status, 400);
  // The member is asked as themselves, whatever the query says.
  equal((await call({})).asked, [`own:${ME}:${RECORD}`]);
});

Deno.test("share card: the 향 row is the record's own aromas, then the drink's, three at most, each once", async () => {
  const { body } = await call({
    written: writtenOf({
      palate_aromas: ["apple", "pear"],
      finish_aromas: ["apple", "cherry", "lemon"],
    }),
  });
  equal(body.details[0].label, "향");
  const words = (body.details[0].text as string).split(" · ");
  equal(words.length, 3);
  equal(new Set(words).size, 3);
  // No aromas at all: no taste line, and the card still draws.
  equal((await call({ written: writtenOf({}) })).body.details, []);
});

Deno.test("share card: the rows run 향, 맛, 가격대; each is left out when unknown, and no 곁들임", async () => {
  const full = await call({
    written: writtenOf({
      palate_aromas: ["apple"],
      pairing: "치즈",
      serving: ["chilled"],
    }),
    levels: { body: 4, acidity: 3, astringency: 2 },
    price: 30000,
  });
  equal(full.body.details, [
    { label: "향", text: "사과" },
    {
      label: "맛",
      levels: [
        { label: "바디", level: 4 },
        { label: "산미", level: 3 },
        { label: "탄닌", level: 2 },
      ],
    },
    { label: "가격대", text: "1~5만원" },
  ]);
  const noPrice = await call({ written: writtenOf({ pairing: "치즈" }) });
  equal(noPrice.body.details, []);
});

const gaugeOf = (axis: string, level: number, stepless = false) => ({
  axis,
  level,
  stepless,
});
const withAnswers = (
  gauges: unknown[],
  style_key: string,
  category: string,
) =>
  ({
    answers: { gauges },
    bottle: { ...readingOf().bottle, style_key, category },
  }) as unknown as RecordReading;

Deno.test("share card: 맛 is three gauges by kind, in the kind's sheet words; red wine 바디 산미 탄닌", async () => {
  const levels = {
    sweetness: 2,
    acidity: 3,
    body: 4,
    astringency: 5,
  };
  const levelsOf = async (drink: Partial<Drink>) =>
    (await call({ drink: { ...WINE, ...drink }, levels })).body.details
      // deno-lint-ignore no-explicit-any
      .find((row: any) => row.label === "맛")?.levels;
  equal(await levelsOf({}), [
    { label: "바디", level: 4 },
    { label: "산미", level: 3 },
    { label: "탄닌", level: 5 },
  ]);
  // White wine: the sheet names sweetness 당도.
  equal(
    await levelsOf({ category: "white_wine", style_key: "white_wine" }),
    [
      { label: "당도", level: 2 },
      { label: "산미", level: 3 },
      { label: "바디", level: 4 },
    ],
  );
  equal(
    await levelsOf({
      category: "sake",
      category_key: "sake",
      style_key: "junmai",
    }),
    [
      { label: "단맛", level: 2 },
      { label: "산미", level: 3 },
      { label: "바디", level: 4 },
    ],
  );
  // Traditional spirits: the sheet's body is 질감 (a distilled soju has no 산미).
  equal(
    await levelsOf({
      category: "korean_traditional",
      category_key: "korean_traditional",
      style_key: "takju",
    }),
    [
      { label: "단맛", level: 2 },
      { label: "산미", level: 3 },
      { label: "질감", level: 4 },
    ],
  );
  // Whisky: 단맛 · 바디 · 피트; this bottle says nothing of its peat, so 단맛
  // and 바디 are known without a record.
  equal(
    await levelsOf({
      category: "whisky",
      category_key: "whisky",
      style_key: "single_malt",
    }),
    [
      { label: "단맛", level: 2 },
      { label: "바디", level: 4 },
    ],
  );
});

Deno.test("share card: the sender's own answers win over the catalog, a gauge not answered falls back, nothing known leaves 맛 out", async () => {
  const whisky = {
    category: "whisky" as const,
    category_key: "whisky",
    style_key: "single_malt",
  };
  const rows = async (answers: unknown[], levels: Record<string, number>) =>
    (await call({
      drink: { ...WINE, ...whisky },
      reading: withAnswers(answers, "single_malt", "whisky"),
      levels,
    })).body.details;
  equal(
    await rows(
      [gaugeOf("sweetness", 5), gaugeOf("body", 2), gaugeOf("peat", 4)],
      { body: 4 },
    ),
    [{
      label: "맛",
      levels: [
        { label: "단맛", level: 5 },
        { label: "바디", level: 2 },
        { label: "피트", level: 4 },
      ],
    }],
  );
  // 바디 not answered (a stepless answer says nothing): the catalog's.
  equal(
    await rows([gaugeOf("body", 1, true), gaugeOf("peat", 3)], { body: 4 }),
    [{
      label: "맛",
      levels: [{ label: "바디", level: 4 }, { label: "피트", level: 3 }],
    }],
  );
  equal(await rows([], {}), []);
});

Deno.test("share card: the price bands, with their boundaries; no price, no band", () => {
  const bands: [number | null, string | null][] = [
    [null, null],
    [0, null],
    [1, "1만원 미만"],
    [9999, "1만원 미만"],
    [10000, "1~5만원"],
    [49999, "1~5만원"],
    [50000, "5~10만원"],
    [99999, "5~10만원"],
    [100000, "10~20만원"],
    [199999, "10~20만원"],
    [200000, "20~50만원"],
    [499999, "20~50만원"],
    [500000, "50만원 이상"],
    [3000000, "50만원 이상"],
  ];
  for (const [won, band] of bands) equal(priceBand(won), band, String(won));
});

Deno.test("share card: the rating and the revisit are left out when there is none", async () => {
  const { body } = await call({ written: writtenOf({ pairing: "  " }) });
  for (const key of ["rating", "revisit"]) {
    assert(!(key in body), `${key} was sent`);
  }
});

Deno.test("share card: the line is only kind and strength, the place stands apart, each left out when unknown", async () => {
  const of = async (over: Partial<Drink>) =>
    (await call({ drink: { ...WINE, ...over } })).body;
  equal((await of({ abv: 40 })).line, "레드 와인 · 40%");
  equal((await of({ abv: null })).line, "레드 와인");
  equal((await of({ style_label: null })).line, "13.5%");
  equal((await of({ style_label: null, abv: null })).line, "");
  const noPlace = await of({ country_code: null, region: null });
  assert(!("place" in noPlace), "place was sent");
  equal((await of({})).place, "프랑스 부르고뉴");
  const noPhoto = (await call({ drink: { ...WINE, photo_url: null } })).body;
  assert(!("photo_url" in noPhoto), "photo_url was sent");
});

Deno.test("share card: the tone is the chosen look deepened, else the kind's", async () => {
  // A record with no look chosen draws on the kind's tone.
  const plain = (await call({})).body;
  equal(plain.tone, "#6b1d2e");
  equal(plain.tones[0], plain.tone);
  assert(contrastWithWhite(plain.tone) >= WHITE_CONTRAST_MIN);
  const white = (await call({
    drink: {
      ...WINE,
      category: "white_wine",
      style_key: "white_wine",
    },
    reading: {
      ...readingOf(),
      bottle: { ...readingOf().bottle, style_key: "white_wine" },
    } as unknown as RecordReading,
    written: writtenOf({ appearance: "lemon_green" }),
  })).body;
  // The palest lemon-green ends deep, muted and readable.
  equal(white.tone, "#737a29");
  const ruby = (await call({ written: writtenOf({ appearance: "ruby" }) }))
    .body;
  equal(ruby.tone, "#801323");
});

Deno.test("share card: a bottle gone from the catalog is not found, and nothing private is sent", async () => {
  equal((await call({ drink: null })).status, 404);
  const wire = JSON.stringify(
    (await call({
      written: {
        ...writtenOf({ pairing: "치즈" }),
        purchase_price_won: 99000,
        purchase_place: "와인샵",
        companion_place: "한강 친구들과",
        purchased_on: "2026-12-01",
      } as unknown as SharedTastingNote,
    })).body,
  );
  for (const private_ of ["99000", "와인샵", "한강", "2026-12-01"]) {
    assert(!wire.includes(private_), `${private_} was sent`);
  }
});

// A drink recommended without a record: the bottle card, with the drink's own words.
async function callDrink(
  query: string,
  over: {
    making?: Making;
    drink?: Drink | null;
    tags?: { key: string; section: string }[];
    price?: number | null;
    levels?: Record<string, number>;
  } = {},
) {
  const store: FriendStore = {
    ...QUIET_STORE,
    of: () => Promise.resolve([]),
    end: () => Promise.resolve(),
    drinks: () =>
      Promise.resolve(over.drink === null ? [] : [over.drink ?? WINE]),
    suggestedPrice: () => Promise.resolve(over.price ?? null),
  };
  const response = await handleFriendsRequest(
    new Request(`https://x.test/functions/v1/friends/share/card${query}`),
    {
      store,
      fit: {
        loadProducts: () =>
          Promise.resolve(
            over.making ? [makingRow(over.making)] : over.tags || over.levels
              ? [{
                id: DRINK,
                bottle: { tags: over.tags ?? [] },
                category_key: "wine",
                levels: over.levels ?? {},
                // deno-lint-ignore no-explicit-any
              } as any]
              : [],
          ),
        loadReader: () => Promise.resolve({ active: true, display_name: null }),
      },
      active: () => Promise.resolve(true),
    },
    () => Promise.resolve({ user_id: ME }),
  );
  // deno-lint-ignore no-explicit-any
  return { status: response.status, body: await response.json() as any };
}

Deno.test("share card: a drink alone gets a card with its own words, the kind's tone and nothing of a record", async () => {
  const { status, body } = await callDrink(`?drink_id=${DRINK}`, {
    tags: [
      { key: "apple", section: "palate" },
      { key: "cherry", section: "aroma" },
      { key: "lemon", section: "aroma" },
      { key: "pear", section: "finish" },
    ],
    levels: { body: 5, acidity: 2 },
    price: 150000,
  });
  equal(status, 200);
  equal("record_id" in body, false);
  equal(body.drink_id, DRINK);
  equal(body.line, "레드 와인 · 13.5%");
  equal(body.place, "프랑스 부르고뉴");
  equal("quote" in body, false);
  equal(body.details.map((row: { label: string }) => row.label), [
    "향",
    "맛",
    "가격대",
  ]);
  const [taste, levels, price] = body.details;
  equal(taste.text.split(" · ").length, 3);
  // The catalog's levels (no tannin known): the ones it has, in the kind's order.
  equal(levels.levels, [{ label: "바디", level: 5 }, {
    label: "산미",
    level: 2,
  }]);
  equal(price.text, "10~20만원");
  equal(body.tone, "#6b1d2e");
  equal(body.tones[0], "#6b1d2e");
  for (const key of ["rating", "revisit"]) {
    equal(key in body, false, key);
  }
});

Deno.test("share card: a drink with no words or price has no details; an unknown drink is not found; neither id is refused", async () => {
  equal((await callDrink(`?drink_id=${DRINK}`)).body.details, []);
  const gone = await callDrink(`?drink_id=${DRINK}`, { drink: null });
  equal([gone.status, gone.body.error_code], [404, "drink_not_found"]);
  equal((await callDrink("")).status, 400);
  equal((await callDrink("?drink_id=nope")).status, 400);
});

// The row after 가격대: the drink's grapes, casks or ingredients, from the catalog alone.
const featureOf = async (
  making: Making,
  drink: Partial<Drink> = {},
  asRecord = false,
) => {
  const world = { making, drink: { ...WINE, ...drink }, price: 30000 };
  const { body } = asRecord
    ? await call(world)
    : await callDrink(`?drink_id=${DRINK}`, world);
  const labels = body.details.map((row: { label: string }) => row.label);
  const last = body.details.at(-1);
  return { labels, last };
};

Deno.test("share card: a wine with one to three grapes gets 품종, the biggest share first; four grapes, none", async () => {
  const one = await featureOf({
    category_key: "wine",
    grapes: ["pinot_noir"],
  });
  equal(one.last, { label: "품종", text: "피노 누아" });
  const three = await featureOf({
    category_key: "wine",
    grapes: ["merlot", "cabernet_sauvignon", "cabernet_franc"],
    shares: { merlot: 20, cabernet_sauvignon: 60, cabernet_franc: 20 },
  });
  equal(three.last.label, "품종");
  const names = (three.last.text as string).split(" · ");
  equal(names.length, 3);
  equal(names[0], "까베르네 소비뇽");
  const four = await featureOf({
    category_key: "wine",
    grapes: ["merlot", "cabernet_sauvignon", "cabernet_franc", "malbec"],
  });
  equal(four.last.label, "가격대");
});

Deno.test("share card: a whisky names its casks only, two at most in order; peat and generic wood are not casks", async () => {
  const whisky: Partial<Drink> = {
    category_key: "whisky",
    style_key: null,
    style_label: "싱글몰트",
  };
  const casks = await featureOf({
    category_key: "whisky",
    processes: [
      "peated_malt",
      "ex_sherry_cask",
      "ex_bourbon_cask",
      "mizunara_oak",
    ],
  }, whisky);
  equal(casks.last, { label: "숙성", text: "버번 캐스크 · 셰리 캐스크" });
  const generic = await featureOf({
    category_key: "whisky",
    processes: ["wooden_cask", "peated_malt", "cask_finish"],
  }, whisky);
  equal(generic.labels.includes("숙성"), false);
});

Deno.test("share card: a 전통주 names its ingredients without water, yeast and bacteria, the 누룩 kept; sake and others have no row", async () => {
  const trad: Partial<Drink> = { category_key: "korean_traditional" };
  const makgeolli = await featureOf({
    category_key: "korean_traditional",
    ingredients: ["rice", "water_material", "nuruk_starter"],
  }, trad);
  equal(makgeolli.last.label, "원료");
  equal((makgeolli.last.text as string).split(" · ").length, 2);
  const many = await featureOf({
    category_key: "korean_traditional",
    ingredients: [
      "rice",
      "water_material",
      "yeast",
      "lactic_bacteria",
      "wheat",
      "barley",
      "nuruk_starter",
    ],
  }, trad);
  equal((many.last.text as string).split(" · ").length, 3);
  equal((many.last.text as string).endsWith("누룩"), true);
  const sake = await featureOf({
    category_key: "sake",
    processes: ["unpasteurised"],
    ingredients: ["rice_omachi"],
  }, { category_key: "sake" });
  equal(sake.labels, ["가격대"]);
});

Deno.test("share card: a record's card gets the same row, after 향, 맛, 가격대", async () => {
  const { labels, last } = await featureOf(
    { category_key: "wine", grapes: ["pinot_noir"] },
    {},
    true,
  );
  equal(labels.at(-1), "품종");
  equal(last.text, "피노 누아");
  const order = ["향", "맛", "가격대", "품종"].filter((l) =>
    labels.includes(l)
  );
  equal(labels, order);
});
