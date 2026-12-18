// 아끼는 술 as the endpoint answers it, over records held in memory.
import { assert, same as equal } from "../helpers/assert.ts";
import type { Drink } from "../../_shared/contract/api.g.ts";
import type {
  FavoriteChoiceRow,
  FavoritesStore,
} from "../../_shared/taste_fit/favorites.ts";
import { handleTasteFitRequest } from "../../taste-fit/index.ts";

const ME = "a0000000-0000-4000-8000-000000000001";
const R1 = "c0000000-0000-4000-8000-000000000001"; // 5 stars, old
const R2 = "c0000000-0000-4000-8000-000000000002"; // no stars, newest
const R3 = "c0000000-0000-4000-8000-000000000003"; // 5 stars, newer than R1
const R4 = "c0000000-0000-4000-8000-000000000004"; // 3 stars
const THEIRS = "c0000000-0000-4000-8000-0000000000ee";

const drinkOf = (id: string): Drink => ({
  id,
  name: id,
  name_en: null,
  category: "whisky",
  category_key: "whisky",
  style_key: null,
  style_label: "싱글 몰트",
  abv: 40,
  country_code: null,
  region: null,
  photo_url: null,
});

const CARD1 = "c1000000-0000-4000-8000-000000000001";

/** The member's own records, and the list so far; the store orders as the database does. */
function memoryStore() {
  const own: Omit<FavoriteChoiceRow, "favorite">[] = [
    {
      record_id: R1,
      drink: drinkOf("d1"),
      rating: 5,
      memo: "좋았다",
      recorded_at: "2026-12-01T00:00:00Z",
    },
    {
      record_id: R2,
      drink: drinkOf("d2"),
      rating: null,
      memo: null,
      recorded_at: "2026-12-09T00:00:00Z",
    },
    {
      record_id: R3,
      drink: drinkOf("d3"),
      rating: 5,
      memo: null,
      recorded_at: "2026-12-05T00:00:00Z",
    },
    {
      record_id: R4,
      drink: drinkOf("d4"),
      rating: 3,
      memo: null,
      recorded_at: "2026-12-07T00:00:00Z",
    },
  ];
  const added = new Map<string, string>();
  let tick = 0;
  const store: FavoritesStore = {
    list: () =>
      Promise.resolve(
        own.filter((row) => added.has(row.record_id))
          .map((row) => ({
            ...row,
            added_at: added.get(row.record_id)!,
            // Only the first record has its card yet.
            card_id: row.record_id === R1 ? CARD1 : null,
          }))
          .sort((a, b) => b.added_at.localeCompare(a.added_at)),
      ),
    choices: () =>
      Promise.resolve(
        own.map((row) => ({ ...row, favorite: added.has(row.record_id) }))
          .sort((a, b) =>
            (b.rating ?? -1) - (a.rating ?? -1) ||
            b.recorded_at.localeCompare(a.recorded_at)
          ),
      ),
    set: (_userId, recordId, favorite) => {
      if (!own.some((row) => row.record_id === recordId)) {
        return Promise.resolve(null);
      }
      if (!favorite) added.delete(recordId);
      else if (!added.has(recordId)) {
        added.set(recordId, `2026-12-1${++tick}T00:00:00Z`);
      }
      return Promise.resolve(favorite);
    },
  };
  return store;
}

async function call(
  store: FavoritesStore,
  method: "GET" | "POST",
  body?: unknown,
  userId: string | null = ME,
  path = "favorites",
) {
  const response = await handleTasteFitRequest(
    new Request(`https://x.test/functions/v1/taste-fit/${path}`, {
      method,
      headers: { "Content-Type": "application/json" },
      body: body === undefined ? undefined : JSON.stringify(body),
    }),
    undefined,
    () => Promise.resolve(userId ? { user_id: userId } : null),
    undefined,
    store,
  );
  // deno-lint-ignore no-explicit-any
  return { status: response.status, body: await response.json() as any };
}

const recordIds = (rows: { record_id: string }[]) =>
  rows.map((row) => row.record_id);

Deno.test("favorites: add, list newest added first, remove", async () => {
  const store = memoryStore();
  equal((await call(store, "GET")).body, { drinks: [] });
  equal(
    (await call(store, "POST", { record_id: R1, favorite: true })).body,
    { favorite: true },
  );
  await call(store, "POST", { record_id: R2, favorite: true });
  // Adding one already on the list changes nothing.
  await call(store, "POST", { record_id: R1, favorite: true });
  const listed = (await call(store, "GET")).body.drinks;
  equal(recordIds(listed), [R2, R1]);
  // The stars and note are there when the member wrote them, left out when not.
  equal([listed[1].rating, listed[1].memo], [5, "좋았다"]);
  assert(!("rating" in listed[0]) && !("memo" in listed[0]), "empty sent");
  // The record's card opens it; a record without one leaves it out.
  equal(listed[1].card_id, CARD1);
  assert(!("card_id" in listed[0]), "no card sent");
  assert(
    listed[0].added_at && listed[0].recorded_at && listed[0].drink.id === "d2",
    "no drink or times",
  );

  equal(
    (await call(store, "POST", { record_id: R1, favorite: false })).body,
    { favorite: false },
  );
  equal(recordIds((await call(store, "GET")).body.drinks), [R2]);
  // Taking out one that is not on the list is fine.
  equal(
    (await call(store, "POST", { record_id: R1, favorite: false })).body,
    { favorite: false },
  );
});

Deno.test("favorites: someone else's or an unknown record is 404 record_not_found", async () => {
  const store = memoryStore();
  for (const favorite of [true, false]) {
    const refused = await call(store, "POST", { record_id: THEIRS, favorite });
    equal([refused.status, refused.body.error_code], [
      404,
      "record_not_found",
    ]);
  }
  equal((await call(store, "GET")).body, { drinks: [] });
});

Deno.test("favorites/records: stars first with none last, then newest, with the favorite flag", async () => {
  const store = memoryStore();
  await call(store, "POST", { record_id: R4, favorite: true });
  const choices = await call(
    store,
    "GET",
    undefined,
    ME,
    "favorites/records",
  );
  equal(choices.status, 200);
  const rows = choices.body.records;
  equal(recordIds(rows), [R3, R1, R4, R2]);
  equal(rows.map((row: { favorite: boolean }) => row.favorite), [
    false,
    false,
    true,
    false,
  ]);
  assert(!("rating" in rows[3]) && !("memo" in rows[3]), "empty sent");
  assert(rows[1].memo === "좋았다" && rows[0].recorded_at, "memo or time");
  assert(rows[0].drink.id === "d3", "drink");
  // Only reading is allowed there, and only signed in.
  equal(
    (await call(store, "POST", {}, ME, "favorites/records")).status,
    405,
  );
  equal(
    (await call(store, "GET", undefined, null, "favorites/records")).status,
    401,
  );
});

Deno.test("favorites: a bad body, a wrong method or no sign-in is refused", async () => {
  const store = memoryStore();
  for (
    const body of [
      {},
      { record_id: R1 },
      { drink_id: R1, favorite: true },
      { record_id: "x", favorite: true },
      { record_id: R1, favorite: "yes" },
    ]
  ) {
    const refused = await call(store, "POST", body);
    equal([refused.status, refused.body.error_code], [400, "note_invalid"]);
  }
  equal((await call(store, "GET", undefined, null)).status, 401);
  const wrong = await handleTasteFitRequest(
    new Request("https://x.test/functions/v1/taste-fit/favorites", {
      method: "DELETE",
    }),
  );
  equal(wrong.status, 405);
});
