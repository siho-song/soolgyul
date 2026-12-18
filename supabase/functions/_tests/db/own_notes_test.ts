import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { same } from "../helpers/assert.ts";

// 내 피드 in the database: the member's own friend-visible notes, the newest first.

const A = "a0000000-0000-4000-8000-0000000000a1";
const B = "a0000000-0000-4000-8000-0000000000b2";
const ITEM = "b0000000-0000-4000-8000-000000000c01";

Deno.test("own notes db: only my shown records with a final card, newest first, paged; others' and private ones left out", async () => {
  const db = await createSupabaseLikeDatabase();
  const rec = (n: number) =>
    `d0000000-0000-4000-8000-0000000000${String(n).padStart(2, "0")}`;
  await db.exec(`
    insert into auth.users (id, email, raw_app_meta_data, last_sign_in_at) values
      ('${A}', 'a@example.test', '{"provider":"kakao"}', now()),
      ('${B}', 'b@example.test', '{"provider":"kakao"}', now());
    insert into public.alcohol_categories (id, category_key, name_ko, sort_order)
      values ('c0000000-0000-4000-8000-000000000c01', 'wine', '와인', 1);
    insert into public.alcohol_items (id, name_ko, alcohol_category_id, publish_status, published_at)
      values ('${ITEM}', '테스트 술', 'c0000000-0000-4000-8000-000000000c01', 'published', now());
    insert into public.drink_records (id, user_id, alcohol_item_id, questionnaire_version, is_public, created_at) values
      ('${
    rec(1)
  }', '${A}', '${ITEM}', 'sensory-questionnaire-v2', true, '2026-12-01T00:00:00Z'),
      ('${
    rec(2)
  }', '${A}', '${ITEM}', 'sensory-questionnaire-v2', true, '2026-12-02T00:00:00Z'),
      ('${
    rec(3)
  }', '${A}', '${ITEM}', 'sensory-questionnaire-v2', false, '2026-12-03T00:00:00Z'),
      ('${
    rec(4)
  }', '${B}', '${ITEM}', 'sensory-questionnaire-v2', true, '2026-12-04T00:00:00Z'),
      ('${
    rec(5)
  }', '${A}', '${ITEM}', 'sensory-questionnaire-v2', true, '2026-12-05T00:00:00Z');
    insert into public.taste_cards (id, drink_record_id, snapshot_id, snapshot_ref, lifecycle,
        canonical_schema_version, semantic_snapshot, rendered_snapshot)
      select gen_random_uuid(), id, gen_random_uuid(), md5(id::text) || md5(id::text),
        case when id = '${
    rec(5)
  }' then 'draft' else 'final' end, 'test', '{}'::jsonb, '{}'::jsonb
      from public.drink_records where id <> '${rec(5)}';
  `);
  const ask = async (before: string | null, limit: number) =>
    (await db.query<{ notes: { id: string; friend_id: string }[] }>(
      "select public.soolgyul_own_notes($1, $2, $3) as notes",
      [A, before, limit],
    )).rows[0].notes;
  const all = await ask(null, 10);
  // Private (3), someone else's (4) and no card yet (5) are out.
  same(all.map((n) => n.id), [rec(2), rec(1)]);
  same(all.every((n) => n.friend_id === A), true);
  same((await ask(null, 1)).map((n) => n.id), [rec(2)]);
  same((await ask("2026-12-02T00:00:00Z", 10)).map((n) => n.id), [rec(1)]);
});

Deno.test("own notes db: a new record starts shown to friends", async () => {
  const db = await createSupabaseLikeDatabase();
  await db.exec(`
    insert into auth.users (id, email, raw_app_meta_data, last_sign_in_at) values
      ('${A}', 'a@example.test', '{"provider":"kakao"}', now());
    insert into public.alcohol_categories (id, category_key, name_ko, sort_order)
      values ('c0000000-0000-4000-8000-000000000c01', 'wine', '와인', 1);
    insert into public.alcohol_items (id, name_ko, alcohol_category_id, publish_status, published_at)
      values ('${ITEM}', '테스트 술', 'c0000000-0000-4000-8000-000000000c01', 'published', now());
    insert into public.drink_records (id, user_id, alcohol_item_id, questionnaire_version)
      values ('d0000000-0000-4000-8000-000000000099', '${A}', '${ITEM}', 'sensory-questionnaire-v2');
  `);
  const { rows } = await db.query<{ is_public: boolean }>(
    "select is_public from public.drink_records",
  );
  same(rows[0].is_public, true);
});
