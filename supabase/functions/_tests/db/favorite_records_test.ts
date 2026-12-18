import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { same } from "../helpers/assert.ts";

// 아끼는 술 in the database: only the member's own record goes in, the list is
// newest added first, the choices are stars first (none last) then newest,
// own record line, and the table is service-role only and goes with the member
// and the record.

const A = "a0000000-0000-4000-8000-0000000000a1";
const B = "a0000000-0000-4000-8000-0000000000b2";
const ONE = "b0000000-0000-4000-8000-000000000f01";
const TWO = "b0000000-0000-4000-8000-000000000f02";
const THREE = "b0000000-0000-4000-8000-000000000f03";
const OLD = "d0000000-0000-4000-8000-000000000f01";
const NEW = "d0000000-0000-4000-8000-000000000f02";
const OTHER_ITEM = "d0000000-0000-4000-8000-000000000f03";
const THEIRS = "d0000000-0000-4000-8000-000000000f04";

async function world() {
  const db = await createSupabaseLikeDatabase();
  await db.exec(`
    insert into auth.users (id, email, raw_app_meta_data, last_sign_in_at) values
      ('${A}', 'a@example.test', '{"provider":"kakao"}', now()),
      ('${B}', 'b@example.test', '{"provider":"kakao"}', now());
    insert into public.alcohol_categories (id, category_key, name_ko, sort_order)
      values ('c0000000-0000-4000-8000-000000000f01', 'wine', '와인', 1);
    insert into public.alcohol_items (id, name_ko, alcohol_category_id, publish_status, published_at) values
      ('${ONE}', '하나', 'c0000000-0000-4000-8000-000000000f01', 'published', now()),
      ('${TWO}', '둘', 'c0000000-0000-4000-8000-000000000f01', 'published', now()),
      ('${THREE}', '셋', 'c0000000-0000-4000-8000-000000000f01', 'published', now());
    insert into public.drink_records (id, user_id, alcohol_item_id, questionnaire_version, created_at) values
      ('${OLD}', '${A}', '${ONE}', 'sensory-questionnaire-v2', now() - interval '2 days'),
      ('${NEW}', '${A}', '${ONE}', 'sensory-questionnaire-v2', now() - interval '1 day'),
      ('${OTHER_ITEM}', '${A}', '${TWO}', 'sensory-questionnaire-v2', now()),
      ('${THEIRS}', '${B}', '${THREE}', 'sensory-questionnaire-v2', now());
    insert into public.tasting_notes (drink_record_id, one_line_note, rating) values ('${NEW}', '  꼭 다시  ', 4), ('${OLD}', '옛 메모', 4);
  `);
  return db;
}

Deno.test("favorite records db: the table is service-role only and cascades on member and record", async () => {
  const db = await world();
  const { rows } = await db.query<
    { rls: boolean; anon: boolean; auth: boolean }
  >(
    `select relrowsecurity as rls,
       has_table_privilege('anon', 'public.user_favorite_records', 'select') as anon,
       has_table_privilege('authenticated', 'public.user_favorite_records', 'select') as auth
     from pg_class where oid = 'public.user_favorite_records'::regclass`,
  );
  same(rows[0], { rls: true, anon: false, auth: false });
});

Deno.test("favorite records db: add only an own record, list newest added first, choices ordered, remove", async () => {
  const db = await world();
  const set = async (who: string, record: string, on: boolean) =>
    (await db.query<{ r: boolean | null }>(
      "select public.soolgyul_set_favorite_record($1, $2, $3) as r",
      [who, record, on],
    )).rows[0].r;
  type Row = {
    drink: { id: string };
    record_id: string;
    memo: string | null;
    favorite?: boolean;
  };
  const listed = async (who: string) =>
    (await db.query<{ r: Row[] }>(
      "select public.soolgyul_my_favorite_records($1) as r",
      [who],
    )).rows[0].r;
  const choices = async (who: string) =>
    (await db.query<{ r: Row[] }>(
      "select public.soolgyul_favorite_record_choices($1) as r",
      [who],
    )).rows[0].r;

  // Another member's record, or none, is not added (and not removed).
  same(await set(A, THEIRS, true), null);
  same(await set(A, THEIRS, false), null);
  same(await set(A, "d0000000-0000-4000-8000-000000000fff", true), null);
  same(await listed(A), []);

  same(await set(A, OLD, true), true);
  same(await set(A, OLD, true), true);
  await db.exec(`select pg_sleep(0.01)`);
  same(await set(A, OTHER_ITEM, true), true);
  // Two records of one drink are two rows when both are picked.
  await db.exec(`select pg_sleep(0.01)`);
  same(await set(A, NEW, true), true);
  const list = await listed(A);
  same(list.map((row) => row.record_id), [NEW, OTHER_ITEM, OLD]);
  same(list.map((row) => row.drink.id), [ONE, TWO, ONE]);
  same(list.map((row) => row.memo), ["꼭 다시", null, "옛 메모"]);
  same(
    (await db.query("select 1 from public.user_favorite_records")).rows.length,
    3,
  );
  // Another member's list is theirs alone.
  same(await listed(B), []);

  // Choices: stars first (none last), then the newest; the flag follows the list.
  same(await set(A, OLD, false), false);
  same(await set(A, OLD, false), false);
  const picks = await choices(A);
  same(picks.map((row) => row.record_id), [NEW, OLD, OTHER_ITEM]);
  same(picks.map((row) => row.favorite), [true, false, true]);
  same((await choices(B)).map((row) => row.record_id), [THEIRS]);

  // A drink taken out of the catalog leaves both; deleting a record or the member clears the rest.
  await db.exec(
    `update public.alcohol_items set publish_status = 'withdrawn' where id = '${TWO}'`,
  );
  same((await listed(A)).map((row) => row.record_id), [NEW]);
  same((await choices(A)).map((row) => row.record_id), [NEW, OLD]);
  await db.exec(`delete from public.drink_records where id = '${NEW}'`);
  same(await listed(A), []);
  await set(A, OLD, true);
  await db.exec(`delete from auth.users where id = '${A}'`);
  same(
    (await db.query("select 1 from public.user_favorite_records")).rows.length,
    0,
  );
});

Deno.test("favorite records db: an inactive account cannot add; the own record line is the member's own only", async () => {
  const db = await world();
  const line = async (who: string, record: string) =>
    (await db.query<{ r: { drink_id: string; note: string | null } | null }>(
      "select public.soolgyul_own_record_line($1, $2) as r",
      [who, record],
    )).rows[0].r;
  same(await line(A, NEW), { note: "꼭 다시", drink_id: ONE });
  same(await line(A, OTHER_ITEM), { note: null, drink_id: TWO });
  same(await line(B, NEW), null);
  same(await line(A, THEIRS), null);

  await db.query("select public.soolgyul_request_account_deletion($1)", [A]);
  let refused = false;
  try {
    await db.query("select public.soolgyul_set_favorite_record($1, $2, true)", [
      A,
      OLD,
    ]);
  } catch {
    refused = true;
  }
  same(refused, true);
  same(await line(A, NEW), null);
});
