import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { asRole } from "../helpers/db_session.ts";

// Notices and FAQ answers: the site reads only what is published, an editor
// writes drafts only, an admin publishes and deletes.

const EDITOR = "a0000000-0000-4000-8000-000000000041";
const ADMIN = "a0000000-0000-4000-8000-000000000042";
const ACTIVE_MEMBER = "a0000000-0000-4000-8000-000000000043";

async function refused(work: () => Promise<unknown>) {
  try {
    await work();
  } catch {
    return true;
  }
  return false;
}

async function setUp() {
  const db = await createSupabaseLikeDatabase();
  await db.exec(`
    insert into auth.users (id, email, raw_app_meta_data, last_sign_in_at) values
      ('${EDITOR}', 'editor@admin.soolgyul.com', '{"provider":"email","soolgyul_staff":"true"}', now()),
      ('${ADMIN}', 'admin@admin.soolgyul.com', '{"provider":"email","soolgyul_staff":"true"}', now()),
      ('${ACTIVE_MEMBER}', 'member@example.test', '{"provider":"google"}', now());
    insert into public.admin_user_roles (user_id, role) values
      ('${EDITOR}', 'editor'), ('${ADMIN}', 'admin');
  `);
  return db;
}

Deno.test("the site reads the published FAQ answers in order", async () => {
  const db = await setUp();
  try {
    await db.exec(`
    insert into public.site_posts (kind, title, status) values
      ('notice', '초안 공지', 'draft'),
      ('notice', '내린 공지', 'withdrawn'),
      ('notice', '새 공지', 'published');
  `);
    await asRole(db, "anon", null, async () => {
      const { rows } = await db.query<{ kind: string; title: string }>(
        "select kind, title from public.site_posts order by kind, sort_order",
      );
      const titles = rows.map((row) => `${row.kind}:${row.title}`);
      const expected = [
        "faq:기록을 수정하거나 삭제할 수 있나요?",
        "faq:찾는 술이 없거나 술 정보가 틀려요.",
        "faq:다른 방법으로 로그인했더니 기록이 없어요.",
        "faq:계정을 삭제했는데 다시 쓰고 싶어요.",
        "notice:새 공지",
      ];
      if (JSON.stringify(titles) !== JSON.stringify(expected)) {
        throw new Error(`anon reads only published rows, got ${titles}`);
      }
      // The answer names the 7 days a deleted account can come back in.
      const answer = await db.query<{ body: string }>(
        "select body from public.site_posts where title = '계정을 삭제했는데 다시 쓰고 싶어요.'",
      );
      if (
        answer.rows[0]?.body !==
          "삭제를 요청한 뒤 7일 안에 다시 로그인하면 그대로 복구돼요."
      ) {
        throw new Error(`the restore answer reads ${answer.rows[0]?.body}`);
      }
      // The answer about changing a record names the tab the records are on.
      const where = await db.query<{ body: string }>(
        "select body from public.site_posts where title = '기록을 수정하거나 삭제할 수 있나요?'",
      );
      if (!where.rows[0]?.body.startsWith("기록 탭에서 ")) {
        throw new Error(`the record answer reads ${where.rows[0]?.body}`);
      }
      if (
        await refused(() =>
          db.exec(
            "insert into public.site_posts (kind, title) values ('notice', 'x')",
          )
        ) === false
      ) {
        throw new Error("anon cannot write");
      }
    });
  } finally {
    await db.close();
  }
});

Deno.test("an editor writes drafts, an admin publishes and deletes", async () => {
  const db = await setUp();
  try {
    const save = (id: string | null, title: string, status: string) =>
      db.query<{ id: string }>(
        "select public.soolgyul_admin_save_site_post($1, 'notice', $2, '본문', 0, $3) as id",
        [id, title, status],
      );
    const remove = (id: string) =>
      db.query("select public.soolgyul_admin_delete_site_post($1)", [id]);
    const listed = async () =>
      (await db.query<{ posts: Array<{ id: string; title: string }> }>(
        "select public.soolgyul_admin_list_site_posts() as posts",
      )).rows[0].posts;
    let id = "";
    await asRole(db, "authenticated", EDITOR, async () => {
      id = (await save(null, "점검 안내", "draft")).rows[0].id;
      if (!(await listed()).some((post) => post.id === id)) {
        throw new Error("an editor lists drafts");
      }
      if (await refused(() => save(id, "점검 안내", "published")) === false) {
        throw new Error("an editor cannot publish");
      }
      if (await refused(() => remove(id)) === false) {
        throw new Error("an editor cannot delete");
      }
    });
    const count = async () =>
      (await db.query<{ n: number }>(
        "select count(*)::int as n from public.site_posts where id = $1",
        [id],
      )).rows[0].n;
    if (await count() !== 1) throw new Error("the draft is still there");

    await asRole(db, "authenticated", ADMIN, async () => {
      await save(id, "점검 안내", "published");
    });
    const { rows } = await db.query<{ published_at: string | null }>(
      "select published_at from public.site_posts where id = $1",
      [id],
    );
    if (rows[0].published_at === null) {
      throw new Error("publishing stamps the time");
    }

    await asRole(db, "authenticated", EDITOR, async () => {
      if (await refused(() => save(id, "바꿈", "draft")) === false) {
        throw new Error("an editor cannot change a published notice");
      }
    });
    await asRole(db, "authenticated", ACTIVE_MEMBER, async () => {
      if (await refused(() => listed()) === false) {
        throw new Error("a member does not list the posts");
      }
      if (
        await refused(() => db.query("select * from public.site_posts")) ===
          false
      ) {
        throw new Error("a member does not read the table");
      }
    });
    await asRole(db, "authenticated", ADMIN, async () => {
      await remove(id);
    });
    if (await count() !== 0) throw new Error("an admin deletes");
  } finally {
    await db.close();
  }
});
