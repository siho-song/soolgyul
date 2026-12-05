import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { failsWith } from "../helpers/db_session.ts";

// A vintage row hangs under its wine row with a status of its own, so reads
// of published rows pass over it; one row a year under a wine.

const CATEGORY = "c0000000-0000-4000-8000-000000000001";
const WINE = "b0000000-0000-4000-8000-000000000001";

Deno.test("vintage rows: under a wine row, with a year, one a year, never published", async () => {
  const db = await createSupabaseLikeDatabase();
  await db.exec(`
    insert into public.alcohol_categories (id, category_key, name_ko, sort_order)
      values ('${CATEGORY}', 'wine', '와인', 1);
    insert into public.alcohol_items (id, name_ko, alcohol_category_id, publish_status, published_at)
      values ('${WINE}', '런릭', '${CATEGORY}', 'published', now());
    insert into public.alcohol_items (name_ko, alcohol_category_id, publish_status, wine_item_id, vintage_year, abv_percent)
      values ('런릭 2018', '${CATEGORY}', 'vintage', '${WINE}', 2018, 15);
  `);
  const add = (status: string, wine: string | null, year: number | null) =>
    db.query(
      `insert into public.alcohol_items (name_ko, alcohol_category_id, publish_status,
         published_at, wine_item_id, vintage_year)
       values ('런릭 연도', $1, $2, now(), $3, $4)`,
      [CATEGORY, status, wine, year],
    );
  await failsWith(
    () => add("published", WINE, 2019),
    "alcohol_items_vintage_row_check",
  );
  await failsWith(
    () => add("vintage", null, 2019),
    "alcohol_items_vintage_row_check",
  );
  await failsWith(
    () => add("vintage", WINE, null),
    "alcohol_items_vintage_row_check",
  );
  await failsWith(
    () => add("vintage", WINE, 2018),
    "alcohol_items_wine_vintage_key",
  );
  await add("vintage", WINE, 2019);
  const { rows } = await db.query<{ n: number }>(
    "select count(*)::int as n from public.alcohol_items where publish_status = 'published'",
  );
  if (rows[0].n !== 1) throw new Error(`published rows: ${rows[0].n}`);
  await db.close();
});
