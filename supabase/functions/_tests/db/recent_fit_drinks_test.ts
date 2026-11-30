import { PGlite } from "npm:@electric-sql/pglite@0.3.14";
import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { asRole, asUser, refusal, sortedJson } from "../helpers/db_session.ts";
import { same } from "../helpers/assert.ts";

// 최근 찾은 술: each fit page a member opens puts its bottle on top of their
// list, one row per bottle, the last twenty kept. The list reads as search
// rows, newest first; the member clears it at once. Nobody else reads it,
// and no client touches the table itself.

const OWNER = "a0000000-0000-4000-8000-000000000081";
const STRANGER = "a0000000-0000-4000-8000-000000000082";
const UNFINISHED = "a0000000-0000-4000-8000-000000000083";
const WINE = "c0000000-0000-4000-8000-000000000031";
const SHOWN = "b0000000-0000-4000-8000-000000000031";
const SECOND = "b0000000-0000-4000-8000-000000000032";
const DRAFT = "b0000000-0000-4000-8000-000000000033";
/** Twenty-one more bottles, to pass the number kept. */
const MANY = Array.from(
  { length: 21 },
  (_, i) => `b0000000-0000-4000-8000-0000000001${String(i).padStart(2, "0")}`,
);

async function setUp(): Promise<PGlite> {
  const db = await createSupabaseLikeDatabase();
  await db.exec(`
    insert into auth.users (id, email, raw_app_meta_data, last_sign_in_at) values
      ('${OWNER}', 'owner@example.test', '{"provider":"kakao"}', now()),
      ('${STRANGER}', 'stranger@example.test', '{"provider":"kakao"}', now()),
      ('${UNFINISHED}', 'unfinished@example.test', '{"provider":"kakao"}', now());
    insert into public.alcohol_categories (id, category_key, name_ko, sort_order, interest_key) values
      ('${WINE}', 'wine', '와인', 1, 'wine');
    insert into public.alcohol_items
      (id, name_ko, name_en, alcohol_category_id, abv_percent, country_code, publish_status, published_at)
    values
      ('${SHOWN}', '샤토 테스트', 'Chateau Test', '${WINE}', 13.5, 'FR', 'published', now()),
      ('${SECOND}', '두 번째 병', null, '${WINE}', null, null, 'published', now()),
      ('${DRAFT}', '아직 안 나온 병', null, '${WINE}', null, null, 'staging', null),
      ${
    MANY.map((id, i) =>
      `('${id}', '병 ${i}', null, '${WINE}', null, null, 'published', now())`
    ).join(",\n      ")
  };
    insert into public.catalog_media_assets (alcohol_item_id, media_path, publish_status, published_at) values
      ('${SHOWN}', 'wine/${SHOWN}.webp', 'published', now());
  `);
  for (const [user, name] of [[OWNER, "주인장"], [STRANGER, "손님"]]) {
    await asUser(db, user, () =>
      db.query(
        `select public.soolgyul_complete_my_profile(
           gen_random_uuid(), $1, date '1990-03-21', true, 'soolgyul-terms-v1',
           'soolgyul-privacy-v1', 'soolgyul-marketing-v1', true, true, false)`,
        [name],
      ));
  }
  return db;
}

type Row = { id: string; viewed_at: string } & Record<string, unknown>;

const note = (db: PGlite, item: string) =>
  db.query("select public.soolgyul_note_my_fit_view($1)", [item]);
const clear = (db: PGlite) =>
  db.query("select public.soolgyul_clear_my_recent_fit_drinks()");
async function list(db: PGlite, limit?: number): Promise<Row[]> {
  const { rows } = await db.query<{ list: Row[] }>(
    limit === undefined
      ? "select public.soolgyul_my_recent_fit_drinks() as list"
      : "select public.soolgyul_my_recent_fit_drinks($1) as list",
    limit === undefined ? [] : [limit],
  );
  return rows[0].list;
}
/** Sets when the owner opened [item], to order rows without waiting. */
const openedAt = (db: PGlite, item: string, at: string) =>
  db.exec(
    `update public.user_recent_fit_drinks set viewed_at = '${at}'
     where alcohol_item_id = '${item}'`,
  );

Deno.test("an opened fit page puts its bottle on top, once, as a search row", async () => {
  const db = await setUp();
  try {
    await asUser(db, OWNER, async () => {
      await note(db, SHOWN);
      await note(db, SECOND);
    });
    await openedAt(db, SHOWN, "2026-11-01T00:00:00Z");
    await openedAt(db, SECOND, "2026-11-02T00:00:00Z");
    await asUser(db, OWNER, async () => {
      same(
        (await list(db)).map((row) => row.id),
        [SECOND, SHOWN],
        "newest first",
      );
      // Opened again: the same bottle moves up, not in twice.
      await note(db, SHOWN);
      const rows = await list(db);
      same(rows.map((row) => row.id), [SHOWN, SECOND], "opened again");
      same(
        sortedJson(rows[0]),
        sortedJson({
          id: SHOWN,
          viewed_at: rows[0].viewed_at,
          name_ko: "샤토 테스트",
          name_en: "Chateau Test",
          category_key: "wine",
          style_key: null,
          style_label: "와인",
          abv_percent: 13.5,
          media_path: `wine/${SHOWN}.webp`,
          country_code: "FR",
          region: null,
        }),
        "a search row",
      );
      same((await list(db, 1)).map((row) => row.id), [SHOWN], "a shorter list");
    });

    // A bottle taken off the shelf leaves the list and comes back with it.
    await db.exec(
      `update public.alcohol_items set publish_status = 'withdrawn' where id = '${SHOWN}'`,
    );
    await asUser(db, OWNER, async () => {
      same((await list(db)).map((row) => row.id), [SECOND], "unpublished");
    });
    await db.exec(
      `update public.alcohol_items set publish_status = 'published' where id = '${SHOWN}'`,
    );

    await asUser(db, OWNER, async () => {
      await clear(db);
      same(await list(db), [], "cleared");
    });
  } finally {
    await db.close();
  }
});

Deno.test("only the last twenty stay, and the list shows ten unless asked", async () => {
  const db = await setUp();
  try {
    for (const [i, item] of MANY.entries()) {
      await asUser(db, OWNER, () => note(db, item));
      await openedAt(
        db,
        item,
        `2026-11-01T00:${String(i).padStart(2, "0")}:00Z`,
      );
    }
    const kept = await db.query<{ item: string }>(
      `select alcohol_item_id::text as item from public.user_recent_fit_drinks
       order by viewed_at`,
    );
    // The twenty-first opened pushes the first out.
    same(kept.rows.map((row) => row.item), MANY.slice(1), "twenty kept");
    await asUser(db, OWNER, async () => {
      same(
        (await list(db)).map((row) => row.id),
        MANY.slice(-10).reverse(),
        "ten shown",
      );
      same((await list(db, 50)).length, 20, "never more than twenty");
    });
  } finally {
    await db.close();
  }
});

Deno.test("the list is the owner's alone, and only a finished sign-up adds to it", async () => {
  const db = await setUp();
  try {
    await asUser(db, OWNER, () => note(db, SHOWN));

    await asUser(db, STRANGER, async () => {
      same(await list(db), [], "a stranger's list is empty");
      // Clearing one's own list touches nobody else's.
      await clear(db);
    });
    const still = await db.query("select 1 from public.user_recent_fit_drinks");
    same(still.rows.length, 1, "the owner's row is still there");

    await asUser(db, OWNER, async () => {
      for (
        const [call, message] of [
          [() => note(db, DRAFT), "drink_not_found"],
          [
            () => note(db, "b0000000-0000-4000-8000-0000000000ff"),
            "drink_not_found",
          ],
          // The table takes nothing from a client, only the functions do.
          [
            () => db.query("select * from public.user_recent_fit_drinks"),
            "permission denied",
          ],
          [
            () =>
              db.query(
                `insert into public.user_recent_fit_drinks (user_id, alcohol_item_id)
                 values ('${OWNER}', '${SECOND}')`,
              ),
            "permission denied",
          ],
          [
            () => db.query("delete from public.user_recent_fit_drinks"),
            "permission denied",
          ],
        ] as [() => Promise<unknown>, string][]
      ) {
        const refused = await refusal(call);
        if (!refused?.includes(message)) {
          throw new Error(`expected ${message}, got ${refused}`);
        }
      }
    });

    await asUser(db, UNFINISHED, async () => {
      const refused = await refusal(() => note(db, SHOWN));
      if (!refused?.includes("active_account_required")) {
        throw new Error(`an unfinished sign-up added: ${refused}`);
      }
    });

    await asRole(db, "anon", null, async () => {
      for (
        const call of [
          () => note(db, SHOWN),
          () => clear(db),
          () => list(db),
          () => db.query("select * from public.user_recent_fit_drinks"),
        ]
      ) {
        const refused = await refusal(call);
        if (!refused?.includes("permission denied")) {
          throw new Error(`a visitor reached the recent list: ${refused}`);
        }
      }
    });

    // The list goes with the account.
    await db.exec(`delete from auth.users where id = '${OWNER}'`);
    const left = await db.query("select 1 from public.user_recent_fit_drinks");
    same(left.rows.length, 0, "the account's rows go with it");
  } finally {
    await db.close();
  }
});
