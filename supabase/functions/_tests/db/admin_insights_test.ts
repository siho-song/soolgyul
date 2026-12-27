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
      ('search_empty', 'taste_fit', 'ㅅ', '${OLD}'),
      ('search_empty', 'taste_fit', 'ㅅ', '${NEW}'),
      ('label_match', 'taste_fit', null, '${NEW}'),
      ('label_miss', 'taste_fit', 'CHATEAU', '${OLD}');
  `);
  return db;
}

type Cell = { value: number | null; of: number | null };
type Row = { label: string; cells: Cell[]; note?: string | null };
type Table = {
  key: string;
  columns: string[];
  rows: Row[];
  form?: string;
  period?: string | null;
  unit?: string | null;
};
type Section = { key: string; tables: Table[] };
type Insights = { days: number | null; sections: Section[] };

const insights = async (db: PGlite, days: number | null = null) =>
  (await db.query<{ insights: Insights }>(
    "select public.soolgyul_admin_insights($1) as insights",
    [days],
  )).rows[0].insights;

function found(seen: Insights, section: string, key: string): Table {
  const table = seen.sections.find((s) => s.key === section)?.tables.find((
    t,
  ) => t.key === key);
  if (!table) throw new Error(`no table ${section}/${key}`);
  return table;
}

/** One table as `label: value/of` lines, value alone when there is no total. */
function table(seen: Insights, section: string, key: string): string[] {
  return found(seen, section, key).rows.map((row) =>
    `${row.label}: ${
      row.cells.map((cell) =>
        cell.of === null ? `${cell.value}` : `${cell.value}/${cell.of}`
      ).join(" ")
    }`
  );
}

Deno.test("web card arrivals follow the clicked card, deduplicate sessions and allow a full day", async () => {
  const db = await setUp();
  await db.exec(`
    update public.users set age_confirmed_at=created_at
      where id in ('${NEW}','${OLD}','${STAFF}');
    insert into public.drink_records
      (anonymous_session_id, alcohol_item_id, questionnaire_version, is_public)
    select 'handoff-' || i, '${ITEM}', 'sensory-questionnaire-v2', false from generate_series(1,10) i;
    insert into public.taste_cards (id, drink_record_id, snapshot_id, snapshot_ref, lifecycle,
        canonical_schema_version, semantic_snapshot, rendered_snapshot)
    select gen_random_uuid(), id, gen_random_uuid(), md5(id::text) || md5(id::text),
        'final','test','{}','{}' from public.drink_records where anonymous_session_id like 'handoff-%';
    insert into public.taste_card_generation_attempts
      (attempt_ref,idempotency_key,anonymous_session_digest,request_digest,
       reserved_result_summary_id,result_summary_id,claim_snapshot_id,state,
       conversion_key_version,conversion_expires_at,completed_at,
       ios_clicked_at,ios_arrived_at,android_clicked_at,android_arrived_at)
    select c.id::text,gen_random_uuid(),repeat(visitor,64),repeat('f',64),c.id,c.id,
      c.snapshot_id,'final','v1',now()+interval '1 day',now(),
      now()-ios_click,now()-ios_arrival,now()-android_click,now()-android_arrival
    from (values
      (1,'a',interval '2 days',null::interval,null::interval,null::interval),
      (2,'a',interval '47 hours',interval '46 hours',null,null),
      (3,'b',interval '3 days',interval '1 day',null,null),
      (4,'c',null,null,interval '2 days',null),
      (5,'d',null,null,interval '3 hours',null),
      (6,'e',null,null,interval '9 days',null),
      (7,'f',interval '1 hour',null,null,null),
      (8,'1',null,null,interval '4 days',null),
      (9,'2',null,interval '1 hour',null,null),
      (10,'3',interval '4 days',null,interval '2 days',interval '1 day')
    ) as events(num,visitor,ios_click,ios_arrival,android_click,android_arrival)
    join public.drink_records r on r.anonymous_session_id = 'handoff-' || events.num
    join public.taste_cards c on c.drink_record_id = r.id;
    -- An older app has no receipt, and a staff member must be excluded.
    update public.drink_records set user_id = '${OLD}', anonymous_session_id = null
      where anonymous_session_id = 'handoff-7';
    update public.drink_records set user_id = '${STAFF}', anonymous_session_id = null
      where anonymous_session_id = 'handoff-8';
  `);
  const week = await asUser(db, ADMIN, () => insights(db, 7));
  same(table(week, "funnel", "web_card"), [
    "iOS: 4 4/4 1/4 0/3 3/4 0/4",
    "안드로이드: 2 0/2 0/2 1/1 0/2 0/2",
    "전체: 6 4/6 1/6 1/4 3/6 0/6",
  ]);
  const month = await asUser(db, ADMIN, () => insights(db, 30));
  same(table(month, "funnel", "web_card"), [
    "iOS: 4 4/4 1/4 0/3 3/4 0/4",
    "안드로이드: 3 0/3 0/3 2/2 0/3 0/3",
    "전체: 7 4/7 1/7 2/5 3/7 0/7",
  ]);
  same(table(week, "acquisition", "signup_sources"), [
    "메타 웹 광고: 0 0/0 0/0 0/0",
    "Apple Ads: 0 0/0 0/0 0/0",
    "기타 웹 카드: 0 0/0 0/0 0/0",
    "웹 카드 + Apple Ads: 0 0/0 0/0 0/0",
    "미확인: 1 1/1 0/1 0/0",
    "전체: 1 1/1 0/1 0/0",
  ]);
  await db.exec(`
    update public.taste_card_generation_attempts set web_origin = true,
      ad_campaign = 'web_onboarding_search',created_at = now()-interval '3 days'
      where anonymous_session_digest in (repeat('a',64),repeat('b',64),repeat('1',64));
    update public.drink_records set user_id = '${NEW}',anonymous_session_id = null
      where anonymous_session_id in ('handoff-1','handoff-2');
    insert into public.apple_ads_attributions (user_id,attributed) values
      ('${NEW}',true), ('${OLD}',false), ('${STAFF}',true);
    update public.taste_card_generation_attempts set ios_clicked_at=null,ios_arrived_at=null,
      web_origin=false where anonymous_session_digest=repeat('2',64);
  `);
  const sources = await asUser(db, ADMIN, () => insights(db));
  same(found(sources, "acquisition", "web_campaigns").period, "최근 30일");
  same(table(sources, "acquisition", "web_campaigns"), [
    "캠페인 정보 없음: 5 5/5 2/5 1/5 0",
    "web_onboarding_search: 2 2/2 2/2 1/2 1",
  ]);
  same(table(sources, "acquisition", "signup_sources"), [
    "메타 웹 광고: 0 0/0 0/0 0/0",
    "Apple Ads: 0 0/0 0/0 0/0",
    "기타 웹 카드: 0 0/0 0/0 0/0",
    "웹 카드 + Apple Ads: 1 1/1 1/1 0/0",
    "미확인: 1 1/1 1/1 1/1",
    "전체: 2 2/2 2/2 1/1",
  ]);
  same(table(sources, "acquisition", "web_dropoff"), [
    "캠페인 정보 없음: 0 3 1 1 0",
    "web_onboarding_search: 0 0 1 1 0",
  ]);
  await db.exec(`
    update public.apple_ads_attributions set attributed=false where user_id='${NEW}';
    update public.taste_card_generation_attempts set ios_clicked_at=null where anonymous_session_digest=repeat('a',64);
  `);
  const missed = await asUser(db, ADMIN, () => insights(db, 7));
  same(
    table(missed, "acquisition", "signup_sources")[0],
    "메타 웹 광고: 1 1/1 1/1 0/0",
  );
  same(
    table(missed, "acquisition", "web_dropoff").at(-1),
    "web_onboarding_search: 0 0 1 0 1",
  );
  await db.exec(
    `update public.taste_card_generation_attempts set ios_clicked_at=now() where anonymous_session_digest=repeat('a',64)`,
  );
  const action = async (
    session: string,
    name: string,
    group: boolean,
    fit: unknown = null,
  ) =>
    (await db.query<{ state: unknown }>(
      `select public.soolgyul_visitor_search(result_summary_id,$2,$3,$4) state
       from public.taste_card_generation_attempts where anonymous_session_digest=repeat($1,64)`,
      [session, name, group, fit],
    )).rows[0].state;
  same(await action("b", "expose", false), { rows: [], with_search: false });
  same(await action("b", "judge", true, { id: 1 }), null);
  same(await action("a", "expose", true), { rows: [], with_search: true });
  same(await action("a", "repeat", true), null);
  const first = { rows: [{ id: 1 }], with_search: true };
  same(await action("a", "judge", true, { id: 1 }), first);
  same(await action("a", "judge", true, { id: 2 }), first);
  same(await action("a", "expose", false), first);
  same(await action("a", "repeat_click", true), first);
  same(await action("a", "repeat", true), first);
  const experiment = await asUser(db, ADMIN, () => insights(db, 7));
  same(table(experiment, "acquisition", "web_search_ab"), [
    "A · 순위만: 1 1/1 1/1 0/1",
    "B · 검색 포함: 1 1/1 1/1 1/1",
  ]);
  same(table(experiment, "acquisition", "web_search_usage"), [
    "B · 검색 포함: 1/1 1/1 1/1 1/1",
  ]);
  await db.exec(`
    update public.taste_card_generation_attempts set ad_source='meta',ad_medium='paid',
      ad_campaign='spring',ad_content='video1',ios_displayed_at=now(), ios_arrived_at=null
      where anonymous_session_digest=repeat('a',64);
    delete from public.web_signup_records;
    select public.soolgyul_keep_web_signup(null);
  `);
  const detailed = await asUser(db, ADMIN, () => insights(db));
  same(
    table(detailed, "acquisition", "web_creatives").find((s) =>
      s.startsWith("meta /")
    ),
    "meta / paid / spring / video1: 1 1 1 1 1 1",
  );
  same(table(detailed, "funnel", "web_card")[0], "iOS: 4 4/4 2/4 0/2 3/4 1/4");
  same(found(detailed, "acquisition", "signup_sources").period, "전체 기간");
  for (
    const [source, medium, meta] of [
      ["other", "paid", false],
      [null, null, true],
      ["meta", "organic", false],
      ["meta", "paid", true],
    ]
  ) {
    await db.exec("delete from public.web_signup_records");
    await db.query(
      `update public.taste_card_generation_attempts set ad_source=$1,ad_medium=$2,ad_content=null,
      ad_campaign='web_onboarding' where anonymous_session_digest=repeat('a',64)`,
      [source, medium],
    );
    await db.exec("select public.soolgyul_keep_web_signup(null)");
    same(
      (await db.query(
        `select distinct meta_web from public.web_signup_records w join public.drink_records r on r.id=w.drink_record_id where r.user_id='${NEW}'`,
      )).rows,
      [{ meta_web: meta }],
    );
  }
  await db.exec("delete from public.taste_card_generation_attempts");
  const retained = await asUser(db, ADMIN, () => insights(db));
  same(
    table(retained, "acquisition", "signup_sources")[0],
    "메타 웹 광고: 1 1/1 1/1 0/0",
  );
  same(table(retained, "acquisition", "web_creatives"), []);
  await db.exec(
    "delete from public.drink_records where id in (select drink_record_id from public.web_signup_records)",
  );
  same((await db.query("select * from public.web_signup_records")).rows, []);
  await db.close();
});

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
    "acquisition",
    "choosing",
    "fit_check",
    "missing",
    "friends",
    "members",
  ]);
  // Every table says how it is drawn and what time its numbers cover.
  same(
    seen.sections.flatMap((s) =>
      s.tables.map((t) => `${t.key} ${t.form} ${t.period}`)
    ),
    [
      "totals tiles 최근 7일",
      "weekly chart 최근 12주",
      "steps bars 최근 7일",
      "cohorts table 최근 12주",
      "first_week bars 가입 4주~3달",
      "web_card table 최근 7일",
      "signup_sources table 최근 7일",
      "web_dropoff table 최근 7일",
      "web_search_ab table 최근 7일",
      "web_search_usage table 최근 7일",
      "web_creatives table 최근 7일",
      "web_campaigns table 최근 7일",
      "sources bars 최근 7일",
      "kinds bars 최근 7일",
      "top_saved bars 최근 7일",
      "places bars 최근 7일",
      "prices bars 최근 7일",
      "badges table 지금까지",
      "empty_searches bars 최근 7일",
      "label_finds bars 최근 7일",
      "label_reads bars 최근 7일",
      "friends tiles 지금까지",
      "ages bars 지금",
      "genders bars 지금",
      "interests bars 지금",
      "devices bars 지금",
      "marketing bars 지금",
    ],
  );
});

Deno.test("admin and staff accounts are not counted, and the period narrows the counts", async () => {
  const db = await setUp();
  const all = await asUser(db, ADMIN, () => insights(db));
  same(table(all, "overview", "totals"), [
    "가입해 있는 회원: 2",
    "새 회원: 2",
    "활동 회원: 2",
    "입맛 카드: 3",
    "사진 판정: 1",
    "술 저장: 1",
  ]);
  same(found(all, "overview", "totals").period, "전체 기간");
  same(
    found(all, "overview", "totals").rows.map((row) => row.note),
    ["기간과 상관없이 지금", null, null, null, null, null],
    "all time has nothing before it to compare with",
  );
  const week = await asUser(db, ADMIN, () => insights(db, 7));
  same(table(week, "overview", "totals"), [
    "가입해 있는 회원: 2",
    "새 회원: 1",
    "활동 회원: 1",
    "입맛 카드: 2",
    "사진 판정: 1",
    "술 저장: 1",
  ]);
  // The week before: OLD came back on day 10; nobody joined, carded,
  // judged or saved.
  same(found(week, "overview", "totals").rows.slice(1).map((row) => row.note), [
    "그 전 7일에는 0",
    "그 전 7일에는 1",
    "그 전 7일에는 0",
    "그 전 7일에는 0",
    "그 전 7일에는 0",
  ]);
  const weeks = found(all, "overview", "weekly").rows.map((row) => row.label);
  same(weeks.length, 12, "twelve weeks");
  const thisWeek = (await db.query<{ label: string }>(
    "select to_char(date_trunc('week', now() at time zone 'Asia/Seoul'), 'MM/DD') as label",
  )).rows[0].label;
  same(weeks[11], thisWeek, "the newest week last, for the chart");
});

Deno.test("the steps count the members who joined, a return only once the second week passed", async () => {
  const db = await setUp();
  const seen = await asUser(db, ADMIN, () => insights(db));
  same(table(seen, "funnel", "steps"), [
    "가입: 2/2",
    "입맛 카드 만듦: 2/2",
    "사진 판정 해 봄: 1/2",
    "술 저장해 봄: 1/2",
    "둘째 주에 다시 옴: 1/1",
  ]);
  // Nobody joined 28 to 90 days ago.
  same(table(seen, "funnel", "first_week"), [
    "첫 주에 판정해 봄: 0/0",
    "첫 주에 판정 안 함: 0/0",
  ]);
});

Deno.test("free text shows only when two people wrote it, a word half typed never", async () => {
  const db = await setUp();
  const seen = await asUser(db, ADMIN, () => insights(db));
  same(table(seen, "missing", "empty_searches"), ["샤또 마고: 2"]);
  same(table(seen, "missing", "label_finds"), [
    "바로 찾음: 1/2",
    "못 찾음: 1/2",
    "후보 중에서 직접 고름: 0/2",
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
    "생일 모름: 1/2",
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
