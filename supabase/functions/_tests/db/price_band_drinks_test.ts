import type { PGlite } from "npm:@electric-sql/pglite@0.3.14";
import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { asRole, asUser, refusal } from "../helpers/db_session.ts";
import { same } from "../helpers/assert.ts";

// The web visitor's price band lists are kept on the server, and only the
// taste-fit function reads them.

const WHISKY = "c0000000-0000-4000-8000-000000000051";
const WINE = "c0000000-0000-4000-8000-000000000052";
const MEMBER = "a0000000-0000-4000-8000-000000000051";
const item = (n: number) => `e0000000-0000-4000-8000-0000000000${50 + n}`;

async function setUp(): Promise<PGlite> {
  const db = await createSupabaseLikeDatabase();
  await db.exec(`
    insert into public.alcohol_categories (id, category_key, name_ko, sort_order) values
      ('${WHISKY}', 'whisky', '위스키', 2),
      ('${WINE}', 'wine', '와인', 1);
    insert into public.alcohol_items (id, name_ko, alcohol_category_id, publish_status, published_at) values
      ('${item(1)}', '글렌피딕 12년', '${WHISKY}', 'published', now()),
      ('${item(2)}', '발베니 12년 더블우드', '${WHISKY}', 'published', now()),
      ('${item(3)}', '짐 빔', '${WHISKY}', 'published', now()),
      ('${item(4)}', '아란 10년', '${WHISKY}', 'staging', null),
      ('${item(5)}', '몬테스 알파', '${WINE}', 'published', now());
    insert into public.price_band_drinks (alcohol_item_id, band_key, sort_order) values
      ('${item(2)}', '10to30', 2),
      ('${item(1)}', '10to30', 1),
      ('${item(3)}', 'lt5', 1),
      ('${item(4)}', 'lt5', 2),
      ('${item(5)}', '3to5', 1);
    insert into auth.users (id, email, raw_app_meta_data, last_sign_in_at)
      values ('${MEMBER}', 'member@example.test', '{"provider":"kakao"}', now());
  `);
  return db;
}

Deno.test("a 주종's band lists are its published bottles with their band, in each list's order, read by the service alone", async () => {
  const db = await setUp();
  try {
    const listed = async (kind: string) =>
      (await db.query<{ list: { band: string; drink: { id: string } }[] }>(
        "select public.soolgyul_get_price_band_drinks($1) as list",
        [kind],
      )).rows[0].list.map((row) => [row.band, row.drink.id]);
    // The bottle not published is left out; the wine is another 주종's.
    same(await listed("whisky"), [
      ["10to30", item(1)],
      ["10to30", item(2)],
      ["lt5", item(3)],
    ], "the whisky lists");
    same(await listed("sake"), [], "a 주종 without lists");

    for (
      const read of [
        "select public.soolgyul_get_price_band_drinks('whisky')",
        "select * from public.price_band_drinks",
      ]
    ) {
      for (
        const caller of [
          () => asUser(db, MEMBER, () => db.query(read)),
          () => asRole(db, "anon", null, () => db.query(read)),
        ]
      ) {
        const refused = await refusal(caller);
        if (!refused?.includes("permission denied")) {
          throw new Error(`the lists were read: ${read}: ${refused}`);
        }
      }
    }

    // A bottle taken out of the catalog leaves its list.
    await db.exec(`delete from public.alcohol_items where id = '${item(1)}'`);
    same(await listed("whisky"), [
      ["10to30", item(2)],
      ["lt5", item(3)],
    ], "after a bottle is deleted");
  } finally {
    await db.close();
  }
});
