import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { asRole, failsWith } from "../helpers/db_session.ts";
import { same } from "../helpers/assert.ts";

Deno.test("grape lookup, detail and search agree on confirmed bottle identities only", async () => {
  const db = await createSupabaseLikeDatabase();
  const maker = "d0000000-0000-4000-8000-000000000001";
  const id = (i: number) =>
    "e0000000-0000-4000-8000-" + String(i).padStart(12, "0");
  const names = [
    {
      key: "sample_vine",
      label: "Sámple Vine",
      spellings: ["sample", "local_vine"],
    },
    { key: "lonely", label: "Lonely", spellings: ["lonely"] },
  ];
  const uses = Array.from({ length: 21 }, (_, idx) => ({
    item_id: id(idx + 1),
    key: "sample_vine",
    raw_key: "sample",
    identity: [
      maker,
      "red_wine",
      "시험 " + (idx + 1),
      idx === 0 ? "Sample Vine" : null,
      ["sample", "lonely"],
    ],
  }));
  const load = (snapshot: unknown) =>
    db.query(
      "select catalog_data.replace_grape_names($1::jsonb) as loaded",
      [JSON.stringify(snapshot)],
    );
  const search = async (
    word: string,
    offset = 0,
    kind: string | null = null,
  ) => {
    const result = await asRole(
      db,
      "anon",
      null,
      () =>
        db.query<{ answer: { drinks: { id: string }[]; has_more: boolean } }>(
          "select public.soolgyul_search_catalog($1,$2,$3) as answer",
          [word, offset, kind],
        ),
    );
    return result.rows[0].answer;
  };
  const labels = async (i: number) =>
    (await db.query(
      "select public.soolgyul_grape_labels(i) as labels from public.alcohol_items i where i.id=$1",
      [id(i)],
    )).rows;
  try {
    // The old catalog predates validation of unknown grape keys.
    await db.exec(`
      insert into public.alcohol_categories (category_key,name_ko,sort_order) values ('wine','와인',1);
      insert into public.producers(id,producer_key,name_en,name_ko) values ('${maker}','example','Example','예시');
      alter table public.alcohol_items disable trigger alcohol_items_fact_guard;
      insert into public.alcohol_items (id,alcohol_category_id,producer_id,style_key,name_ko,name_en,
        publish_status,published_at,grape_variety_keys)
        select ('e0000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid,c.id,'${maker}','red_wine',
          '시험 '||i,case when i=1 then 'Sample Vine' end,'published',now(),'{sample,lonely}'
        from public.alcohol_categories c,generate_series(1,22) i where c.category_key='wine';
    `);
    await db.exec(
      "alter table public.alcohol_items enable trigger alcohol_items_fact_guard",
    );
    await load({ names, uses });
    await load({ names, uses });
    same(await labels(1), [{ labels: { sample: "Sámple Vine" } }]);
    same(await labels(22), [{ labels: null }]);
    await db.exec("set role service_role");
    same(
      (await db.query("select * from public.soolgyul_grape_name('lonely')"))
        .rows,
      [{ key: "lonely", label: "Lonely" }],
    );
    await db.exec("reset role");
    await failsWith(
      () =>
        asRole(
          db,
          "anon",
          null,
          () => db.query("select * from public.soolgyul_grape_name('lonely')"),
        ),
      "permission denied",
    );
    const first = await search("Sample Vine");
    same(first.drinks.length, 20);
    same(first.has_more, true);
    const page = await search("Sample Vine", 20, "wine");
    same(page.has_more, false);
    same(
      [...first.drinks, ...page.drinks].map((d) => d.id),
      uses.map((u) => u.item_id),
    );
    same((await search("Local Vine")).drinks.length, 20);
    same((await search("Local Vine", 0, "whisky")).drinks, []);
    same((await search("Lonely")).drinks, []);
    await failsWith(
      () =>
        load({
          names: [...names, {
            key: "another",
            label: "Sample Vine",
            spellings: ["another"],
          }],
          uses: [],
        }),
      "ambiguous grape name",
    );
    await failsWith(
      () => load({ names, uses: [{ ...uses[0], raw_key: "local_vine" }] }),
      "identity or scope changed",
    );
    same(await labels(1), [{ labels: { sample: "Sámple Vine" } }]);
    await db.query(
      "update public.alcohol_items set name_ko='다른 상품' where id=$1",
      [id(1)],
    );
    same(await labels(1), [{ labels: null }]);
    await db.query(
      "update public.alcohol_items set fit_review_fields='{grape_variety_keys}' where id=$1",
      [id(2)],
    );
    same(await labels(2), [{ labels: null }]);
    await failsWith(() => load({ names, uses }), "identity or scope changed");
    same((await search("Local Vine")).drinks.length, 19);
    await load({ names, uses: [] });
    same(await labels(3), [{ labels: null }]);
    same((await search("Local Vine")).drinks, []);
  } finally {
    await db.close();
  }
});
