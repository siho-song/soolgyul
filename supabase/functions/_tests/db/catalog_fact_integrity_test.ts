import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { failsWith } from "../helpers/db_session.ts";
import { same } from "../helpers/assert.ts";
import cases from "../../../../tests/fixtures/catalog_product_cases.json" with {
  type: "json",
};

Deno.test("catalog imports validate changed facts and recheck staging at publication", async () => {
  const db = await createSupabaseLikeDatabase();
  try {
    for (const [keys, shares, conflict] of cases.blends) {
      const result = await db.query(
        "select public.soolgyul_blend_issue($1,$2) is not null as conflict",
        [keys, JSON.stringify(shares)],
      );
      same(result.rows, [{ conflict }]);
    }
    await db.exec(`
     insert into public.alcohol_categories (id,category_key,name_ko,sort_order)
       values ('c0000000-0000-4000-8000-000000000001','wine','와인',1);
     insert into public.alcohol_items(name_ko,alcohol_category_id,publish_status,published_at,style_key)
       select 'sample',id,'published',now(),'red_wine' from public.alcohol_categories where category_key='wine';
     insert into public.alcohol_items(name_ko,alcohol_category_id,grape_variety_keys,grape_shares)
       select 'raw',id,'{merlot,syrah}','{"merlot":70,"syrah":50}' from public.alcohol_categories where category_key='wine';
   `);
    const edit = (set: string) =>
      db.query(
        "update public.alcohol_items set " + set + " where name_ko='sample'",
      );
    await failsWith(
      () =>
        db.query(
          "update public.alcohol_items set publish_status='published',published_at=now() where name_ko='raw'",
        ),
      "over_total",
    );
    await failsWith(
      () => edit("grape_variety_keys='{syrah,shiraz}'"),
      "duplicate_grape",
    );
    await failsWith(
      () => edit("grape_variety_keys='{unknown_grape}'"),
      "unknown_grape",
    );
    await failsWith(
      () => edit("grape_variety_keys='{touriga}'"),
      "unknown_grape",
    );
    await edit(
      `grape_variety_keys='{lambrusco_salamino,lambrusco_di_sorbara}',grape_shares='{"lambrusco_salamino":65,"lambrusco_di_sorbara":35}'`,
    );
    same(
      (await db.query(
        "select grape_variety_keys,grape_shares from public.alcohol_items where name_ko='sample'",
      )).rows,
      [{
        grape_variety_keys: ["lambrusco_salamino", "lambrusco_di_sorbara"],
        grape_shares: { lambrusco_salamino: 65, lambrusco_di_sorbara: 35 },
      }],
    );
    await edit(`grape_variety_keys='{shiraz}',grape_shares='{"shiraz":100}'`);
    same(
      (await db.query(
        "select grape_variety_keys, grape_shares from public.alcohol_items where name_ko='sample'",
      )).rows,
      [{
        grape_variety_keys: ["syrah"],
        grape_shares: { syrah: 100 },
      }],
    );
    await failsWith(
      () => edit(`grape_shares='{"shiraz":60}'`),
      "incomplete_total",
    );
    await edit(
      `grape_shares='{"shiraz":60}',fit_review_fields='{grape_shares}'`,
    );
    await failsWith(() => edit("fit_review_fields='{}'"), "incomplete_total");
    await failsWith(
      () => edit("region_key='gb_islay',country_code=null"),
      "region_category_conflict",
    );
    await failsWith(
      () =>
        edit(
          "suggested_price_won=30000,suggested_price_year=2026,suggested_price_estimated=true",
        ),
      "estimated_price_not_collectible",
    );
    await edit("suggested_price_won=30000,suggested_price_year=2026");
    await failsWith(
      () =>
        edit(
          "production_process_keys='{wooden_cask}',making_amounts='{\"wooden_cask\":{}}'",
        ),
      "invalid_making_amount",
    );
    await edit("country_code='FR',region_key='fr_bourgogne'");
    await failsWith(() => edit("country_code='JP'"), "region_country_conflict");
    await failsWith(() => edit("name_ko='    '"), "empty_catalog_name");
    await failsWith(() => edit("abv_percent=81"), "strength_needs_review");
    await edit("abv_percent=81,abv_needs_review=true");
    await failsWith(
      () => edit("abv_needs_review=false"),
      "strength_needs_review",
    );
    await failsWith(
      () => edit("rice_polishing_percent=40"),
      "polishing_requires_sake",
    );
    await failsWith(
      () => edit("age_statement_years=2.5"),
      "invalid_age_statement",
    );
    await failsWith(
      () => edit(`making_amounts='{"oak":{"months":[3,6]}}'`),
      "invalid_making_amount",
    );
    await db.exec(
      `insert into public.alcohol_items(name_ko,alcohol_category_id,publish_status,wine_item_id,vintage_year, style_key)
       select 'sample 2019',alcohol_category_id,'vintage',id,2019,'red_wine' from public.alcohol_items where name_ko='sample'`,
    );
    same(
      (await db.query(`
        select (select count(*)::int from catalog_data.products) as products,
          (select count(*)::int from catalog_data.releases) as releases,
          (select count(*)::int from catalog_data.releases where comparable) as verified,
          (select bool_and(hold = 'staging') from catalog_data.components c
            join public.alcohol_items i on i.id=c.item_id where i.name_ko='raw') as isolated,
          has_schema_privilege('authenticated','catalog_data','usage') as exposed,
          has_table_privilege('anon','catalog_data.receipts','select') as public_receipts
      `)).rows,
      [{
        products: 2,
        releases: 1,
        verified: 0,
        isolated: true,
        exposed: false,
        public_receipts: false,
      }],
    );
    await failsWith(
      () => edit("style_key='white_wine'"),
      "wine_family_conflict",
    );
    await failsWith(() => edit("vintage_year=2020"), "wine_family_conflict");
    // A legacy mismatch must not acquire a new blend via direct SQL.
    await db.exec(`
      alter table public.alcohol_items disable trigger alcohol_items_wine_family;
      update public.alcohol_items set style_key='white_wine' where name_ko='sample 2019';
    `);
    await db.exec(
      "alter table public.alcohol_items enable trigger alcohol_items_wine_family",
    );
    const vintageBlend =
      "update public.alcohol_items set grape_variety_keys='{syrah}'," +
      "grape_shares='{\"syrah\":100}' where name_ko='sample 2019'";
    await failsWith(() => db.exec(vintageBlend), "wine_family_conflict");
    // A joint correction can change the child's list independently of its parent.
    await db.exec(
      "begin; " + vintageBlend +
        "; update public.alcohol_items set style_key='red_wine' where name_ko='sample 2019'; commit;",
    );
    await db.exec(
      `insert into public.alcohol_tasting_profiles(alcohol_item_id,body,level_sources)
      select id,3,'{"body":1}' from public.alcohol_items where name_ko='sample'`,
    );
    // A direct update without a timestamp, or with a stale timestamp,
    // must invalidate prepared changes for that table.
    await db.exec(`
      do $$
      declare item_before timestamptz; profile_before timestamptz;
      begin
        select updated_at into strict item_before from public.alcohol_items where name_ko='sample';
        select updated_at into strict profile_before from public.alcohol_tasting_profiles;
        update public.alcohol_items set korea_sale_seen=true where name_ko='sample';
        update public.alcohol_tasting_profiles set body=4, updated_at='2000-01-01';
        if not (select updated_at > item_before from public.alcohol_items where name_ko='sample')
          or not (select updated_at > profile_before from public.alcohol_tasting_profiles) then
          raise exception 'catalog revision did not advance';
        end if;
      end $$;
    `);
    // Simulate an unrelated edit to a legacy row without a grade. Publication
    // of new data still requires an explicit source for every changed gauge.
    await db.exec(
      `alter table public.alcohol_tasting_profiles disable trigger alcohol_tasting_profiles_fact_guard;
       update public.alcohol_tasting_profiles set acidity=4;
       alter table public.alcohol_tasting_profiles enable trigger alcohol_tasting_profiles_fact_guard;`,
    );
    const profile = (set: string) =>
      db.query("update public.alcohol_tasting_profiles set " + set);
    await failsWith(
      () => profile("aroma_tags='{clean_finish}'"),
      "aroma_tags require active",
    );
    await profile("aroma_tags='{cherry}'");
    await failsWith(() => profile("acidity=3"), "level_source_mismatch");
    await failsWith(() => profile("sweetness=3"), "level_source_mismatch");
    await failsWith(() => profile("body=null"), "level_source_mismatch");
    await failsWith(
      () => profile(`body=4,level_sources='{"body":4}'`),
      "kind_estimate_not_collectible",
    );
    await profile(`sweetness=3,level_sources='{"body":1,"sweetness":1}'`);
  } finally {
    await db.close();
  }
});

Deno.test("legacy prices are quarantined and wine identity exceptions cannot spread", async () => {
  const file = "20270308190000_catalog_fact_integrity.sql";
  const db = await createSupabaseLikeDatabase(file);
  try {
    await db.exec(`
 insert into public.alcohol_categories(id,category_key,name_ko,sort_order) values
 ('c0000000-0000-4000-8000-000000000001','wine','와인',1);
 insert into public.producers(id,producer_key,name_en,name_ko) values
 ('a0000000-0000-4000-8000-000000000001','estate','Estate','농장'),
 ('a0000000-0000-4000-8000-000000000002','brand','Brand','상표');
 insert into public.alcohol_items(name_ko,alcohol_category_id,publish_status,published_at,producer_id,style_key,suggested_price_won,suggested_price_year,suggested_price_estimated)
 select 'brand',id,'published',now(),'a0000000-0000-4000-8000-000000000002','red_wine',40000,2026,true
 from public.alcohol_categories where category_key='wine';
 insert into public.alcohol_items(name_ko,alcohol_category_id,publish_status,wine_item_id,vintage_year,producer_id,style_key)
 select 'estate',alcohol_category_id,'vintage',id,2018,'a0000000-0000-4000-8000-000000000001','red_wine'
 from public.alcohol_items where name_ko='brand';
 `);
    await db.exec(await Deno.readTextFile("supabase/migrations/" + file));
    same(
      (await db.query(
        "select suggested_price_won,suggested_price_year,suggested_price_estimated,legacy_price_estimate,public.soolgyul_drink_price(id) as price from public.alcohol_items where name_ko='brand'",
      )).rows,
      [{
        suggested_price_won: null,
        suggested_price_year: null,
        suggested_price_estimated: false,
        legacy_price_estimate: { won: 40000, year: 2026 },
        price: null,
      }],
    );
    await failsWith(
      () =>
        db.exec("update public.alcohol_items set legacy_price_estimate='{}'"),
      "legacy_price_read_only",
    );
    const edit =
      "update public.alcohol_items set grape_variety_keys='{merlot}' where name_ko='estate'";
    await failsWith(() => db.exec(edit), "wine_family_conflict");
    await db.exec(
      "insert into public.wine_vintage_links select v.id,public.soolgyul_wine_identity(v,p) from public.alcohol_items v join public.alcohol_items p on v.wine_item_id=p.id",
    );
    await db.exec(edit);
    for (
      const set of [
        "vintage_year=2017",
        "name_en='different'",
        "style_key='white_wine'",
      ]
    ) {
      await failsWith(
        () =>
          db.exec(
            "update public.alcohol_items set " + set +
              " where name_ko='estate'",
          ),
        "wine_family_conflict",
      );
    }
    await failsWith(
      () =>
        db.exec(
          "update public.alcohol_items set name_ko='different' where name_ko='brand'",
        ),
      "wine_family_conflict",
    );
    same(
      (await db.query(
        "select has_table_privilege('authenticated','public.wine_vintage_links','select') as exposed, has_table_privilege('service_role','public.wine_vintage_links','insert') as writable",
      )).rows,
      [{ exposed: false, writable: false }],
    );
  } finally {
    await db.close();
  }
});
