import { PGlite } from "npm:@electric-sql/pglite@0.3.14";
import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { asRole } from "../helpers/db_session.ts";
import {
  rejects as assertRejects,
  same as assertEquals,
} from "../helpers/assert.ts";

// Applies every migration to a database that mimics a fresh Supabase project
// (client roles, auth/storage/cron stubs and the permissive default
// privileges) and checks the privileges and policies the product relies on.

const CLIENT_FUNCTIONS = {
  anon: [
    "soolgyul_get_app_gate",
    "soolgyul_get_published_posts",
    "soolgyul_get_suggested_drinks",
    // The night's count of the catalog: open only with the job's secret.
    "soolgyul_kind_spreads_bottles",
    // The hourly job that raises the minimum to the stores' version: open
    // only with the job's secret.
    "soolgyul_raise_app_minimum",
    "soolgyul_record_discovery_event",
    // PostgREST's check before every request, run as the caller.
    "soolgyul_refuse_sessions_before_deletion",
    "soolgyul_search_catalog",
    "soolgyul_store_kind_spreads",
  ],
  authenticated: [
    "soolgyul_accept_policy_update",
    "soolgyul_account_active",
    "soolgyul_admin_add_editorial_photo",
    "soolgyul_admin_change_editorial_status",
    "soolgyul_admin_delete_editorial_draft",
    "soolgyul_admin_delete_editorial_photo",
    "soolgyul_admin_delete_site_post",
    "soolgyul_admin_describe_editorial_photos",
    "soolgyul_admin_discard_editorial_photo_upload",
    "soolgyul_admin_get_my_role",
    "soolgyul_admin_has_role",
    "soolgyul_admin_insights",
    "soolgyul_admin_list_editorial_articles",
    "soolgyul_admin_list_site_posts",
    "soolgyul_admin_list_support_inquiries",
    "soolgyul_admin_marketing_push_overview",
    "soolgyul_admin_new_editorial_photo_key",
    "soolgyul_admin_reorder_editorial_photos",
    "soolgyul_admin_save_editorial_article",
    "soolgyul_admin_save_site_post",
    "soolgyul_admin_set_support_inquiry_answered",
    "soolgyul_admin_start_marketing_push",
    "soolgyul_admin_support_inquiry_photo_keys",
    "soolgyul_clear_my_fit_judgments",
    "soolgyul_complete_my_profile",
    "soolgyul_delete_my_fit_judgments",
    "soolgyul_display_name_available",
    "soolgyul_get_app_gate",
    "soolgyul_get_home_lineups",
    "soolgyul_get_marketing_consent",
    "soolgyul_get_my_deletion_state",
    "soolgyul_get_my_drink_history",
    "soolgyul_get_my_fit_judgments",
    "soolgyul_get_my_profile_preferences",
    "soolgyul_get_my_profile_status",
    "soolgyul_get_my_record_summary",
    "soolgyul_get_my_tasting_note",
    "soolgyul_get_published_posts",
    "soolgyul_get_suggested_drinks",
    "soolgyul_get_support_photo_upload",
    "soolgyul_is_my_drink_saved",
    "soolgyul_my_account_ready",
    "soolgyul_private_upload_allowed",
    "soolgyul_profile_upload_allowed",
    "soolgyul_record_discovery_event",
    "soolgyul_refuse_sessions_before_deletion",
    "soolgyul_register_push_device",
    "soolgyul_replace_my_drink_interests",
    "soolgyul_restore_my_account",
    "soolgyul_save_my_tasting_note",
    "soolgyul_search_catalog",
    "soolgyul_set_marketing_consent",
    "soolgyul_submit_support_inquiry",
    "soolgyul_unregister_push_device",
    "soolgyul_unsave_my_drink",
    "soolgyul_update_my_display_name",
  ],
};

// Table privileges per client role; tables that are absent carry none.
const CLIENT_TABLE_PRIVILEGES: Record<string, Record<string, string>> = {
  // app_gates: the 1.0 store apps read the gate as a table.
  anon: {
    app_gates: "SELECT",
    site_posts: "SELECT",
  },
  authenticated: {
    app_gates: "SELECT",
  },
};

const ids = {
  activeUser: "a0000000-0000-4000-8000-000000000001",
  scheduledUser: "a0000000-0000-4000-8000-000000000002",
  editor: "a0000000-0000-4000-8000-000000000003",
  admin: "a0000000-0000-4000-8000-000000000004",
  questionnaire: "sensory-questionnaire-v2",
  category: "c0000000-0000-4000-8000-000000000001",
  item: "e0000000-0000-4000-8000-000000000001",
  publishedArticle: "d0000000-0000-4000-8000-000000000001",
  draftArticle: "d0000000-0000-4000-8000-000000000002",
};

async function rowCount(
  db: PGlite,
  sql: string,
  params: unknown[] = [],
): Promise<number> {
  const result = await db.query<{ count: number }>(
    `select count(*)::int as count from (${sql}) rows`,
    params,
  );
  return result.rows[0].count;
}

// Rows an UPDATE or DELETE touched; RLS hides rows instead of raising.
async function affectedRows(db: PGlite, sql: string): Promise<number> {
  const result = await db.query<{ count: number }>(
    `with changed as (${sql}) select count(*)::int as count from changed`,
  );
  return result.rows[0].count;
}

async function seedFixtures(db: PGlite) {
  await db.exec(`
    insert into auth.users (id, email, raw_app_meta_data, last_sign_in_at) values
      ('${ids.activeUser}', 'active@example.test', '{"provider":"kakao"}', now()),
      ('${ids.scheduledUser}', 'scheduled@example.test', '{"provider":"kakao"}', now()),
      ('${ids.editor}', 'editor@example.test', '{"provider":"google"}', now()),
      ('${ids.admin}', 'admin@admin.soolgyul.com', '{"provider":"email","soolgyul_staff":"true"}', now());
    update public.users
      set deletion_requested_at = now()
      where id = '${ids.scheduledUser}';
    insert into public.admin_user_roles (user_id, role) values
      ('${ids.editor}', 'editor'), ('${ids.admin}', 'admin');
    insert into public.alcohol_categories (id, category_key, name_ko, sort_order)
      values ('${ids.category}', 'wine', '와인', 1);
    insert into public.alcohol_items (id, name_ko, alcohol_category_id, publish_status, published_at)
      values ('${ids.item}', '테스트 술', '${ids.category}', 'published', now());
    insert into public.editorial_articles (id, body, status, published_at)
    values
      ('${ids.publishedArticle}', '공개 글', 'published', now() - interval '1 day'),
      ('${ids.draftArticle}', '초안 글', 'draft', null);
    insert into public.editorial_article_media_assets
      (article_id, storage_bucket, storage_object_path)
    values
      ('${ids.publishedArticle}', 'soolgyul-editorial', 'articles/published/cover.webp'),
      ('${ids.draftArticle}', 'soolgyul-editorial', 'articles/draft/cover.webp');
    insert into storage.objects (bucket_id, name) values
      ('soolgyul-editorial', 'articles/published/cover.webp'),
      ('soolgyul-editorial', 'articles/draft/cover.webp'),
      ('soolgyul-editorial', 'articles/orphan.webp');
  `);
}

async function insertRecord(
  db: PGlite,
  input: {
    id: string;
    userId: string | null;
    anonymousSessionId: string | null;
    idempotencyKey: string;
    createdAt?: string;
  },
) {
  await db.query(
    `insert into public.drink_records
       (id, user_id, anonymous_session_id, questionnaire_version,
        alcohol_item_id, idempotency_key, created_at)
     values ($1, $2, $3, $4, $5, $6, coalesce($7::timestamptz, now()))`,
    [
      input.id,
      input.userId,
      input.anonymousSessionId,
      ids.questionnaire,
      ids.item,
      input.idempotencyKey,
      input.createdAt ?? null,
    ],
  );
  await db.query(
    `insert into public.drink_record_answers
       (drink_record_id, question_key)
     values ($1, 'aroma')`,
    [input.id],
  );
}

async function insertAttempt(
  db: PGlite,
  input: {
    ref: string;
    digest: string;
    address?: string;
    createdAt?: string;
    final?: { recordId: string; cardId: string; snapshotId: string };
  },
) {
  const key = crypto.randomUUID();
  if (input.final) {
    await db.query(
      `insert into public.taste_card_generation_attempts
         (attempt_ref, idempotency_key, anonymous_session_digest, request_digest,
          reserved_record_id, reserved_result_summary_id, state, result_summary_id,
          claim_snapshot_id, conversion_key_version, conversion_expires_at,
          completed_at, created_at)
       values ($1, $2, $3, repeat('a', 64), $4, $5, 'final', $5, $6, 'v1',
               now(), now(), coalesce($7::timestamptz, now()))`,
      [
        input.ref,
        key,
        input.digest,
        input.final.recordId,
        input.final.cardId,
        input.final.snapshotId,
        input.createdAt ?? null,
      ],
    );
    return;
  }
  await db.query(
    `insert into public.taste_card_generation_attempts
       (attempt_ref, idempotency_key, anonymous_session_digest, request_digest,
        created_at, client_address_digest)
     values ($1, $2, $3, repeat('a', 64), coalesce($4::timestamptz, now()), $5)`,
    [
      input.ref,
      key,
      input.digest,
      input.createdAt ?? null,
      input.address ?? null,
    ],
  );
}

Deno.test("applied migrations expose only the intended privileges and policies", async (t) => {
  const db = await createSupabaseLikeDatabase();
  try {
    await seedFixtures(db);
    await t.step(
      "web signup evidence stays private and follows record deletion",
      async () => {
        const result = await db.query(
          `select relrowsecurity as rls, con.confdeltype as deletion,
                has_table_privilege('anon', c.oid,'SELECT') as anon,
                has_table_privilege('authenticated', c.oid,'SELECT') as member
           from pg_class c join pg_constraint con on con.conrelid=c.oid
          where c.oid='public.web_signup_records'::regclass
            and con.confrelid='public.drink_records'::regclass`,
        );
        assertEquals(result.rows, [{
          rls: true,
          deletion: "c",
          anon: false,
          member: false,
        }]);
      },
    );

    await t.step(
      "client roles execute only the allow-listed functions",
      async () => {
        const result = await db.query<
          { proname: string; anon: boolean; authenticated: boolean }
        >(
          `select p.proname,
                has_function_privilege('anon', p.oid, 'EXECUTE') as anon,
                has_function_privilege('authenticated', p.oid, 'EXECUTE') as authenticated
         from pg_proc p
         where p.pronamespace = 'public'::regnamespace
         order by p.proname`,
        );
        for (const role of ["anon", "authenticated"] as const) {
          const exposed = result.rows.filter((row) => row[role]).map((row) =>
            row.proname
          );
          assertEquals(exposed, CLIENT_FUNCTIONS[role], `${role} functions`);
        }
        const serviceDenied = await db.query<{ proname: string }>(
          `select p.proname from pg_proc p
         where p.pronamespace = 'public'::regnamespace
           and not has_function_privilege('service_role', p.oid, 'EXECUTE')`,
        );
        assertEquals(serviceDenied.rows, [], "service_role functions");
      },
    );

    await t.step(
      "client roles hold only the listed table privileges",
      async () => {
        const result = await db.query<
          { relname: string; anon: string | null; authenticated: string | null }
        >(
          `select c.relname,
           (select string_agg(privilege, ',' order by privilege)
              from unnest(array['SELECT','INSERT','UPDATE','DELETE']) privilege
             where has_table_privilege('anon', c.oid, privilege)) as anon,
           (select string_agg(privilege, ',' order by privilege)
              from unnest(array['SELECT','INSERT','UPDATE','DELETE']) privilege
             where has_table_privilege('authenticated', c.oid, privilege)) as authenticated
         from pg_class c
         where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v')
         order by c.relname`,
        );
        for (const role of ["anon", "authenticated"] as const) {
          const actual = Object.fromEntries(
            result.rows.filter((row) => row[role] !== null)
              .map((row) => [row.relname, row[role]]),
          );
          assertEquals(actual, CLIENT_TABLE_PRIVILEGES[role], `${role} tables`);
        }
        const cardColumns = await db.query<{ column_name: string }>(
          `select column_name from information_schema.column_privileges
         where table_schema = 'public' and table_name = 'taste_cards'
           and grantee = 'authenticated' and privilege_type = 'SELECT'
         order by column_name`,
        );
        assertEquals(
          cardColumns.rows.map((row) => row.column_name),
          [],
          "authenticated taste_cards columns",
        );
      },
    );

    await t.step("every public table enforces row level security", async () => {
      const unprotected = await db.query<{ relname: string }>(
        `select relname from pg_class
         where relnamespace = 'public'::regnamespace and relkind = 'r' and not relrowsecurity`,
      );
      assertEquals(unprotected.rows, [], "tables without RLS");
    });

    await t.step(
      "what 좋아요한 카드, 저장한 글 and the home's guide kept is gone",
      async () => {
        const left = await db.query<{ name: string }>(
          `select relname as name from pg_class
           where relnamespace = 'public'::regnamespace
             and relname in ('user_liked_drink_cards', 'user_saved_articles')
           union all
           select proname from pg_proc
           where pronamespace = 'public'::regnamespace
             and proname in ('soolgyul_my_liked_cards', 'soolgyul_my_recent_card_guides')`,
        );
        assertEquals(left.rows, [], "left behind");
      },
    );

    await t.step(
      "signup trigger trusts only the app metadata flags",
      async () => {
        const forged = "e0000000-0000-4000-8000-000000000001";
        const synthetic = "e0000000-0000-4000-8000-000000000002";
        const unknown = "e0000000-0000-4000-8000-000000000003";
        const staff = "e0000000-0000-4000-8000-000000000004";
        await db.exec(`
        insert into auth.users (id, email, raw_app_meta_data, raw_user_meta_data) values
          ('${forged}', 'forged@example.test', '{"provider":"email"}', '{"soolgyul_test_user":"true","soolgyul_staff":"true"}'),
          ('${synthetic}', 'synthetic@example.test', '{"provider":"email","soolgyul_test_user":"true"}', '{}'),
          ('${unknown}', 'unknown@example.test', '{"provider":"github"}', '{}'),
          ('${staff}', 'staff@example.test', '{"provider":"email","soolgyul_staff":"true"}', '{}');
      `);
        const rows = await db.query<{ id: string; auth_provider: string }>(
          `select id, auth_provider from public.users where id in ($1, $2, $3, $4) order by id`,
          [forged, synthetic, unknown, staff],
        );
        // The admin API marks an account as staff right after creating it.
        const marked = "e0000000-0000-4000-8000-000000000005";
        await db.exec(`
        insert into auth.users (id, email, raw_app_meta_data) values
          ('${marked}', 'marked@example.test', '{"provider":"email"}');
        update auth.users
          set raw_app_meta_data = raw_app_meta_data || '{"soolgyul_staff":"true"}'
          where id = '${marked}';
      `);
        const markedRows = await db.query<{ auth_provider: string }>(
          `select auth_provider from public.users where id = $1`,
          [marked],
        );
        assertEquals(markedRows.rows, [{ auth_provider: "email" }], "marked");
        // Anyone can sign up by email and write their own user metadata, so
        // that account is no member. Only the flags the service writes make
        // a test account or a staff account (the administrator web's kind).
        assertEquals(
          rows.rows,
          [
            { id: synthetic, auth_provider: "test" },
            { id: staff, auth_provider: "email" },
          ],
          "provisioned users",
        );
      },
    );

    await t.step(
      "signup completes once and feeds the single adult-profile rule",
      async () => {
        const member = "a0000000-0000-4000-8000-000000000009";
        await db.exec(
          `insert into auth.users (id, email, raw_app_meta_data) values
        ('${member}', 'member@example.test', '{"provider":"google"}')`,
        );
        const complete = (name: string, gender: string | null) =>
          db.query<
            { result: { profile_complete: boolean; display_name: string } }
          >(
            `select public.soolgyul_complete_my_profile(
             gen_random_uuid(), $1, date '1990-03-21', true, 'soolgyul-terms-v1',
             'soolgyul-privacy-v1', 'soolgyul-marketing-v1', true, true, false,
             $2, $3) as result`,
            [name, gender, gender !== null],
          );
        await asRole(db, "authenticated", member, async () => {
          await assertRejects(
            () =>
              db.query(
                `select public.soolgyul_complete_my_profile(
                 gen_random_uuid(), '민지', (current_date - interval '1 year')::date, true,
                 'soolgyul-terms-v1', 'soolgyul-privacy-v1', 'soolgyul-marketing-v1',
                 true, true, false)`,
              ),
            "age_gate_required",
            "minor signup",
          );
          const first = await complete("민지", "female");
          assertEquals(
            first.rows[0].result.profile_complete,
            true,
            "first signup",
          );
          const retry = await complete("다른이름", null);
          assertEquals(
            retry.rows[0].result.display_name,
            "민지",
            "retry keeps the name",
          );
          const status = await db.query<
            { result: { profile_complete: boolean } }
          >(
            "select public.soolgyul_get_my_profile_status() as result",
          );
          assertEquals(status.rows[0].result.profile_complete, true, "status");
          await assertRejects(
            () =>
              db.query("select public.soolgyul_adult_profile_complete($1)", [
                member,
              ]),
            "permission denied",
            "rule is service-only",
          );
        });
        const stored = await db.query<
          { birth_date: string; gender: string; rule: boolean }
        >(
          `select birth_date::text, gender, public.soolgyul_adult_profile_complete(id) as rule
         from public.users where id = $1`,
          [member],
        );
        assertEquals(
          stored.rows,
          [{ birth_date: "1990-03-21", gender: "female", rule: true }],
          "stored profile",
        );
      },
    );

    await t.step(
      "writes wait for a finished sign-up, and pictures go only where an inquiry keeps them",
      async () => {
        // Finished signing up in the step above; the fixture member has not.
        const member = "a0000000-0000-4000-8000-000000000009";
        const inquiry = "b0000000-0000-4000-8000-000000000001";
        const picture = (owner: string, file = `0-${"a".repeat(64)}.jpg`) =>
          `${owner}/inquiries/${inquiry}/${file}`;
        const upload = (name: string) =>
          db.query(
            "insert into storage.objects (bucket_id, name) values ('soolgyul-private', $1)",
            [name],
          );
        await asRole(db, "authenticated", ids.activeUser, async () => {
          await assertRejects(
            () => upload(picture(ids.activeUser)),
            "row-level security",
            "unfinished upload",
          );
          await assertRejects(
            () =>
              db.query(
                `select public.soolgyul_submit_support_inquiry(
                   gen_random_uuid(), 'service', 'a@example.test', '문의 내용이에요')`,
              ),
            "active_account_required",
            "unfinished inquiry",
          );
        });
        const target = (sha = "a".repeat(64), index = 0, format = "jpg") =>
          db.query<{ target: { photo: string; upload_url: string } }>(
            `select public.soolgyul_get_support_photo_upload($1, $2, $3, $4)
               as target`,
            [inquiry, index, sha, format],
          );
        await asRole(db, "authenticated", ids.activeUser, async () => {
          await assertRejects(
            () => target(),
            "active_account_required",
            "an unfinished member's upload address",
          );
        });
        await asRole(db, "anon", null, async () => {
          await assertRejects(
            () => target(),
            "permission denied",
            "a visitor's upload address",
          );
        });
        await asRole(db, "authenticated", member, async () => {
          // The server names the place, and the bucket takes it.
          const given = (await target()).rows[0].target;
          assertEquals(
            given,
            {
              photo: picture(member),
              upload_url: `/storage/v1/object/soolgyul-private/${
                picture(member)
              }`,
            },
            "the upload address",
          );
          await upload(given.photo);
          for (
            const [sha, index, format] of [
              ["A".repeat(64), 0, "jpg"],
              ["a".repeat(63), 0, "jpg"],
              ["a".repeat(64), 5, "jpg"],
              ["a".repeat(64), 0, "gif"],
            ] as const
          ) {
            await assertRejects(
              () => target(sha, index, format),
              "photo_invalid",
              `${sha.length} ${index} ${format}`,
            );
          }
          await assertRejects(
            () => upload(`${member}/anything.jpg`),
            "row-level security",
            "a path no inquiry uses",
          );
          await assertRejects(
            () => upload(picture(ids.activeUser)),
            "row-level security",
            "another member's folder",
          );
        });
        await db.query(
          `insert into storage.objects (bucket_id, name)
           select 'soolgyul-private', $1 || '/inquiries/earlier/' || n
           from generate_series(1, 59) as n`,
          [member],
        );
        await asRole(db, "authenticated", member, async () => {
          await assertRejects(
            () => upload(picture(member, `1-${"b".repeat(64)}.png`)),
            "row-level security",
            "the sixty-first of the day",
          );
        });
        await db.query("delete from storage.objects where name like $1", [
          member + "/%",
        ]);
      },
    );

    await t.step(
      "a finished member registers and forgets a phone's notification address; no client touches the table",
      async () => {
        const member = "a0000000-0000-4000-8000-000000000009";
        const other = "a0000000-0000-4000-8000-00000000000a";
        const phone = "p".repeat(140);
        await db.exec(
          `insert into auth.users (id, email, raw_app_meta_data) values
        ('${other}', 'other@example.test', '{"provider":"kakao"}')`,
        );
        await asRole(db, "authenticated", other, async () => {
          await db.query(
            `select public.soolgyul_complete_my_profile(
             gen_random_uuid(), '지호', date '1991-05-02', true, 'soolgyul-terms-v1',
             'soolgyul-privacy-v1', 'soolgyul-marketing-v1', true, true, false,
             null, false)`,
          );
        });
        const register = (token: string, platform = "android") =>
          db.query("select public.soolgyul_register_push_device($1, $2)", [
            token,
            platform,
          ]);
        const forget = (token: string) =>
          db.query("select public.soolgyul_unregister_push_device($1)", [
            token,
          ]);
        const stored = async () =>
          (await db.query<{ user_id: string; platform: string }>(
            `select user_id, platform from public.user_push_devices
             order by registered_at, token`,
          )).rows;

        await asRole(db, "authenticated", ids.activeUser, async () => {
          await assertRejects(
            () => register(phone),
            "active_account_required",
            "unfinished registration",
          );
        });
        await asRole(db, "anon", null, async () => {
          await assertRejects(
            () => register(phone),
            "permission denied",
            "visitor registration",
          );
        });
        await asRole(db, "authenticated", member, async () => {
          await register(phone);
          await register(phone, "ios");
          await assertRejects(
            () => register("short"),
            "push_token_invalid",
            "a token too short",
          );
          await assertRejects(
            () => register(phone, "web"),
            "push_platform_invalid",
            "a platform the app is not on",
          );
          for (
            const sql of [
              "select * from public.user_push_devices",
              `insert into public.user_push_devices (token, user_id, platform)
             values ('${"q".repeat(140)}', '${member}', 'android')`,
              "delete from public.user_push_devices",
            ]
          ) {
            await assertRejects(
              () => db.query(sql),
              "permission denied",
              "direct table access",
            );
          }
        });
        assertEquals(
          await stored(),
          [{ user_id: member, platform: "ios" }],
          "registered once",
        );

        // The next account on the same phone takes the address over, and
        // the one before cannot take it away again by forgetting.
        await asRole(db, "authenticated", other, () => register(phone).then());
        await asRole(db, "authenticated", member, () => forget(phone).then());
        assertEquals(
          await stored(),
          [{ user_id: other, platform: "android" }],
          "moved to the next account",
        );

        // Ten phones at most, the ones registered last.
        await asRole(db, "authenticated", other, async () => {
          for (let n = 0; n < 11; n++) {
            await register(String(n).padStart(2, "0").repeat(40));
          }
        });
        assertEquals((await stored()).length, 10, "ten phones at most");
        assertEquals(
          await rowCount(
            db,
            "select 1 from public.user_push_devices where token = $1",
            [phone],
          ),
          0,
          "the oldest phone is dropped",
        );

        // A member who is leaving can still be forgotten.
        const last = "10".repeat(40);
        await db.query(
          "update public.users set deletion_requested_at = now() where id = $1",
          [other],
        );
        await asRole(db, "authenticated", other, async () => {
          await assertRejects(
            () => register(phone),
            "active_account_required",
            "registration while leaving",
          );
          await forget(last);
        });
        assertEquals(
          await rowCount(
            db,
            "select 1 from public.user_push_devices where token = $1",
            [last],
          ),
          0,
          "forgotten while leaving",
        );

        // Removing the account removes its phones.
        await db.query("delete from auth.users where id = $1", [other]);
        assertEquals((await stored()).length, 0, "gone with the account");
      },
    );

    await t.step(
      "the server decides the update and maintenance gate; the 1.0 apps still read the table, no client changes it",
      async () => {
        const gate = async (platform: string, version: string | null) =>
          (await db.query<{ gate: { state: string; notice: string | null } }>(
            "select public.soolgyul_get_app_gate($1, $2) as gate",
            [platform, version],
          )).rows[0].gate;
        const set = (minimum: string, notice: string | null) =>
          db.query(
            `update public.app_gates
               set minimum_version = $1, maintenance_message = $2
             where platform = 'ios'`,
            [minimum, notice],
          );
        for (const role of ["anon", "authenticated"] as const) {
          await asRole(
            db,
            role,
            role === "anon" ? null : ids.activeUser,
            async () => {
              assertEquals(
                await rowCount(db, "select * from public.app_gates"),
                3,
                `${role} reads the table`,
              );
              await assertRejects(
                () =>
                  db.query(
                    "update public.app_gates set minimum_version = '9.0.0'",
                  ),
                "permission denied",
                `${role} changes the table`,
              );
              assertEquals(
                await gate("ios", "1.2.0"),
                { state: "open", notice: null },
                `${role} asks`,
              );
            },
          );
        }

        // Versions compare as numbers; a build number is ignored, and one
        // that cannot be read is never too old.
        await set("1.10.0", null);
        const states: Array<[string | null, string]> = [
          ["1.9.0", "update_required"],
          ["1.10.0", "open"],
          ["1.10.0+45", "open"],
          ["1.9.9+45", "update_required"],
          ["2.0.0", "open"],
          ["unknown", "open"],
          [null, "open"],
        ];
        for (const [version, state] of states) {
          assertEquals(
            (await gate("ios", version)).state,
            state,
            `ios ${version}`,
          );
        }
        assertEquals(
          (await gate("android", "0.0.1")).state,
          "open",
          "another platform",
        );

        // A pause comes before an update, and an empty notice is no pause.
        await set("9.0.0", "  오후 3시까지 점검해요. ");
        assertEquals(
          await gate("ios", "1.0.0"),
          { state: "maintenance", notice: "오후 3시까지 점검해요." },
          "paused",
        );
        await set("0.0.0", "  ");
        assertEquals((await gate("ios", "1.0.0")).state, "open", "blank");
        await set("0.0.0", null);

        await assertRejects(
          () => gate("desktop", "1.0.0"),
          "app_platform_invalid",
          "a platform the app is not on",
        );
        await assertRejects(
          () =>
            db.query(
              "update public.app_gates set minimum_version = 'latest'",
            ),
          "app_gates_minimum_version_check",
          "a minimum that is not a version",
        );
      },
    );

    await t.step(
      "readers get the published posts with their photos' addresses, not the tables",
      async () => {
        await db.exec(`
          update public.editorial_article_media_assets set sort_order = 1
          where article_id = '${ids.publishedArticle}';
          insert into public.editorial_article_media_assets
            (article_id, storage_bucket, storage_object_path, sort_order)
          values
            ('${ids.publishedArticle}', 'flutter-assets', 'assets/images/login/login_hero.png', 0);
          update public.alcohol_categories set interest_key = 'wine'
          where id = '${ids.category}';
          insert into public.editorial_article_interests (article_id, interest_key)
          values ('${ids.publishedArticle}', 'wine'), ('${ids.draftArticle}', 'wine');
        `);
        for (const role of ["anon", "authenticated"] as const) {
          await asRole(
            db,
            role,
            role === "anon" ? null : ids.activeUser,
            async () => {
              if (role === "anon") {
                for (
                  const table of [
                    "editorial_articles",
                    "editorial_article_media_assets",
                    "editorial_article_interests",
                  ]
                ) {
                  await assertRejects(
                    () => db.query(`select * from public.${table}`),
                    "permission denied",
                    `a visitor reading ${table}`,
                  );
                }
              }
              const { rows } = await db.query<
                {
                  posts: {
                    id: string;
                    body: string;
                    photos: {
                      url: string | null;
                      asset_path: string | null;
                    }[];
                    interest_keys: string[];
                  }[];
                }
              >("select public.soolgyul_get_published_posts() as posts");
              const posts = rows[0].posts;
              assertEquals(
                posts.map((post) => post.id),
                [ids.publishedArticle],
                `${role}: only the published post`,
              );
              assertEquals(
                posts[0].photos.map(({ url, asset_path }) => ({
                  url,
                  asset_path,
                })),
                [
                  {
                    url: null,
                    asset_path: "assets/images/login/login_hero.png",
                  },
                  {
                    url:
                      "/storage/v1/object/public/soolgyul-editorial/articles/published/cover.webp",
                    asset_path: null,
                  },
                ],
                `${role}: photos in order`,
              );
              assertEquals(posts[0].interest_keys, ["wine"], `${role} keys`);
            },
          );
        }
        await db.exec(`
          delete from public.editorial_article_media_assets
          where storage_bucket = 'flutter-assets';
          update public.editorial_article_media_assets set sort_order = 0;
          delete from public.editorial_article_interests;
        `);
      },
    );

    await t.step(
      "owners read their records only through functions",
      async () => {
        await insertRecord(db, {
          id: "f0000000-0000-4000-8000-000000000001",
          userId: ids.activeUser,
          anonymousSessionId: null,
          idempotencyKey: "key-active",
        });
        await insertRecord(db, {
          id: "f0000000-0000-4000-8000-000000000002",
          userId: ids.scheduledUser,
          anonymousSessionId: null,
          idempotencyKey: "key-scheduled",
        });
        await asRole(db, "authenticated", ids.activeUser, async () => {
          // The app reads these through functions, never as tables.
          for (
            const table of [
              "drink_records",
              "drink_record_answers",
              "taste_cards",
              "user_saved_drinks",
              "users",
              "user_consents",
              "user_drink_interests",
              "support_inquiries",
            ]
          ) {
            await assertRejects(
              () => db.query(`select * from public.${table}`),
              "permission denied",
              `owner reading ${table} directly`,
            );
          }
          const probe = (id: string) =>
            db.query<{ active: boolean }>(
              "select public.soolgyul_account_active($1) as active",
              [id],
            ).then((result) => result.rows[0].active);
          assertEquals(
            await probe(ids.activeUser),
            true,
            "asking about oneself",
          );
          assertEquals(await probe(ids.editor), false, "asking about another");
          await assertRejects(
            () =>
              db.query(
                `insert into public.drink_records (user_id, questionnaire_version,
                 alcohol_item_id)
               values ($1, $2, $3)`,
                [ids.activeUser, ids.questionnaire, ids.item],
              ),
            "permission denied",
            "owner insert",
          );
        });
        await asRole(db, "authenticated", ids.scheduledUser, async () => {
          assertEquals(
            (await db.query<{ active: boolean }>(
              "select public.soolgyul_account_active($1) as active",
              [ids.scheduledUser],
            )).rows[0].active,
            false,
            "a leaving account is not active",
          );
        });
        await asRole(db, "anon", null, async () => {
          await assertRejects(
            () => db.query("select id from public.drink_records"),
            "permission denied",
            "anon records",
          );
          await assertRejects(
            () =>
              db.query("select public.soolgyul_account_active($1)", [
                ids.activeUser,
              ]),
            "permission denied",
            "anon account probe",
          );
        });
        // The server has no member of its own and asks about any account.
        assertEquals(
          (await db.query<{ active: boolean }>(
            "select public.soolgyul_account_active($1) as active",
            [ids.activeUser],
          )).rows[0].active,
          true,
          "the server asking about a member",
        );
      },
    );

    await t.step(
      "the catalog is reached through the search, not read as tables",
      async () => {
        for (const role of ["anon", "authenticated"] as const) {
          await asRole(
            db,
            role,
            role === "anon" ? null : ids.activeUser,
            async () => {
              for (
                const sql of [
                  "select * from public.producers",
                  "select * from public.alcohol_categories",
                  "select * from public.alcohol_items",
                  "select * from public.catalog_media_assets",
                  "select * from public.soolgyul_search_alcohol_catalog('테스트', 5, 0)",
                ]
              ) {
                await assertRejects(
                  () => db.query(sql),
                  "permission denied",
                  `${role}: ${sql}`,
                );
              }
              const found = await db.query<{ result: { drinks: unknown[] } }>(
                "select public.soolgyul_search_catalog('테스트') as result",
              );
              assertEquals(
                found.rows[0].result.drinks.length,
                1,
                `${role} searching`,
              );
            },
          );
        }
      },
    );

    await t.step(
      "no client lists the post pictures' files",
      async () => {
        const listed = () =>
          rowCount(
            db,
            "select name from storage.objects where bucket_id = 'soolgyul-editorial'",
          );
        for (const user of [null, ids.activeUser, ids.editor, ids.admin]) {
          await asRole(
            db,
            user === null ? "anon" : "authenticated",
            user,
            async () => {
              assertEquals(await listed(), 0, `${user} listing`);
            },
          );
        }
      },
    );

    await t.step(
      "signed-in clients read published posts only through the function and write none",
      async () => {
        const changed = (sql: string) => affectedRows(db, sql);
        for (const user of [ids.activeUser, ids.editor, ids.admin]) {
          await asRole(db, "authenticated", user, async () => {
            const posts = await db.query<{ posts: { id: string }[] }>(
              "select public.soolgyul_get_published_posts() as posts",
            );
            assertEquals(
              posts.rows[0].posts.map((post) => post.id),
              [ids.publishedArticle],
              `${user} reads published posts`,
            );
            for (
              const table of [
                "editorial_articles",
                "editorial_article_media_assets",
                "editorial_article_interests",
              ]
            ) {
              await assertRejects(
                () => db.query(`select 1 from public.${table}`),
                "permission denied",
                `${user} reading ${table}`,
              );
            }
            for (
              const sql of [
                `update public.editorial_articles set body = body where id = '${ids.draftArticle}' returning id`,
                `update public.editorial_article_media_assets set sort_order = 0 returning id`,
                `delete from public.editorial_article_interests returning article_id`,
              ]
            ) {
              await assertRejects(
                () => changed(sql),
                "permission denied",
                `${user}: ${sql}`,
              );
            }
            assertEquals(
              await changed(
                "delete from storage.objects where bucket_id = 'soolgyul-editorial' returning id",
              ),
              0,
              `${user} deleting post files`,
            );
            await assertRejects(
              () =>
                db.query(
                  "insert into storage.objects (bucket_id, name) values ('soolgyul-editorial', 'x.jpg')",
                ),
              "row-level security",
              `${user} uploading a post file`,
            );
          });
        }
      },
    );

    await t.step(
      "an anonymous card and a signed-in retry may share a client key",
      async () => {
        await insertRecord(db, {
          id: "f0000000-0000-4000-8000-000000000003",
          userId: null,
          anonymousSessionId: "session-shared",
          idempotencyKey: "shared-key",
        });
        await insertRecord(db, {
          id: "f0000000-0000-4000-8000-000000000004",
          userId: ids.activeUser,
          anonymousSessionId: null,
          idempotencyKey: "shared-key",
        });
      },
    );

    await t.step(
      "an anonymous session starts at most ten generations per day",
      async () => {
        const digest = "1".repeat(64);
        await insertAttempt(db, {
          ref: "limit-old",
          digest,
          createdAt: "2026-01-01T00:00:00Z",
        });
        for (let index = 0; index < 10; index += 1) {
          await insertAttempt(db, { ref: `limit-${index}`, digest });
        }
        await assertRejects(
          () => insertAttempt(db, { ref: "limit-overflow", digest }),
          "anonymous_generation_limit_reached",
          "eleventh attempt",
        );
        await insertAttempt(db, { ref: "limit-other", digest: "2".repeat(64) });
      },
    );

    await t.step(
      "one address starts at most five generations per day, whatever the session",
      async () => {
        const address = "c".repeat(64);
        const session = (index: number) => index.toString(16).padStart(64, "9");
        for (let index = 0; index < 5; index += 1) {
          await insertAttempt(db, {
            ref: `address-${index}`,
            digest: session(index),
            address,
          });
        }
        await assertRejects(
          () =>
            insertAttempt(db, {
              ref: "address-overflow",
              digest: session(5),
              address,
            }),
          "anonymous_generation_limit_reached",
          "sixth attempt from one address",
        );
        await insertAttempt(db, {
          ref: "address-other",
          digest: session(6),
          address: "d".repeat(64),
        });
      },
    );

    await t.step(
      "a refused visitor is told when the binding limit lets the next card through",
      async () => {
        const base = Math.floor(Date.now() / 1000) * 1000;
        const ago = (seconds: number) =>
          new Date(base - seconds * 1000).toISOString();
        const dayAfter = (seconds: number) =>
          new Date(base - seconds * 1000 + 86_400_000).toISOString()
            .replace(".000Z", "Z");
        const session = "ab".repeat(32);
        const address = "e".repeat(64);
        // The session's ten, the oldest twenty hours ago.
        for (let index = 0; index < 10; index += 1) {
          await insertAttempt(db, {
            ref: `retry-session-${index}`,
            digest: session,
            createdAt: ago(72_000 - index * 60),
          });
        }
        // The address's five from other sessions, the oldest two hours ago.
        for (let index = 0; index < 5; index += 1) {
          await insertAttempt(db, {
            ref: `retry-address-${index}`,
            digest: "ad" + index.toString(16).padStart(62, "0"),
            address,
            createdAt: ago(7_200 - index * 60),
          });
        }
        const refusal = async (digest: string, from: string) => {
          try {
            await insertAttempt(db, {
              ref: `retry-${digest.slice(0, 4)}-${from.slice(0, 4)}`,
              digest,
              address: from,
            });
          } catch (error) {
            const refused = error as { message?: string; detail?: string };
            assertEquals(refused.message, "anonymous_generation_limit_reached");
            return refused.detail;
          }
          throw new Error("expected the limit");
        };
        // Both limits hit: the address's, the later, binds.
        assertEquals(await refusal(session, address), dayAfter(7_200));
        // Only the session's.
        assertEquals(await refusal(session, "f".repeat(64)), dayAfter(72_000));
        // Only the address's.
        assertEquals(await refusal("ac".repeat(32), address), dayAfter(7_200));
      },
    );

    await t.step(
      "visitors together are not capped: only each session and address is",
      async () => {
        await db.query(
          `insert into public.taste_card_generation_attempts
             (attempt_ref, idempotency_key, anonymous_session_digest,
              request_digest)
           select 'crowd-' || n, gen_random_uuid(),
                  'cd' || lpad(to_hex(n), 62, '0'), repeat('a', 64)
           from generate_series(1, 1000) as n`,
        );
        await insertAttempt(db, { ref: "crowd-next", digest: "ce".repeat(32) });
      },
    );

    await t.step(
      "expired unclaimed anonymous data is purged in batches",
      async () => {
        const expiredRecord = "f0000000-0000-4000-8000-000000000011";
        const expiredCard = "f0000000-0000-4000-8000-000000000012";
        const expiredSnapshot = "f0000000-0000-4000-8000-000000000013";
        const recentRecord = "f0000000-0000-4000-8000-000000000014";
        const convertedRecord = "f0000000-0000-4000-8000-000000000015";
        const digest = "3".repeat(64);
        await insertRecord(db, {
          id: expiredRecord,
          userId: null,
          anonymousSessionId: "session-expired",
          idempotencyKey: "expired",
          createdAt: "2026-01-01T00:00:00Z",
        });
        await db.query(
          `insert into public.taste_cards
           (id, drink_record_id, lifecycle, snapshot_id, snapshot_ref,
            canonical_schema_version, semantic_snapshot, rendered_snapshot, snapshot_created_at)
         values ($1, $2, 'final', $3, 'snapshot-expired', 'v1', '{}', '{}', now())`,
          [expiredCard, expiredRecord, expiredSnapshot],
        );
        await insertAttempt(db, {
          ref: "purge-expired",
          digest,
          createdAt: "2026-01-01T00:00:00Z",
          final: {
            recordId: expiredRecord,
            cardId: expiredCard,
            snapshotId: expiredSnapshot,
          },
        });
        await insertRecord(db, {
          id: recentRecord,
          userId: null,
          anonymousSessionId: "session-recent",
          idempotencyKey: "recent",
        });
        await insertAttempt(db, {
          ref: "purge-recent",
          digest: "4".repeat(64),
        });
        await insertRecord(db, {
          id: convertedRecord,
          userId: ids.activeUser,
          anonymousSessionId: null,
          idempotencyKey: "converted",
          createdAt: "2026-01-01T00:00:00Z",
        });
        await insertAttempt(db, {
          ref: "purge-converted",
          digest: "5".repeat(64),
          createdAt: "2026-01-01T00:00:00Z",
        });

        const purged = await db.query<{ purged: number }>(
          "select public.soolgyul_purge_expired_anonymous_taste_cards() as purged",
        );
        assertEquals(purged.rows[0].purged, 1, "purged records");
        const remaining = await db.query<{ id: string }>(
          `select id from public.drink_records where id in ($1, $2, $3) order by id`,
          [expiredRecord, recentRecord, convertedRecord],
        );
        assertEquals(
          remaining.rows.map((row) => row.id),
          [recentRecord, convertedRecord],
          "remaining records",
        );
        assertEquals(
          await rowCount(
            db,
            `select id from public.drink_record_answers where drink_record_id = '${expiredRecord}'`,
          ),
          0,
          "expired answers",
        );
        assertEquals(
          await rowCount(
            db,
            `select id from public.taste_cards where id = '${expiredCard}'`,
          ),
          0,
          "expired card",
        );
        const attempts = await db.query<{ attempt_ref: string }>(
          `select attempt_ref from public.taste_card_generation_attempts
         where attempt_ref like 'purge-%' order by attempt_ref`,
        );
        assertEquals(
          attempts.rows.map((row) => row.attempt_ref),
          ["purge-recent"],
          "remaining attempts",
        );
        const job = await db.query<{ schedule: string; command: string }>(
          "select schedule, command from cron.job where jobname = 'soolgyul-anonymous-retention'",
        );
        assertEquals(
          job.rows,
          [{
            schedule: "20 * * * *",
            command:
              "select public.soolgyul_purge_expired_anonymous_taste_cards();",
          }],
          "retention job",
        );

        // One run takes batch after batch until the expired ones run out.
        for (let index = 0; index < 3; index += 1) {
          await insertRecord(db, {
            id: `f0000000-0000-4000-8000-00000000002${index}`,
            userId: null,
            anonymousSessionId: `session-batch-${index}`,
            idempotencyKey: `batch-${index}`,
            createdAt: "2026-01-01T00:00:00Z",
          });
        }
        const batched = await db.query<{ purged: number }>(
          "select public.soolgyul_purge_expired_anonymous_taste_cards(1) as purged",
        );
        assertEquals(batched.rows[0].purged, 3, "purged in batches of one");
      },
    );

    await t.step(
      "a member's generation attempt goes after thirty days too",
      async () => {
        const attempt = (ref: string, age: string) =>
          db.query(
            `insert into public.taste_card_generation_attempts
               (attempt_ref, idempotency_key, owner_user_id, request_digest, created_at)
             values ($1, gen_random_uuid(), $2, repeat('a', 64), now() - $3::interval)`,
            [ref, ids.activeUser, age],
          );
        await attempt("member-old", "31 days");
        await attempt("member-recent", "29 days");
        const job = await db.query<{ schedule: string; command: string }>(
          "select schedule, command from cron.job where jobname = 'soolgyul-generation-attempt-retention'",
        );
        assertEquals(job.rows[0]?.schedule, "20 19 * * *", "daily job");
        await db.exec(job.rows[0].command);
        const left = await db.query<{ attempt_ref: string }>(
          `select attempt_ref from public.taste_card_generation_attempts
           where attempt_ref like 'member-%' order by attempt_ref`,
        );
        assertEquals(
          left.rows.map((row) => row.attempt_ref),
          ["member-recent"],
          "only the recent attempt is left",
        );
      },
    );
  } finally {
    await db.close();
  }
});
