import { PGlite } from "npm:@electric-sql/pglite@0.3.14";
import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { asUser, refusal } from "../helpers/db_session.ts";
import { same } from "../helpers/assert.ts";

// The admin's 데이터 page: only an admin reads it, admin and staff accounts
// are not counted, a free-text answer shows only when two people wrote it,
// and each screen counts what its title says.

const ADMIN = "a0000000-0000-4000-8000-000000000071";
const EDITOR = "a0000000-0000-4000-8000-000000000072";
const STAFF = "a0000000-0000-4000-8000-000000000073";
const OLD = "a0000000-0000-4000-8000-000000000074";
const NEW = "a0000000-0000-4000-8000-000000000075";
const WINE = "c0000000-0000-4000-8000-000000000071";
const ITEM = "b0000000-0000-4000-8000-000000000071";
const OLD_RECORD = "d0000000-0000-4000-8000-000000000071";
const NEW_RECORD = "d0000000-0000-4000-8000-000000000072";
const ANON_RECORD = "d0000000-0000-4000-8000-000000000073";
const ADMIN_RECORD = "d0000000-0000-4000-8000-000000000074";

async function setUp() {
  const db = await createSupabaseLikeDatabase();
  await db.exec(`
    insert into auth.users (id, email, raw_app_meta_data, last_sign_in_at) values
      ('${ADMIN}', 'admin@admin.soolgyul.com', '{"provider":"email","soolgyul_staff":"true"}', now()),
      ('${EDITOR}', 'editor@admin.soolgyul.com', '{"provider":"email","soolgyul_staff":"true"}', now()),
      ('${STAFF}', 'staff@admin.soolgyul.com', '{"provider":"email","soolgyul_staff":"true"}', now()),
      ('${OLD}', 'old@example.test', '{"provider":"google"}', now()),
      ('${NEW}', 'new@example.test', '{"provider":"kakao"}', now());
    insert into public.admin_user_roles (user_id, role) values
      ('${ADMIN}', 'admin'), ('${EDITOR}', 'editor');
    update public.users set created_at = now() - interval '20 days', birth_date = '1995-05-01'
      where id = '${OLD}';
    update public.users set created_at = now() - interval '2 days' where id = '${NEW}';
    update public.users set created_at = now() - interval '2 days' where id = '${STAFF}';

    insert into public.alcohol_categories (id, category_key, name_ko, sort_order)
      values ('${WINE}', 'wine', '와인', 1);
    insert into public.alcohol_items (id, name_ko, alcohol_category_id, publish_status, published_at)
      values ('${ITEM}', '테스트 와인', '${WINE}', 'published', now());

    -- OLD made a card on joining and came back on day 10.
    insert into public.sign_in_records (occurred_at, user_id, ip, user_agent)
      values (now() - interval '10 days', '${OLD}', '127.0.0.1', 'test');
    -- NEW judged a bottle, saved what it found, then recorded it.
    insert into public.user_fit_judgments (id, user_id, source, drink_ids, judged_at)
      values (gen_random_uuid(), '${NEW}', 'bottle', array['${ITEM}']::uuid[], now() - interval '1 day');
    insert into public.user_fit_judgments (id, user_id, source, drink_ids, judged_at)
      values (gen_random_uuid(), '${STAFF}', 'menu', array['${ITEM}']::uuid[], now() - interval '1 day');
    insert into public.user_saved_drinks (user_id, alcohol_item_id, fit_badge, created_at)
      values ('${NEW}', '${ITEM}', 'star', now() - interval '1 day');
    insert into public.drink_records
        (id, user_id, anonymous_session_id, alcohol_item_id, questionnaire_version, is_public, created_at)
      values
        ('${OLD_RECORD}', '${OLD}', null, '${ITEM}', 'sensory-questionnaire-v2', true, now() - interval '19 days'),
        ('${NEW_RECORD}', '${NEW}', null, '${ITEM}', 'sensory-questionnaire-v2', false, now() - interval '12 hours'),
        ('${ANON_RECORD}', null, 'anon-session-1', '${ITEM}', 'sensory-questionnaire-v2', false, now()),
        ('${ADMIN_RECORD}', '${ADMIN}', null, '${ITEM}', 'sensory-questionnaire-v2', false, now());
    insert into public.taste_cards (id, drink_record_id, snapshot_id, snapshot_ref, lifecycle,
        canonical_schema_version, semantic_snapshot, rendered_snapshot)
      select gen_random_uuid(), id, gen_random_uuid(), md5(id::text) || md5(id::text),
        'final', 'test', '{}'::jsonb, '{}'::jsonb
      from public.drink_records;
    insert into public.tasting_notes (drink_record_id, purchase_place, purchase_price_won, rating) values
      ('${OLD_RECORD}', '와인앤모어', 30000, null),
      ('${NEW_RECORD}', '와인앤모어', 15000, 4.5);

    insert into public.drink_discovery_events (kind, surface, query_text, user_id) values
      ('search_empty', 'taste_fit', '샤또 마고', '${OLD}'),
      ('search_empty', 'taste_fit', '샤또 마고 ', '${NEW}'),
      ('search_empty', 'taste_fit', '샤또 마고', '${ADMIN}'),
      ('search_empty', 'taste_fit', '혼자 친 말', '${NEW}'),
      ('search_empty', 'taste_fit', '혼자 친 말', '${STAFF}'),
      ('label_match', 'taste_fit', null, '${NEW}'),
      ('label_miss', 'taste_fit', 'CHATEAU', '${OLD}');
  `);
  return db;
}

type Cell = { value: number | null; of: number | null };
type Row = { label: string; cells: Cell[] };
type Table = { key: string; columns: string[]; rows: Row[] };
type Section = { key: string; tables: Table[] };
type Insights = { days: number | null; sections: Section[] };

const insights = async (db: PGlite, days: number | null = null) =>
  (await db.query<{ insights: Insights }>(
    "select public.soolgyul_admin_insights($1) as insights",
    [days],
  )).rows[0].insights;

/** One table as `label: value/of` lines, value alone when there is no total. */
function table(seen: Insights, section: string, key: string): string[] {
  const found = seen.sections.find((s) => s.key === section)?.tables.find((
    t,
  ) => t.key === key);
  if (!found) throw new Error(`no table ${section}/${key}`);
  return found.rows.map((row) =>
    `${row.label}: ${
      row.cells.map((cell) =>
        cell.of === null ? `${cell.value}` : `${cell.value}/${cell.of}`
      ).join(" ")
    }`
  );
}

Deno.test("only an admin reads the insights, for 7 or 30 days or all time", async () => {
  const db = await setUp();
  for (const caller of [EDITOR, OLD]) {
    same(
      await refusal(() => asUser(db, caller, () => insights(db))),
      "admin_role_required",
      `as ${caller}`,
    );
  }
  same(
    await refusal(() => asUser(db, ADMIN, () => insights(db, 14))),
    "insights_days_invalid",
  );
  const seen = await asUser(db, ADMIN, () => insights(db, 7));
  same(seen.days, 7);
  same(seen.sections.map((s) => s.key), [
    "overview",
    "funnel",
    "returns",
    "missing",
    "choosing",
    "members",
    "friends",
    "fit_check",
  ]);
});

Deno.test("admin and staff accounts are not counted, and the period narrows the counts", async () => {
  const db = await setUp();
  const all = await asUser(db, ADMIN, () => insights(db));
  same(table(all, "overview", "totals"), [
    "지금 회원 수: 2",
    "새 회원: 2",
    "활동 회원: 2",
    "카드: 3",
    "판정: 1",
    "저장: 1",
  ]);
  const week = await asUser(db, ADMIN, () => insights(db, 7));
  same(table(week, "overview", "totals"), [
    "지금 회원 수: 2",
    "새 회원: 1",
    "활동 회원: 1",
    "카드: 2",
    "판정: 1",
    "저장: 1",
  ]);
  same(
    table(all, "overview", "weekly").length,
    12,
    "twelve weeks, the newest first",
  );
});

Deno.test("the steps count the members who joined, a return only once the second week passed", async () => {
  const db = await setUp();
  const seen = await asUser(db, ADMIN, () => insights(db));
  same(table(seen, "funnel", "steps"), [
    "가입: 2/2",
    "첫 카드: 2/2",
    "첫 판정: 1/2",
    "첫 저장: 1/2",
    "가입 둘째 주에 다시 옴: 1/1",
  ]);
});

Deno.test("free text shows only when two people wrote it", async () => {
  const db = await setUp();
  const seen = await asUser(db, ADMIN, () => insights(db));
  same(table(seen, "missing", "empty_searches"), ["샤또 마고: 2"]);
  same(table(seen, "missing", "label_finds"), [
    "찾음: 1/2",
    "못 찾음: 1/2",
    "후보에서 직접 고름: 0/2",
  ]);
  same(table(seen, "choosing", "places"), ["와인앤모어: 2"]);
  same(table(seen, "choosing", "prices"), [
    "2만 원 미만: 1/2",
    "2만~5만 원: 1/2",
    "5만~10만 원: 0/2",
    "10만 원 이상: 0/2",
  ]);
  same(table(seen, "choosing", "sources"), [
    "술병 사진: 1/1",
    "메뉴판 사진: 0/1",
    "앨범 사진: 0/1",
  ]);
  same(table(seen, "choosing", "kinds"), ["와인: 1/1"]);
  same(table(seen, "choosing", "top_saved"), ["테스트 와인: 1"]);
});

Deno.test("members, friends and the verdicts that came true", async () => {
  const db = await setUp();
  const seen = await asUser(db, ADMIN, () => insights(db));
  same(table(seen, "members", "ages"), [
    "19~24세: 0/2",
    "25~29세: 0/2",
    "30~34세: 1/2",
    "35~39세: 0/2",
    "40대: 0/2",
    "50세 이상: 0/2",
    "모름: 1/2",
  ]);
  same(
    table(seen, "friends", "friends").find((row) =>
      row.startsWith("친구에게 보이는 기록")
    ),
    "친구에게 보이는 기록: 1/2",
  );
  same(table(seen, "fit_check", "badges")[0], "딱 맞는 PICK: 1 1/1 1/1 4.5");
  same(
    table(seen, "fit_check", "badges")[1],
    "무난한 PICK: 0 0/0 0/0 null",
  );
});
