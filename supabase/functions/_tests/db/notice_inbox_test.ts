import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { same } from "../helpers/assert.ts";

// The inbox in the database: one row per notice, request state, unread, paging, cleanup.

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

// deno-lint-ignore no-explicit-any
type Page = { items: any[]; unread: number };
async function inbox(
  db: Awaited<ReturnType<typeof world>>,
  user: string,
  before: string | null = null,
  limit = 30,
) {
  const { rows } = await db.query<{ page: Page }>(
    "select public.soolgyul_notices_of($1, $2, $3) as page",
    [user, before, limit],
  );
  return rows[0].page;
}

Deno.test("inbox db: a request notice shows pending, and goes once accepted or declined", async () => {
  const db = await world();
  await db.query("select public.soolgyul_request_friend($1, $2)", [A, B]);
  await db.query(
    "select public.soolgyul_add_notice($1, 'friend_request', $2)",
    [B, A],
  );
  // A repeat writes no second row.
  await db.query(
    "select public.soolgyul_add_notice($1, 'friend_request', $2)",
    [B, A],
  );
  let page = await inbox(db, B);
  same(page.items.length, 1);
  same(page.items[0].request_state, "pending");
  same(page.items[0].actor_id, A);
  same(page.unread, 1);

  await db.query("select public.soolgyul_accept_friend_request($1, $2)", [
    B,
    A,
  ]);
  // Accepted, the request is answered: its notice goes.
  same((await inbox(db, B)).items.length, 0);
  same((await db.query("select 1 from public.user_notices")).rows.length, 0);
  await db.query("select public.soolgyul_end_friendship($1, $2)", [B, A]);
  // Asking again replaces the old row with one pending notice.
  await db.query("select public.soolgyul_request_friend($1, $2)", [A, B]);
  await db.query(
    "select public.soolgyul_add_notice($1, 'friend_request', $2)",
    [B, A],
  );
  page = await inbox(db, B);
  same(page.items.map((i) => i.request_state), ["pending"]);
  same((await db.query("select 1 from public.user_notices")).rows.length, 1);

  await db.query("select public.soolgyul_drop_friend_request($1, $2, false)", [
    B,
    A,
  ]);
  same((await db.query("select 1 from public.user_notices")).rows.length, 0);
  same((await inbox(db, B)).unread, 0);
});

Deno.test("inbox db: taking a request back removes the notice", async () => {
  const db = await world();
  await db.query("select public.soolgyul_request_friend($1, $2)", [A, B]);
  await db.query(
    "select public.soolgyul_add_notice($1, 'friend_request', $2)",
    [B, A],
  );
  await db.query("select public.soolgyul_drop_friend_request($1, $2, true)", [
    A,
    B,
  ]);
  same((await inbox(db, B)).items.length, 0);
});

Deno.test("inbox db: reading marks all read, the unread count follows, and paging is newest first", async () => {
  const db = await world();
  for (let i = 0; i < 5; i++) {
    await db.query(
      "insert into public.user_notices (user_id, kind, actor_id, created_at) values ($1, 'friend_made', $2, now() - $3::interval)",
      [A, i % 2 ? B : C, `${i} minutes`],
    );
  }
  same((await inbox(db, A)).unread, 5);
  same(
    (await db.query<{ n: number }>(
      "select public.soolgyul_notices_unread($1) as n",
      [A],
    )).rows[0].n,
    5,
  );
  const first = await inbox(db, A, null, 2);
  same(first.items.length, 2);
  const second = await inbox(db, A, first.items[1].created_at, 2);
  same(second.items.length, 2);
  same(first.items[1].created_at > second.items[0].created_at, true);
  await db.query("select public.soolgyul_notices_read($1)", [A]);
  const after = await inbox(db, A);
  same(after.unread, 0);
  same(after.items.every((i) => i.read), true);
  // Another member's inbox is untouched.
  await db.query(
    "insert into public.user_notices (user_id, kind, actor_id) values ($1, 'friend_made', $2)",
    [B, A],
  );
  await db.query("select public.soolgyul_notices_read($1)", [A]);
  same((await inbox(db, B)).unread, 1);
});

Deno.test("inbox db: deleting a member removes the rows to and from them; a left member's notice is hidden", async () => {
  const db = await world();
  await db.query(
    "insert into public.user_notices (user_id, kind, actor_id) values ($1, 'friend_made', $2), ($2, 'friend_made', $1), ($3, 'friend_made', $2)",
    [A, B, C],
  );
  await db.query(
    "update public.users set deletion_requested_at = now() where id = $1",
    [B],
  );
  same((await inbox(db, A)).items.length, 0);
  same((await inbox(db, C)).items.length, 0);
  await db.query("delete from public.users where id = $1", [B]);
  same((await db.query("select 1 from public.user_notices")).rows.length, 0);
});

Deno.test("inbox db: only a request or a new friend is a notice", async () => {
  const db = await world();
  let refused = false;
  try {
    await db.query(
      "insert into public.user_notices (user_id, kind, actor_id) values ($1, 'note_saved', $2)",
      [A, B],
    );
  } catch {
    refused = true;
  }
  same(refused, true);
});

Deno.test("inbox db: asking back or a share link also takes the request notice away", async () => {
  const db = await world();
  await db.query("select public.soolgyul_request_friend($1, $2)", [A, B]);
  await db.query(
    "select public.soolgyul_add_notice($1, 'friend_request', $2)",
    [B, A],
  );
  // B asks A back: they are friends at once.
  await db.query("select public.soolgyul_request_friend($1, $2)", [B, A]);
  same((await db.query("select 1 from public.user_notices")).rows.length, 0);

  await db.query("select public.soolgyul_request_friend($1, $2)", [C, A]);
  await db.query(
    "select public.soolgyul_add_notice($1, 'friend_request', $2)",
    [A, C],
  );
  await db.query("select public.soolgyul_befriend($1, $2)", [A, C]);
  same((await db.query("select 1 from public.user_notices")).rows.length, 0);
});

Deno.test("inbox db: a member deletes only their own notice", async () => {
  const db = await world();
  await db.query(
    "select public.soolgyul_add_notice($1, 'friend_made', $2)",
    [B, A],
  );
  const { rows } = await db.query<{ id: string }>(
    "select id from public.user_notices",
  );
  const id = rows[0].id;
  // Not A's notice: nothing goes.
  await db.query("select public.soolgyul_delete_notice($1, $2)", [A, id]);
  same((await inbox(db, B)).items.length, 1);
  await db.query("select public.soolgyul_delete_notice($1, $2)", [B, id]);
  same((await inbox(db, B)).items.length, 0);
});
