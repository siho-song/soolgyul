import type { PGlite } from "npm:@electric-sql/pglite@0.3.14";
import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { asRole, asUser, refusal } from "../helpers/db_session.ts";
import { same } from "../helpers/assert.ts";

// The home's 인기 라인업 are kept on the server: a member is answered the
// cards, and only the taste-fit function reads a list's bottles.

const WHISKY = "c0000000-0000-4000-8000-000000000041";
const MEMBER = "a0000000-0000-4000-8000-000000000041";
const item = (n: number) => `e0000000-0000-4000-8000-0000000000${40 + n}`;
const photo = (n: number) =>
  `/storage/v1/object/public/alcohol-product-images/whisky/${item(n)}.webp`;

type Card = {
  key: string;
  kind: string;
  note: string;
  count: number;
  photos: string[];
};

async function setUp(): Promise<PGlite> {
  const db = await createSupabaseLikeDatabase();
  await db.exec(`
    insert into public.alcohol_categories (id, category_key, name_ko, sort_order)
      values ('${WHISKY}', 'whisky', '위스키', 2);
    insert into public.alcohol_items (id, name_ko, alcohol_category_id, publish_status, published_at) values
      ('${item(1)}', '글렌피딕 12년', '${WHISKY}', 'published', now()),
      ('${item(2)}', '발베니 12년 더블우드', '${WHISKY}', 'published', now()),
      ('${item(3)}', '메이커스 마크', '${WHISKY}', 'published', now()),
      ('${item(4)}', '탈리스커 10년', '${WHISKY}', 'published', now()),
      ('${item(5)}', '몽키 숄더', '${WHISKY}', 'published', now()),
      ('${item(6)}', '아란 10년', '${WHISKY}', 'staging', null);
    insert into public.catalog_media_assets (alcohol_item_id, media_path, publish_status, published_at) values
      ('${item(1)}', 'whisky/${item(1)}.webp', 'published', now()),
      ('${item(3)}', 'whisky/${item(3)}.webp', 'published', now()),
      ('${item(4)}', 'whisky/${item(4)}.webp', 'published', now()),
      ('${item(5)}', 'whisky/${item(5)}.webp', 'published', now());
    insert into public.home_lineups (lineup_key, alcohol_category_id, note, sort_order, is_shown) values
      ('starter_whisky', '${WHISKY}', '입문 필수', 2, true),
      ('mart_whisky', '${WHISKY}', '마트 5~10만 원대', 1, true),
      ('hidden_whisky', '${WHISKY}', '숨긴 목록', 3, false),
      ('empty_whisky', '${WHISKY}', '빈 목록', 4, true);
    insert into public.home_lineup_drinks (lineup_key, alcohol_item_id, sort_order) values
      ('mart_whisky', '${item(5)}', 5),
      ('mart_whisky', '${item(2)}', 1),
      ('mart_whisky', '${item(1)}', 2),
      ('mart_whisky', '${item(6)}', 3),
      ('mart_whisky', '${item(3)}', 4),
      ('mart_whisky', '${item(4)}', 6),
      ('starter_whisky', '${item(2)}', 1),
      ('hidden_whisky', '${item(1)}', 1),
      ('empty_whisky', '${item(6)}', 1);
    insert into auth.users (id, email, raw_app_meta_data, last_sign_in_at)
      values ('${MEMBER}', 'member@example.test', '{"provider":"kakao"}', now());
  `);
  return db;
}

Deno.test("the home's cards are the shown lineups with a published bottle, in their order, each with its count and first three photos", async () => {
  const db = await setUp();
  try {
    const { rows } = await asUser(
      db,
      MEMBER,
      () =>
        db.query<{ cards: Card[] }>(
          "select public.soolgyul_get_home_lineups() as cards",
        ),
    );
    same(rows[0].cards, [
      {
        key: "mart_whisky",
        kind: "whisky",
        note: "마트 5~10만 원대",
        // The bottle not published is not counted.
        count: 5,
        // The second bottle has no photo: the next three that have one.
        photos: [photo(1), photo(3), photo(5)],
      },
      {
        key: "starter_whisky",
        kind: "whisky",
        note: "입문 필수",
        count: 1,
        photos: [],
      },
    ], "the cards");

    const signedOut = await refusal(() =>
      asRole(
        db,
        "anon",
        null,
        () => db.query("select public.soolgyul_get_home_lineups()"),
      )
    );
    if (!signedOut?.includes("permission denied")) {
      throw new Error(`a caller without a session was answered: ${signedOut}`);
    }
  } finally {
    await db.close();
  }
});

Deno.test("a lineup's bottles are its published drinks in the list's order, read by the service alone", async () => {
  const db = await setUp();
  try {
    const list = async (key: string) =>
      (await db.query<{ list: { key: string; drinks: { id: string }[] } }>(
        "select public.soolgyul_get_home_lineup_for($1) as list",
        [key],
      )).rows[0].list;
    const mart = await list("mart_whisky");
    same(
      mart.drinks.map((drink) => drink.id),
      [item(2), item(1), item(3), item(5), item(4)],
      "the bottles",
    );
    same(await list("hidden_whisky"), null, "a lineup not shown");
    same(await list("no_such_list"), null, "a key that is none");

    for (
      const read of [
        "select public.soolgyul_get_home_lineup_for('mart_whisky')",
        "select * from public.home_lineups",
        "select * from public.home_lineup_drinks",
      ]
    ) {
      const refused = await refusal(() =>
        asUser(db, MEMBER, () => db.query(read))
      );
      if (!refused?.includes("permission denied")) {
        throw new Error(`a member read the lists: ${read}: ${refused}`);
      }
    }

    // A bottle taken out of the catalog leaves its lists.
    await db.exec(`delete from public.alcohol_items where id = '${item(2)}'`);
    same(
      (await list("mart_whisky")).drinks.length,
      4,
      "after the bottle is deleted",
    );
  } finally {
    await db.close();
  }
});
