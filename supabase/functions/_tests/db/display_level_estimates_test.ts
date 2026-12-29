import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { failsWith } from "../helpers/db_session.ts";
import { assert, same } from "../helpers/assert.ts";
import { productRow } from "../../_shared/taste_fit/repository.ts";
import { shownGauges, shownLevels } from "../../_shared/taste_fit/service.ts";
import {
  type CountedBottle,
  spreadBottle,
} from "../../_shared/record_reading/facts/kind_spreads_build.ts";
import { TASTING_LEVEL_COLUMNS } from "../../_shared/record_reading/facts/level_sources.ts";

const migration = "20270308200000_display_level_estimates.sql";
const wine = {
  id: "b0000000-0000-4000-8000-000000000001",
  name_ko: "레드",
  style_key: "red_wine",
  category: { category_key: "wine" },
};

Deno.test("a migrated estimate survives on the detail screen only, then yields to its own bottle", async () => {
  const db = await createSupabaseLikeDatabase(migration);
  try {
    await db.exec(`
    insert into public.alcohol_categories(id,category_key,name_ko,sort_order)
      values ('c0000000-0000-4000-8000-000000000001','wine','와인',1);
    insert into public.alcohol_items(id,name_ko,alcohol_category_id,publish_status,published_at,style_key)
    select x.id::uuid,x.label,c.id,'published',now(),'red_wine'
    from public.alcohol_categories c cross join (values
    ('b0000000-0000-4000-8000-000000000001','레드'),
    ('b0000000-0000-4000-8000-000000000002','추정 전용'),
    ('b0000000-0000-4000-8000-000000000003','빈 상품')) as x(id,label)
    where c.category_key='wine';
    insert into public.alcohol_tasting_profiles(alcohol_item_id,body,sweetness,acidity,aroma_tags,level_sources)
    values ('b0000000-0000-4000-8000-000000000001',5,1,3,'{cherry}','{"body":4,"sweetness":4,"acidity":1}');
  `);
    const all = Object.fromEntries(
      TASTING_LEVEL_COLUMNS.map((k, i) => [k, 1 + i % 5]),
    );
    await db.query(
      `insert into public.alcohol_tasting_profiles(alcohol_item_id, level_sources, ${
        TASTING_LEVEL_COLUMNS.join(",")
      })
    values ('b0000000-0000-4000-8000-000000000002',$1,${
        Object.values(all).join(",")
      })`,
      [
        JSON.stringify(
          Object.fromEntries(TASTING_LEVEL_COLUMNS.map((k) => [k, 4])),
        ),
      ],
    );
    const rows = async () =>
      (await db.query<{ profile: Record<string, unknown> }>(
        "select to_jsonb(p) as profile from public.alcohol_tasting_profiles p order by alcohol_item_id",
      )).rows.map((r) => r.profile);
    const [before, beforeOnly] = await rows();
    const legacy = productRow(wine, before);
    const empty = productRow(wine, {
      acidity: 3,
      aroma_tags: ["cherry"],
      level_sources: { acidity: 1 },
    });
    same(legacy.product, empty.product);
    same(legacy.bottle, empty.bottle);
    same(legacy.levels, { acidity: 3 });
    same(shownLevels(legacy).body, 5);
    await db.exec(await Deno.readTextFile("supabase/migrations/" + migration));
    const [mixed, only] = await rows();
    same(mixed.id, before.id);
    same(mixed.level_sources, { acidity: 1 });
    same(mixed.aroma_tags, ["cherry"]);
    same([mixed.body, mixed.sweetness, mixed.acidity], [null, null, 3]);
    same(only.id, beforeOnly.id);
    same(only.level_sources, {});
    for (const axis of TASTING_LEVEL_COLUMNS) {
      same(only[axis], null);
      same(
        (only.display_level_estimates as Record<string, number>)[axis],
        all[axis],
      );
    }
    const candidate = productRow(wine, mixed);
    same(shownGauges(candidate), shownGauges(legacy));
    assert(shownGauges(candidate).some((g) => g.level === 5));
    same(candidate.product, empty.product);
    same(candidate.bottle, empty.bottle);
    same(productRow(wine, only).product.levels, {});
    const held = productRow({ ...wine, fit_review_fields: ["body"] }, mixed);
    same(shownLevels(held).body, undefined);
    const counts = spreadBottle(
      {
        ...mixed,
        category_key: "wine",
        style_key: "red_wine",
        region_key: null,
      } as CountedBottle,
    );
    same([counts.body, counts.acidity], [null, 3]);
    const change = (set: string) =>
      db.query(
        "update public.alcohol_tasting_profiles set " + set +
          " where alcohol_item_id=$1",
        [wine.id],
      );
    await failsWith(
      () => change(`display_level_estimates='{}'`),
      "display_estimates_read_only",
    );
    await failsWith(
      () => change(`body=5, level_sources='{"body":4,"acidity":1}'`),
      "kind_estimate_not_collectible",
    );
    await failsWith(
      () =>
        db.query(
          `insert into public.alcohol_tasting_profiles(alcohol_item_id,body,level_sources)
    values('b0000000-0000-4000-8000-000000000003',3,'{"body":4}')`,
        ),
      "kind_estimate_not_collectible",
    );
    await failsWith(
      () =>
        db.query(
          `insert into public.alcohol_tasting_profiles(alcohol_item_id,display_level_estimates)
    values('b0000000-0000-4000-8000-000000000003','{"body":3}')`,
        ),
      "display_estimates_read_only",
    );
    await change(`body=2, level_sources='{"body":1,"acidity":1}'`);
    const [filled] = await rows();
    same(filled.display_level_estimates, { sweetness: 1 });
    same(shownLevels(productRow(wine, filled)).body, 2);
    same(productRow(wine, filled).product.levels.body, 2);
    await change(`body=null,level_sources='{"acidity":1}'`);
    same(shownLevels(productRow(wine, (await rows())[0])).body, undefined);
  } finally {
    await db.close();
  }
});
