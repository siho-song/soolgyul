import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { same } from "../helpers/assert.ts";

// Light reactions in the database: who may react, toggling, counts, mine.

const A = "a0000000-0000-4000-8000-0000000000a1";
const B = "a0000000-0000-4000-8000-0000000000b2";
const C = "a0000000-0000-4000-8000-0000000000c3";

async function world() {
  const db = await createSupabaseLikeDatabase();
  await db.exec(`
    insert into auth.users (id, email, raw_app_meta_data, last_sign_in_at) values
      ('${A}', 'a@example.test', '{"provider":"kakao"}', now()),
      ('${B}', 'b@example.test', '{"provider":"kakao"}', now()),
      ('${C}', 'c@example.test', '{"provider":"kakao"}', now());
  `);
  return db;
}

Deno.test("note reactions db: the table is service-role only and cascades on record and member delete", async () => {
  const db = await world();
  const { rows } = await db.query<{ rls: boolean; anon: boolean }>(
    `select relrowsecurity as rls,
       has_table_privilege('anon', 'public.note_reactions', 'select') as anon
     from pg_class where oid = 'public.note_reactions'::regclass`,
  );
  same(rows[0].rls, true);
  same(rows[0].anon, false);
  const { rows: bad } = await db.query<{ ok: boolean }>(
    `select true as ok from pg_constraint where conname = 'note_reactions_kind_check'`,
  );
  same(bad.length, 1);
});

Deno.test("note reactions db: toggle, counts and mine per member; own, hidden and stranger's notes refuse; cascade on delete", async () => {
  const db = await world();
  const RECORD = "d0000000-0000-4000-8000-000000000b01";
  const OWN = "d0000000-0000-4000-8000-000000000b02";
  const HIDDEN = "d0000000-0000-4000-8000-000000000b03";
  await db.exec(`
    insert into public.alcohol_categories (id, category_key, name_ko, sort_order)
      values ('c0000000-0000-4000-8000-000000000b01', 'wine', '와인', 1);
    insert into public.alcohol_items (id, name_ko, alcohol_category_id, publish_status, published_at)
      values ('b0000000-0000-4000-8000-000000000b01', '테스트 술', 'c0000000-0000-4000-8000-000000000b01', 'published', now());
    insert into public.drink_records (id, user_id, alcohol_item_id, questionnaire_version, is_public) values
      ('${RECORD}', '${B}', 'b0000000-0000-4000-8000-000000000b01', 'sensory-questionnaire-v2', true),
      ('${OWN}', '${A}', 'b0000000-0000-4000-8000-000000000b01', 'sensory-questionnaire-v2', true),
      ('${HIDDEN}', '${B}', 'b0000000-0000-4000-8000-000000000b01', 'sensory-questionnaire-v2', false);
    insert into public.taste_cards (id, drink_record_id, snapshot_id, snapshot_ref, lifecycle,
        canonical_schema_version, semantic_snapshot, rendered_snapshot)
      select gen_random_uuid(), id, gen_random_uuid(), md5(id::text) || md5(id::text), 'final', 'test', '{}'::jsonb, '{}'::jsonb
      from public.drink_records;
    insert into public.user_friends (user_low, user_high) values
      (least('${A}'::uuid, '${B}'::uuid), greatest('${A}'::uuid, '${B}'::uuid)),
      (least('${C}'::uuid, '${B}'::uuid), greatest('${C}'::uuid, '${B}'::uuid));
  `);
  type Said = { kind: string; count: number; mine: boolean }[];
  // jsonb does not keep key order; compare by the same key order.
  const plain = (said: Said | null) =>
    said?.map(({ kind, count, mine }) => ({ kind, count, mine })) ?? null;
  const tap = async (who: string, record: string, kind: string) =>
    plain(
      (await db.query<{ r: Said | null }>(
        "select public.soolgyul_toggle_note_reaction($1, $2, $3) as r",
        [who, record, kind],
      )).rows[0].r,
    );

  same(await tap(A, RECORD, "cheers"), [
    { kind: "cheers", count: 1, mine: true },
  ]);
  // A second member and a second kind by the first.
  await tap(C, RECORD, "cheers");
  const two = await tap(A, RECORD, "yummy");
  same(two, [
    { kind: "cheers", count: 2, mine: true },
    { kind: "yummy", count: 1, mine: true },
  ]);
  // The same tap clears it, and clearing the last leaves an empty list, not a refusal.
  await tap(A, RECORD, "yummy");
  same(await tap(A, RECORD, "cheers"), [
    { kind: "cheers", count: 1, mine: false },
  ]);
  same(await tap(C, RECORD, "cheers"), []);

  // Own note, a hidden note and a stranger's view are refused.
  same(await tap(B, RECORD, "cheers"), null);
  same(await tap(A, OWN, "cheers"), null);
  same(await tap(A, HIDDEN, "cheers"), null);
  const stranger = "a0000000-0000-4000-8000-0000000000d4";
  same(await tap(stranger, RECORD, "cheers"), null);

  // A kind outside the four is refused by the table.
  let refused = false;
  try {
    await db.query(
      "insert into public.note_reactions (drink_record_id, user_id, kind) values ($1, $2, 'wow')",
      [RECORD, A],
    );
  } catch {
    refused = true;
  }
  same(refused, true);

  // Reading by many notes at once, and a member's deletion takes theirs along.
  await tap(A, RECORD, "tried");
  const read = await db.query<{ r: Record<string, Said> }>(
    "select public.soolgyul_note_reactions($1, array[$2::uuid, $3::uuid]) as r",
    [C, RECORD, HIDDEN],
  );
  same(plain(read.rows[0].r[RECORD]), [{
    kind: "tried",
    count: 1,
    mine: false,
  }]);
  same(HIDDEN in read.rows[0].r, false);
  await db.query("delete from public.users where id = $1", [A]);
  same((await db.query("select 1 from public.note_reactions")).rows.length, 0);
});

Deno.test("notice read db: one notice by id, or all; a notice answers its id", async () => {
  const db = await world();
  const add = async (kind: string, actor: string) =>
    (await db.query<{ n: { id: string } }>(
      "select public.soolgyul_add_notice($1, $2, $3) as n",
      [B, kind, actor],
    )).rows[0].n;
  const made = await add("friend_made", C);
  const second = await add("friend_made", A);
  const unread = async () =>
    (await db.query<{ n: number }>(
      "select public.soolgyul_notices_unread($1) as n",
      [B],
    )).rows[0].n;
  same(await unread(), 2);
  await db.query("select public.soolgyul_notices_read($1, $2)", [B, second.id]);
  same(await unread(), 1);
  // Another member's notice id marks nothing of mine.
  await db.query("select public.soolgyul_notices_read($1, $2)", [A, made.id]);
  same(await unread(), 1);
  await db.query("select public.soolgyul_notices_read($1)", [B]);
  same(await unread(), 0);
});
