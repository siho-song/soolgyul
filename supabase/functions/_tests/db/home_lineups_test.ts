import type { PGlite } from "npm:@electric-sql/pglite@0.3.14";
import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { asRole, asUser, refusal } from "../helpers/db_session.ts";
import { same } from "../helpers/assert.ts";

// The home's 인기 술 are kept on the server: one card a 주종, whose bottles
// are its popular lists by price band. A member is answered the cards, and
// only the taste-fit function reads a list's bottles.

const WHISKY = "c0000000-0000-4000-8000-000000000041";
const SAKE = "c0000000-0000-4000-8000-000000000042";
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
    insert into public.alcohol_categories (id, category_key, name_ko, sort_order) values
      ('${WHISKY}', 'whisky', '위스키', 2),
      ('${SAKE}', 'sake', '사케', 3);
    insert into public.alcohol_items (id, name_ko, alcohol_category_id, publish_status, published_at, suggested_price_won, suggested_price_year) values
      ('${
    item(1)
  }', '글렌피딕 12년', '${WHISKY}', 'published', now(), 80000, 2026),
      ('${
    item(2)
  }', '발베니 12년 더블우드', '${WHISKY}', 'published', now(), 100000, 2026),
      ('${
    item(3)
  }', '메이커스 마크', '${WHISKY}', 'published', now(), 60000, 2026),
      ('${
    item(4)
  }', '탈리스커 10년', '${WHISKY}', 'published', now(), 70000, 2026),
      ('${item(5)}', '몽키 숄더', '${WHISKY}', 'published', now(), 65000, 2026),
      ('${item(6)}', '아란 10년', '${WHISKY}', 'staging', null, 60000, 2026);
    insert into public.catalog_media_assets (alcohol_item_id, media_path, publish_status, published_at) values
      ('${item(1)}', 'whisky/${item(1)}.webp', 'published', now()),
      ('${item(3)}', 'whisky/${item(3)}.webp', 'published', now()),
      ('${item(4)}', 'whisky/${item(4)}.webp', 'published', now()),
      ('${item(5)}', 'whisky/${item(5)}.webp', 'published', now());
    insert into public.price_band_drinks (alcohol_item_id, band_key, sort_order) values
      ('${item(1)}', '10to30', 1),
      ('${item(2)}', '10to30', 2),
      ('${item(3)}', '5to10', 1),
      ('${item(4)}', '5to10', 2),
      ('${item(5)}', '5to10', 3),
      ('${item(6)}', '5to10', 4);
    insert into public.home_lineups (lineup_key, alcohol_category_id, note, sort_order, is_shown) values
      ('sake', '${SAKE}', '가격대별 인기 술', 2, true),
      ('whisky', '${WHISKY}', '가격대별 인기 술', 1, true),
      ('whisky_hidden', '${WHISKY}', '숨긴 목록', 3, false);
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
    // The sake lineup has no bottle and is not a card.
    same(rows[0].cards, [
      {
        key: "whisky",
        kind: "whisky",
        note: "가격대별 인기 술",
        // The bottle not published is not counted.
        count: 5,
        // Each band's first (the cheaper band first), then the seconds; the
        // 발베니 has no photo.
        photos: [photo(3), photo(1), photo(4)],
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

Deno.test("a lineup's bottles are its 주종's published popular bottles, each band's first before its second, with their bands, read by the service alone", async () => {
  const db = await setUp();
  try {
    const list = async (key: string) =>
      (await db.query<{
        list: { key: string; drinks: { id: string }[]; bands: string[] };
      }>(
        "select public.soolgyul_get_home_lineup_for($1) as list",
        [key],
      )).rows[0].list;
    const whisky = await list("whisky");
    same(
      whisky.drinks.map((drink) => drink.id),
      [item(3), item(1), item(4), item(2), item(5)],
      "the bottles",
    );
    same(
      whisky.bands,
      ["5to10", "10to30", "5to10", "10to30", "5to10"],
      "the band of each",
    );
    same(await list("whisky_hidden"), null, "a lineup not shown");
    same(await list("no_such_list"), null, "a key that is none");

    for (
      const read of [
        "select public.soolgyul_get_home_lineup_for('whisky')",
        "select * from public.home_lineups",
        `select * from public.soolgyul_home_lineup_bottles('${WHISKY}')`,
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
      (await list("whisky")).drinks.length,
      4,
      "after the bottle is deleted",
    );
  } finally {
    await db.close();
  }
});
