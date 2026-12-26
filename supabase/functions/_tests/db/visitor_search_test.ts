import { assertEquals } from "jsr:@std/assert@1";
import { SupabaseVisitorSearchStore } from "../../_shared/taste_fit/visitor_search.ts";
import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";

Deno.test("the visitor fit reads one published bottle through the migrated catalog RPC", async () => {
  const db = await createSupabaseLikeDatabase();
  try {
    const id = "f0000000-0000-4000-8000-000000000001";
    await db.exec(`
      insert into public.alcohol_categories (category_key,name_ko,sort_order) values ('wine','와인',1);
      insert into public.alcohol_items(id,name_ko,alcohol_category_id,publish_status,published_at)
      select '${id}','테스트 와인',id,'published',now() from public.alcohol_categories where category_key='wine';
    `);
    const store = new SupabaseVisitorSearchStore(
      async <T>(path: string, init?: RequestInit) => {
        assertEquals(path, "rpc/soolgyul_drink_view");
        const { p_item_id } = JSON.parse(String(init?.body));
        return (await db.query<{ drink: T }>(
          "select public.soolgyul_drink_view(p_item_id => $1) drink",
          [p_item_id],
        )).rows[0].drink;
      },
    );
    assertEquals((await store.drink(id))?.category_key, "wine");
    assertEquals(
      await store.drink("f0000000-0000-4000-8000-000000000002"),
      undefined,
    );
  } finally {
    await db.close();
  }
});
