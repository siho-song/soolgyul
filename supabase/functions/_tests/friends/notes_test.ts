// 친구 노트 as the friends endpoint answers them, over a
// store held in memory and the fit check as it runs.
import "../dictionary_help_fixture.ts";
import "../producer_styles_fixture.ts";
import { assert, same as equal } from "../helpers/assert.ts";
import type { Drink } from "../../_shared/contract/api.g.ts";
import type {
  FriendNoteRow,
  FriendStore,
  SharedTastingNote,
} from "../../_shared/friends/store.ts";
import type { LoadedRecord } from "../../_shared/record_reading/load_record_readings.ts";
import { productRow } from "../../_shared/taste_fit/repository.ts";
import { bottleShare } from "../../_shared/friends/shares.ts";
import { FEED_PAGE, type FriendParts } from "../../_shared/friends/notes.ts";
import { handleFriendsRequest } from "../../friends/index.ts";
import { QUIET_STORE } from "./fakes.ts";

const ME = "a0000000-0000-4000-8000-000000000001";
const FRIEND = "a0000000-0000-4000-8000-000000000002";
const CARD = "c0000000-0000-4000-8000-000000000009";
const id = (n: number) =>
  `c0000000-0000-4000-8000-${String(n).padStart(12, "0")}`;
const recordId = (n: number) =>
  `e0000000-0000-4000-8000-${String(n).padStart(12, "0")}`;

const whisky = (n: number, name: string, style: string, making: string[]) => ({
  id: id(n),
  name_ko: name,
  name_en: null,
  abv_percent: 43,
  region_key: null,
  style_key: style,
  ingredient_keys: [],
  production_process_keys: making,
  grape_variety_keys: [],
  vintage_year: null,
  age_statement_years: null,
  category: { category_key: "whisky" },
  producer: null,
});
const BOTTLES = [
  whisky(1, "버번 캐스크 몰트", "single_malt_whisky", ["ex_bourbon_cask"]),
  whisky(2, "셰리 캐스크 몰트", "single_malt_whisky", ["ex_sherry_cask"]),
  whisky(3, "피트 몰트", "single_malt_whisky", ["peated_malt"]),
  whisky(4, "버번", "bourbon", ["wooden_cask"]),
  whisky(5, "다른 피트 몰트", "single_malt_whisky", ["peated_malt"]),
];
const drink = (n: number): Drink => ({
  id: id(n),
  name: BOTTLES[n - 1].name_ko,
  name_en: null,
  category: "whisky",
  category_key: "whisky",
  style_key: BOTTLES[n - 1].style_key,
  style_label: "위스키",
  abv: 43,
  country_code: null,
  region: null,
  photo_url: null,
});
const rowOf = (n: number) => productRow(BOTTLES[n - 1], null);

/** A record of bottle [n] that says only whether it would be drunk again. */
const record = (
  n: number,
  revisit: "want_again" | "do_not_want_again",
  at = n,
): LoadedRecord => ({
  record_id: recordId(at),
  drink_id: id(n),
  recorded_at: `2026-12-${String(at).padStart(2, "0")}T00:00:00Z`,
  reading: {
    answers: { revisit, gauges: [], aromas: [] },
    bottle: rowOf(n).bottle,
  } as unknown as LoadedRecord["reading"],
});

const noteRow = (n: number, at = n): FriendNoteRow => ({
  id: recordId(at),
  friend_id: FRIEND,
  friend_name: "도윤",
  drink_id: id(n),
  recorded_at: `2026-12-${String(at).padStart(2, "0")}T00:00:00Z`,
  note: "달큰해요",
});

type World = {
  mine?: LoadedRecord[];
  theirs?: LoadedRecord[];
  notes?: FriendNoteRow[];
  written?: Map<string, SharedTastingNote>;
  /** The member's display name; "시호" when left out. */
  me?: string | null;
};

function partsOf(world: World) {
  const asked: Record<string, unknown[]> = {};
  const note = (name: string, ...args: unknown[]) => {
    (asked[name] ??= []).push(args);
  };
  const store: FriendStore = {
    ...QUIET_STORE,
    of: () => Promise.resolve([{ id: FRIEND, name: "도윤" }]),
    end: () => Promise.resolve(),
    drinks: (ids) =>
      Promise.resolve(ids.flatMap((i) => {
        const n = BOTTLES.findIndex((b) => b.id === i);
        return n < 0 ? [] : [drink(n + 1)];
      })),
    notes: (
      ...args
    ) => (note("notes", ...args), Promise.resolve(world.notes ?? [])),
    sharing: (
      userId,
      rid,
      shown,
    ) => (note("sharing", userId, rid, shown),
      Promise.resolve(
        rid !== recordId(1) ? null : { record_public: shown ?? false },
      )),
    tastingNotes: () => Promise.resolve(world.written ?? new Map()),
    records: (
      userId,
      shownOnly,
    ) => (note("records", userId, shownOnly),
      Promise.resolve(
        userId === ME ? world.mine ?? [] : world.theirs ?? [],
      )),
    recordsById: (ids) =>
      Promise.resolve(
        (world.theirs ?? []).filter((r) => ids.includes(r.record_id)),
      ),
  };
  const parts: FriendParts = {
    store,
    fit: {
      loadReader: () =>
        Promise.resolve({
          active: true,
          display_name: "me" in world ? world.me! : "시호",
        }),
      loadProducts: (ids) =>
        Promise.resolve(
          BOTTLES.filter((b) => ids.includes(b.id)).map((b) =>
            productRow(b, null)
          ),
        ),
    },
  };
  return { parts, asked };
}

async function call(parts: FriendParts, route: string, body: unknown) {
  const response = await handleFriendsRequest(
    new Request(`https://x.test/functions/v1/friends${route}`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(body),
    }),
    {
      ...parts,
      active: () => Promise.resolve(true),
    },
    () => Promise.resolve({ user_id: ME }),
  );
  // deno-lint-ignore no-explicit-any
  return { status: response.status, body: await response.json() as any };
}

Deno.test("friend feed: a note shows the bottle, the line, the revisit, and my fit", async () => {
  const { parts, asked } = partsOf({
    mine: [record(3, "want_again", 20)],
    theirs: [record(5, "want_again")],
    notes: [noteRow(5)],
  });
  const feed = (await call(parts, "/feed", {})).body;
  equal(feed.has_more, false);
  equal(feed.notes.length, 1);
  const [one] = feed.notes;
  equal(one.id, recordId(5));
  equal(one.friend, { id: FRIEND, name: "도윤" });
  equal(one.drink.name, "다른 피트 몰트");
  equal(one.note, "달큰해요");
  equal(one.revisit, "want_again");
  // The friend's own answer, as the questionnaire words it.
  equal(one.revisit_label, "꼭 다시 마시고 싶어요");
  equal(one.drink.name_en, null);
  // Nobody reacted: all four kinds, in order, with 0.
  equal(one.reactions, [
    { kind: "cheers", count: 0, mine: false },
    { kind: "yummy", count: 0, mine: false },
    { kind: "tried", count: 0, mine: false },
    { kind: "drink_together", count: 0, mine: false },
  ]);
  assert(["star", "neutral"].includes(one.badge), `badge ${one.badge}`);
  assert(one.fit_line.startsWith("시호님 입맛에는 "), one.fit_line);
  // Who they drank with, where, the price and the shop are never in it.
  equal(Object.keys(one).sort(), [
    "appearance",
    "aromas",
    "badge",
    "drink",
    "facts",
    "fit_line",
    "friend",
    "id",
    "levels",
    "note",
    "pairing",
    "rating",
    "reactions",
    "recorded_at",
    "revisit",
    "revisit_label",
    "serving",
    "vintage",
  ]);
  equal(one.rating, null);
  equal(one.pairing, null);
  equal(asked.notes, [[ME, null, FEED_PAGE + 1, undefined]]);
});

Deno.test("friend feed: pages by the last note's time, and a member without records gets no fit", async () => {
  const notes = Array.from(
    { length: FEED_PAGE + 1 },
    (_, i) => noteRow(1, i + 1),
  );
  const { parts, asked } = partsOf({ notes });
  const feed = (await call(parts, "/feed", { before: "2026-12-30T00:00:00Z" }))
    .body;
  equal(feed.notes.length, FEED_PAGE);
  equal(feed.has_more, true);
  equal(feed.notes[0].badge, "no_info");
  equal(feed.notes[0].revisit, null);
  equal(feed.notes[0].revisit_label, null);
  equal(asked.notes, [[ME, "2026-12-30T00:00:00Z", FEED_PAGE + 1, undefined]]);
  equal((await call(parts, "/feed", { before: "어제" })).status, 400);
});

Deno.test("note sharing: reads and sets whether one record of the member's own is shown", async () => {
  const { parts, asked } = partsOf({});
  equal(
    (await call(parts, "/sharing", { record_id: recordId(1) })).body,
    { record_public: false },
  );
  equal(
    (await call(parts, "/sharing/set", {
      record_id: recordId(1),
      public: true,
    })).body,
    { record_public: true },
  );
  // A record is always asked for; setting needs the choice; not one's own is 404.
  equal((await call(parts, "/sharing", {})).status, 400);
  equal(
    (await call(parts, "/sharing/set", { record_id: recordId(1) })).status,
    400,
  );
  equal(
    (await call(parts, "/sharing/set", {
      record_id: recordId(1),
      public: "yes",
    })).status,
    400,
  );
  equal(
    (await call(parts, "/sharing/set", {
      record_id: recordId(9),
      public: true,
    })).status,
    404,
  );
  equal(asked.sharing.slice(0, 2), [
    [ME, recordId(1), null],
    [ME, recordId(1), true],
  ]);
});

const RED_WINE: Drink = {
  id: id(1),
  name: "부르고뉴 피노",
  name_en: null,
  category: "red_wine",
  category_key: "wine",
  style_key: "red_wine",
  style_label: "레드 와인",
  abv: 13,
  country_code: "FR",
  region: null,
  photo_url: null,
};

Deno.test("friend feed: a note carries what the friend felt, in words, and never the price, place or company", async () => {
  const reading = {
    answers: {
      revisit: "want_again",
      gauges: [
        { axis: "sweetness", level: 2 },
        { axis: "body", level: 3 },
        { axis: "finish_length", level: 5 },
        { axis: "tannin", level: 4, stepless: true },
      ],
      aromas: [],
    },
    bottle: {
      category: "wine",
      style_key: "red_wine",
      grapes: ["pinot_noir"],
      producer: "도멘",
      region_key: "jp_niigata",
    },
  } as unknown as LoadedRecord["reading"];
  // What the database might hand over beyond what friends may read.
  const written = {
    appearance: "ruby",
    appearance_texture: "medium",
    serving: ["decanting", "no_such_key"],
    palate_aromas: ["apple"],
    finish_aromas: ["pear", "apple"],
    rating: 4.5,
    pairing: "치즈",
    vintage_year: null,
    purchase_price_won: 99000,
    purchase_place: "restaurant_pub",
    companion_place: "한강 친구들과",
  } as unknown as SharedTastingNote;
  const { parts } = partsOf({
    notes: [noteRow(1)],
    theirs: [{
      record_id: recordId(1),
      drink_id: id(1),
      recorded_at: "2026-12-01T00:00:00Z",
      reading,
    }],
    written: new Map([[recordId(1), written]]),
  });
  parts.store.drinks = () => Promise.resolve([RED_WINE]);
  parts.store.cardNotes = () =>
    Promise.resolve(
      new Map([[recordId(1), {
        engine_version: "card-facts-v3",
        note: {
          original_name: null,
          facts: [],
          nose: [],
          balance: [],
          texture: [],
          revisit: null,
          appearance: null,
          serving: null,
        },
      }]]),
    );
  const [one] = (await call(parts, "/feed", {})).body.notes;
  // The sheet rides the feed item with the friend's entries and none of the private ones.
  equal(one.sheet.entries.rating, 4.5);
  equal(one.sheet.entries.memo, "달큰해요");
  equal(one.sheet.entries.price_won, null);
  equal(one.sheet.entries.purchase_place, null);
  equal(one.sheet.entries.companion_place, null);
  assert(!JSON.stringify(one).includes("99000"));
  assert(!JSON.stringify(one).includes("한강"));
  equal(one.rating, 4.5);
  equal(one.pairing, "치즈");
  equal(one.summary, undefined);
  equal(one.memos, undefined);
  // The friend's hashtags say what they minded: they are not sent.
  equal(one.tags, undefined);
  // Questionnaire order; an unanswered sense and a step never asked are left out.
  equal(
    one.levels.map((
      { key, label, value }: { key: string; label: string; value: string },
    ) => ({ key, label, value })),
    [
      { key: "axis:sweetness", label: "당도", value: "드라이" },
      { key: "axis:body", label: "바디", value: "미디엄" },
      { key: "axis:finish_length", label: "여운", value: "롱 피니시" },
    ],
  );
  // A sense carries no help: the tasting note never had any on its gauges.
  assert(one.levels.every((level: { help?: unknown }) => !("help" in level)));
  equal(
    one.aromas.map(({ key, label }: { key: string; label: string }) => ({
      key,
      label,
    })),
    [
      { key: "aroma:apple", label: "사과" },
      { key: "aroma:pear", label: "배" },
    ],
  );
  // The drawings are the tasting note's own: a colour's swatch, a texture's glass.
  equal(one.appearance.color, "루비");
  equal(one.appearance.color_key, "ruby");
  assert(/^#[0-9a-fA-F]{6}$/.test(one.appearance.color_swatch));
  equal(one.appearance.texture, "매끄럽고 적당함");
  equal(one.appearance.texture_key, "medium");
  assert(one.appearance.texture_icon.startsWith("legs_"));
  equal(one.serving, [{ key: "decanting", label: "디캔팅" }]);
  // The help comes with the item as the card carries it, where the dictionary has one.
  const helped = [...one.aromas, ...one.facts].filter((
    item: { help?: unknown },
  ) => item.help);
  assert(helped.length > 0, "some term carries its help");
  for (const { label, help } of helped) {
    assert(
      typeof help.word === "string" && help.label && help.kind &&
        help.description,
      JSON.stringify(help),
    );
    assert(help.key === undefined || /^\w+:\w+$/.test(help.key), help.key);
    assert(label.length > 0);
  }
  equal(one.vintage, "NV");
  // The facts are the detail screen's chips: a hard term carries the dictionary's help, a plain one none.
  const grape = one.facts.find((fact: { label: string }) =>
    fact.label === "품종"
  );
  equal(grape.value, "피노 누아");
  equal(grape.help.word, "피노 누아");
  equal(grape.help.key, "grape:pinot_noir");
  equal(grape.help.kind, "품종");
  assert(one.facts.some((fact: { label: string }) => fact.label === "생산자"));
  // Each sense comes with its step for the bar, never a word-only row.
  for (const level of one.levels) {
    assert(level.level >= 1 && level.level <= 5, JSON.stringify(level));
  }
  // The sheet's entries name the private fields, always as null (checked above).
  const said = JSON.stringify({ ...one, sheet: undefined });
  for (
    const secret of [
      "99000",
      "restaurant_pub",
      "한강",
      "companion",
      "price",
      "purchase",
    ]
  ) {
    assert(!said.includes(secret), `${secret} leaked`);
  }
});

Deno.test("friend feed: one friend's notes only, and a stranger's id is 404", async () => {
  const { parts, asked } = partsOf({
    mine: [record(3, "want_again", 20)],
    theirs: [record(5, "want_again")],
    notes: [noteRow(5)],
  });
  const feed = (await call(parts, "/feed", { friend_id: FRIEND })).body;
  equal(feed.notes.length, 1);
  equal(asked.notes, [[ME, null, FEED_PAGE + 1, FRIEND]]);
  const stranger = "a0000000-0000-4000-8000-000000000009";
  equal((await call(parts, "/feed", { friend_id: stranger })).status, 404);
  equal((await call(parts, "/feed", { friend_id: "x" })).status, 400);
  // The stranger's notes were never asked for.
  equal(asked.notes.length, 1);
});

Deno.test("friend feed: the fit line starts with the member's name, or 내 입맛에는 without one, and is null without a verdict", async () => {
  const world = {
    mine: [record(3, "want_again", 20)],
    theirs: [record(5, "want_again")],
    notes: [noteRow(5)],
  };
  const named = (await call(partsOf(world).parts, "/feed", {})).body.notes[0];
  assert(named.fit_line.startsWith("시호님 입맛에는 "), named.fit_line);
  const nameless =
    (await call(partsOf({ ...world, me: null }).parts, "/feed", {}))
      .body.notes[0];
  assert(nameless.fit_line.startsWith("내 입맛에는 "), nameless.fit_line);
  const bare = (await call(partsOf({ notes: [noteRow(5)] }).parts, "/feed", {}))
    .body.notes[0];
  equal(bare.badge, "no_info");
  equal(bare.fit_line, null);
});

Deno.test("bottle share: a signed-in viewer's read says how the bottle fits them; the public read does not", async () => {
  const { parts } = partsOf({ mine: [record(3, "want_again", 20)] });
  parts.store.shareOf = () =>
    Promise.resolve({
      sender_id: FRIEND,
      sender_name: "도윤",
      drink_id: id(5),
      message: null,
      record_id: null,
      note: null,
    });
  const own = await bottleShare(parts, "token", ME);
  assert(own.badge && own.badge !== "no_info", `badge ${own.badge}`);
  assert(own.fit_line!.startsWith("시호님 입맛에는 "), `${own.fit_line}`);
  const open = await bottleShare(parts, "token");
  equal("badge" in open, false);
  equal("fit_line" in open, false);
});

Deno.test("own feed: mine answers the member's own notes with no fit, ignores friend_id, and pages", async () => {
  const own = (n: number, at = n): FriendNoteRow => ({
    ...noteRow(n, at),
    friend_id: ME,
    friend_name: "시호",
  });
  const { parts, asked } = partsOf({
    mine: [record(3, "want_again", 20)],
    notes: [noteRow(5)],
  });
  const store = parts.store;
  const seen: unknown[][] = [];
  store.ownNotes = (...args) => {
    seen.push(args);
    return Promise.resolve([own(5, 9), own(4, 8)]);
  };
  // Record 9 has a card, record 8 none.
  store.cardIds = (ids) =>
    Promise.resolve(
      new Map(ids.includes(recordId(9)) ? [[recordId(9), CARD]] : []),
    );
  const feed = (await call(parts, "/feed", {
    mine: true,
    friend_id: FRIEND,
    before: "2026-12-30T00:00:00Z",
  })).body;
  equal(seen, [[ME, "2026-12-30T00:00:00Z", FEED_PAGE + 1]]);
  // The friend feed is not asked at all.
  assert(!asked.notes);
  equal(feed.notes.map((n: { id: string }) => n.id), [
    recordId(9),
    recordId(8),
  ]);
  const [first] = feed.notes;
  equal(first.friend, { id: ME, name: "시호" });
  // An own note opens its record through the card; one without stays plain.
  equal(first.card_id, CARD);
  assert(!("card_id" in feed.notes[1]));
  equal(first.badge, "no_info");
  assert(first.fit_line === null || first.fit_line === undefined);
  equal(feed.has_more, false);

  // A full page says there are older notes.
  store.ownNotes = () =>
    Promise.resolve(
      Array.from({ length: FEED_PAGE + 1 }, (_, i) => own(5, 100 + i)),
    );
  const full = (await call(parts, "/feed", { mine: true })).body;
  equal(full.notes.length, FEED_PAGE);
  equal(full.has_more, true);
});
