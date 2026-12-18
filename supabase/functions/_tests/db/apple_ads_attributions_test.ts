import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { asRole, asUser, refusal } from "../helpers/db_session.ts";
import { same } from "../helpers/assert.ts";

// Apple Ads: the apple-ads-attribution function keeps Apple's answer once
// per member with the service role. No client touches the table, a second
// answer for the same member is ignored, and the row leaves with the account.

const OWNER = "a0000000-0000-4000-8000-000000000091";

Deno.test("Apple Ads answers are kept once per member, closed to clients, and leave with the account", async () => {
  const db = await createSupabaseLikeDatabase();
  await db.exec(`
    insert into auth.users (id, email, raw_app_meta_data, last_sign_in_at) values
      ('${OWNER}', 'owner@example.test', '{"provider":"apple"}', now());
    insert into public.apple_ads_attributions
      (user_id, attributed, campaign_id, ad_group_id, keyword_id, ad_id,
       claim_type, conversion_type, country_or_region, supply_placement)
    values
      ('${OWNER}', true, 542370539, 542317095, 87675432, 542317136,
       'Click', 'Download', 'KR', 'APPSTORE_SEARCH_RESULTS');
    insert into public.apple_ads_attributions (user_id, attributed)
    values ('${OWNER}', false)
    on conflict do nothing;
  `);
  const rows = async () =>
    (await db.query<{ attributed: boolean; campaign_id: string }>(
      "select attributed, campaign_id::text from public.apple_ads_attributions",
    )).rows;
  same(await rows(), [{ attributed: true, campaign_id: "542370539" }]);

  for (
    const work of [
      () => db.query("select * from public.apple_ads_attributions"),
      () =>
        db.query(
          "insert into public.apple_ads_attributions (user_id, attributed) values ($1, false)",
          [OWNER],
        ),
      () => db.query("delete from public.apple_ads_attributions"),
    ]
  ) {
    same(
      (await refusal(() => asUser(db, OWNER, work)))?.includes("denied"),
      true,
    );
    same(
      (await refusal(() => asRole(db, "anon", null, work)))?.includes("denied"),
      true,
    );
  }

  await db.query("delete from public.users where id = $1", [OWNER]);
  same(await rows(), []);
});
