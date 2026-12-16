// 친구 노트 as the friends endpoint answers them, over a
// store held in memory and the fit check as it runs.
import "../dictionary_help_fixture.ts";
import "../producer_styles_fixture.ts";
import { assert, same as equal } from "../helpers/assert.ts";
import type { Drink } from "../../_shared/contract/api.g.ts";
import type {
  FriendNoteRow,
  FriendStore,
} from "../../_shared/friends/store.ts";
import type { LoadedRecord } from "../../_shared/record_reading/load_record_readings.ts";
import { productRow } from "../../_shared/taste_fit/repository.ts";
import { FEED_PAGE, type FriendParts } from "../../_shared/friends/notes.ts";
import { handleFriendsRequest } from "../../friends/index.ts";
import { QUIET_STORE } from "./fakes.ts";

const ME = "a0000000-0000-4000-8000-000000000001";
const FRIEND = "a0000000-0000-4000-8000-000000000002";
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
  curious: 2,
  curious_mine: false,
});

type World = {
  mine?: LoadedRecord[];
  theirs?: LoadedRecord[];
  notes?: FriendNoteRow[];
};

function partsOf(world: World) {
  const asked: Record<string, unknown[]> = {};
  const note = (name: string, ...args: unknown[]) => {
    (asked[name] ??= []).push(args);
  };
  const store: FriendStore = {
    ...QUIET_STORE,
    of: () => Promise.resolve([{ id: FRIEND, name: "도윤" }]),
    inviteFor: () => Promise.reject(new Error("unused")),
    inviter: () => Promise.resolve(null),
    accept: () => Promise.reject(new Error("unused")),
    end: () => Promise.resolve(),
    drinks: (ids) =>
      Promise.resolve(ids.flatMap((i) => {
        const n = BOTTLES.findIndex((b) => b.id === i);
        return n < 0 ? [] : [drink(n + 1)];
      })),
    notes: (
      ...args
    ) => (note("notes", ...args), Promise.resolve(world.notes ?? [])),
    toggleCurious: (
      userId,
      rid,
    ) => (note("curious", userId, rid),
      Promise.resolve(
        rid === recordId(1) ? { count: 3, mine: true } : null,
      )),
    sharing: (
      userId,
      change,
    ) => (note("sharing", userId, change),
      Promise.resolve(
        change.recordId && change.recordId !== recordId(1) ? null : {
          share_new: change.shareNew ?? null,
          ...(change.recordId
            ? { record: { id: change.recordId, public: change.shown ?? false } }
            : {}),
        },
      )),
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
    { ...parts, active: () => Promise.resolve(true) },
    () => Promise.resolve({ user_id: ME }),
  );
  // deno-lint-ignore no-explicit-any
  return { status: response.status, body: await response.json() as any };
}

Deno.test("friend feed: a note shows the bottle, the line, the revisit, my fit and the curious count", async () => {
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
  equal(one.curious, { count: 2, mine: false });
  assert(["star", "neutral"].includes(one.badge), `badge ${one.badge}`);
  // Who they drank with, where, the price and the shop are never in it.
  equal(Object.keys(one).sort(), [
    "badge",
    "curious",
    "drink",
    "friend",
    "id",
    "note",
    "recorded_at",
    "revisit",
  ]);
  equal(asked.notes, [[ME, null, FEED_PAGE + 1]]);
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
  equal(asked.notes, [[ME, "2026-12-30T00:00:00Z", FEED_PAGE + 1]]);
  equal((await call(parts, "/feed", { before: "어제" })).status, 400);
});

Deno.test("friend feed: 나도 궁금해요 reaches only a note the member sees", async () => {
  const { parts, asked } = partsOf({});
  equal((await call(parts, "/feed/curious", { record_id: recordId(1) })).body, {
    count: 3,
    mine: true,
  });
  equal(
    (await call(parts, "/feed/curious", { record_id: recordId(2) })).status,
    404,
  );
  equal((await call(parts, "/feed/curious", { record_id: "x" })).status, 400);
});

Deno.test("note sharing: reads, sets for new records and for one record of the member's own", async () => {
  const { parts, asked } = partsOf({});
  equal((await call(parts, "/sharing", {})).body, { share_new: null });
  // The app sends what it leaves out as null.
  equal((await call(parts, "/sharing", { record_id: null })).status, 200);
  equal(
    (await call(parts, "/sharing/set", {
      share_new: true,
      record_id: recordId(1),
      public: true,
    })).body,
    { share_new: true, record: { id: recordId(1), public: true } },
  );
  // Reading never changes anything, whatever the body carries.
  await call(parts, "/sharing", { record_id: recordId(1) });
  equal((await call(parts, "/sharing/set", { public: true })).status, 400);
  equal((await call(parts, "/sharing/set", { share_new: "yes" })).status, 400);
  equal(
    (await call(parts, "/sharing/set", {
      record_id: recordId(9),
      public: true,
    }))
      .status,
    404,
  );
  equal(asked.sharing.slice(0, 4), [
    [ME, { recordId: null, shareNew: null, shown: null }],
    [ME, { recordId: null, shareNew: null, shown: null }],
    [ME, { recordId: recordId(1), shareNew: true, shown: true }],
    [ME, { recordId: recordId(1), shareNew: null, shown: null }],
  ]);
});
