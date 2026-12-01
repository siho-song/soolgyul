import { PGlite } from "npm:@electric-sql/pglite@0.3.14";
import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { asRole, asUser, refusal, sortedJson } from "../helpers/db_session.ts";
import { same } from "../helpers/assert.ts";

// 저장한 술: the save-drink function saves a published bottle for a member
// who finished signing up, with the badge it judged; the member takes it out
// again. The taste-fit function reads the list for the member as the
// contract's Drinks, newest first, of one 주종 or all. Nobody else reads it,
// and no client reads or writes the table or saves directly.

const OWNER = "a0000000-0000-4000-8000-000000000071";
const STRANGER = "a0000000-0000-4000-8000-000000000072";
const UNFINISHED = "a0000000-0000-4000-8000-000000000073";
const WINE = "c0000000-0000-4000-8000-000000000021";
const SHOWN = "b0000000-0000-4000-8000-000000000021";
const SECOND = "b0000000-0000-4000-8000-000000000022";
const DRAFT = "b0000000-0000-4000-8000-000000000023";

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
      ('${DRAFT}', '아직 안 나온 병', null, '${WINE}', null, null, 'staging', null);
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

type Page = { total: number; drinks: { id: string }[] };

/** Saves as the save-drink function does, with the service role. */
const save = (
  db: PGlite,
  user: string,
  item: string,
  badge: string | null = null,
) =>
  db.query("select public.soolgyul_save_drink_for($1, $2, $3)", [
    user,
    item,
    badge,
  ]);
const unsave = (db: PGlite, item: string) =>
  db.query("select public.soolgyul_unsave_my_drink($1)", [item]);
async function isSaved(db: PGlite, item: string): Promise<boolean> {
  const { rows } = await db.query<{ saved: boolean }>(
    "select public.soolgyul_is_my_drink_saved($1) as saved",
    [item],
  );
  return rows[0].saved;
}
/** [user]'s list as the taste-fit function reads it. */
async function list(
  db: PGlite,
  user: string,
  offset = 0,
  kind: string | null = null,
): Promise<Page> {
  const { rows } = await db.query<{ page: Page }>(
    "select public.soolgyul_get_saved_drinks_for($1, $2, $3) as page",
    [user, offset, kind],
  );
  return rows[0].page;
}

Deno.test("a member saves a bottle with its badge, lists it and takes it out", async () => {
  const db = await setUp();
  try {
    await save(db, OWNER, SHOWN, "star");
    // Saving again changes neither the day nor the badge judged first.
    await save(db, OWNER, SHOWN, "caution");
    await save(db, OWNER, SECOND);
    await db.exec(`
      update public.user_saved_drinks set created_at = '2026-11-01T00:00:00Z'
        where alcohol_item_id = '${SHOWN}';
      update public.user_saved_drinks set created_at = '2026-11-02T00:00:00Z'
        where alcohol_item_id = '${SECOND}';
    `);
    const kept = await db.query<{ item: string; fit_badge: string | null }>(
      `select alcohol_item_id::text as item, fit_badge from public.user_saved_drinks
       order by created_at`,
    );
    same(kept.rows, [
      { item: SHOWN, fit_badge: "star" },
      { item: SECOND, fit_badge: null },
    ], "kept rows");

    const page = await list(db, OWNER);
    same(page.total, 2, "total");
    same(
      page.drinks.map((drink) => drink.id),
      [SECOND, SHOWN],
      "newest first",
    );
    // jsonb hands the keys back in its own order.
    same(
      sortedJson(page.drinks[1]),
      sortedJson({
        id: SHOWN,
        name: "샤토 테스트",
        name_en: "Chateau Test",
        category: "other",
        category_key: "wine",
        style_key: null,
        style_label: "와인",
        abv: 13.5,
        country_code: "FR",
        region: null,
        photo_url:
          `/storage/v1/object/public/alcohol-product-images/wine/${SHOWN}.webp`,
      }),
      "a Drink",
    );
    same(
      (await list(db, OWNER, 1)).drinks.map((drink) => drink.id),
      [SHOWN],
      "second page",
    );
    // One 주종 at a time, counted on its own.
    same((await list(db, OWNER, 0, "wine")).total, 2, "the wines");
    same((await list(db, OWNER, 0, "whisky")).total, 0, "no whisky");

    await asUser(db, OWNER, async () => {
      // The heart asks whether one drink is saved.
      same(await isSaved(db, SHOWN), true, "a saved drink");
      same(await isSaved(db, DRAFT), false, "a drink not saved");

      await unsave(db, SECOND);
      await unsave(db, SECOND);
    });
    same(
      (await list(db, OWNER)).drinks.map((drink) => drink.id),
      [SHOWN],
      "taken out",
    );

    // A bottle taken off the shelf leaves the list and comes back with it.
    await db.exec(
      `update public.alcohol_items set publish_status = 'withdrawn' where id = '${SHOWN}'`,
    );
    same(
      (await list(db, OWNER)).total,
      0,
      "an unpublished bottle is not listed",
    );
  } finally {
    await db.close();
  }
});

Deno.test("saved bottles are the owner's alone, and only a finished sign-up saves", async () => {
  const db = await setUp();
  try {
    await save(db, OWNER, SHOWN, "neutral");
    // The fifth verdict, 낯설 수 있음, is kept like the others.
    await save(db, STRANGER, SHOWN, "unfamiliar");
    const kept = await db.query<{ fit_badge: string }>(
      `select fit_badge from public.user_saved_drinks where user_id = '${STRANGER}'`,
    );
    same(kept.rows.map((row) => row.fit_badge), ["unfamiliar"], "kept");
    await asUser(db, STRANGER, () => unsave(db, SHOWN));

    same((await list(db, STRANGER)).total, 0, "a stranger's list is empty");
    await asUser(db, STRANGER, async () => {
      same(await isSaved(db, SHOWN), false, "another's save is not theirs");
      const refused = await refusal(() =>
        db.query("select * from public.user_saved_drinks")
      );
      if (!refused?.includes("permission denied")) {
        throw new Error(`the table was readable: ${refused}`);
      }
      // Taking out what one never saved touches nobody else's.
      await unsave(db, SHOWN);
    });
    const still = await db.query("select 1 from public.user_saved_drinks");
    same(still.rows.length, 1, "the owner's row is still there");

    for (
      const [call, message] of [
        [() => save(db, OWNER, DRAFT), "drink_not_found"],
        [
          () => save(db, OWNER, "b0000000-0000-4000-8000-0000000000ff"),
          "drink_not_found",
        ],
        [() => save(db, OWNER, SHOWN, "great"), "fit_badge_invalid"],
        [() => save(db, UNFINISHED, SHOWN), "active_account_required"],
      ] as [() => Promise<unknown>, string][]
    ) {
      const refused = await refusal(call);
      if (!refused?.includes(message)) {
        throw new Error(`expected ${message}, got ${refused}`);
      }
    }

    await asUser(db, OWNER, async () => {
      for (
        const [call, message] of [
          // A member saves only through the function, which judges the badge.
          [() => save(db, OWNER, SECOND, "star"), "permission denied"],
          // and reads the list only through the fit function.
          [() => list(db, OWNER), "permission denied"],
          // The table takes no write from a client, only the functions do.
          [
            () =>
              db.query(
                `insert into public.user_saved_drinks (user_id, alcohol_item_id)
                 values ('${OWNER}', '${SECOND}')`,
              ),
            "permission denied",
          ],
          [
            () => db.query("delete from public.user_saved_drinks"),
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

    await asRole(db, "anon", null, async () => {
      for (
        const call of [
          () => save(db, OWNER, SHOWN),
          () => unsave(db, SHOWN),
          () => list(db, OWNER),
          () => db.query("select * from public.user_saved_drinks"),
        ]
      ) {
        const refused = await refusal(call);
        if (!refused?.includes("permission denied")) {
          throw new Error(`a visitor reached saved drinks: ${refused}`);
        }
      }
    });

    // The list goes with the account.
    await db.exec(`delete from auth.users where id = '${OWNER}'`);
    const left = await db.query("select 1 from public.user_saved_drinks");
    same(left.rows.length, 0, "the account's rows go with it");
  } finally {
    await db.close();
  }
});
