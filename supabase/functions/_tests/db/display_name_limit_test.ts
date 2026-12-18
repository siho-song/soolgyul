import type { PGlite } from "npm:@electric-sql/pglite@0.3.14";
import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { asUser, failsWith } from "../helpers/db_session.ts";
import { same } from "../helpers/assert.ts";

// A nickname changes once in 30 days; the sign-up name does not count.

const A = "a0000000-0000-4000-8000-000000000e01";

async function setUp(): Promise<PGlite> {
  const db = await createSupabaseLikeDatabase();
  await db.exec(`
    insert into auth.users (id, email, raw_app_meta_data, last_sign_in_at)
      values ('${A}', 'a@example.test', '{"provider":"kakao"}', now());
    update public.users set display_name = 'Alpha' where id = '${A}';
  `);
  return db;
}

// deno-lint-ignore no-explicit-any
const rename = (db: PGlite, name: string): Promise<any> =>
  asUser(db, A, async () =>
    (await db.query<{ a: unknown }>(
      "select public.soolgyul_update_my_display_name($1) as a",
      [name],
    )).rows[0].a);

// deno-lint-ignore no-explicit-any
const preferences = (db: PGlite): Promise<any> =>
  asUser(db, A, async () =>
    (await db.query<{ a: unknown }>(
      "select public.soolgyul_get_my_profile_preferences() as a",
    )).rows[0].a);

const changedAt = async (db: PGlite) =>
  (await db.query<{ at: string | null }>(
    "select display_name_changed_at as at from public.users where id = $1",
    [A],
  )).rows[0].at;

const soonAfter = async (
  db: PGlite,
  answer: { display_name_changeable_at: string },
) => {
  const days =
    (new Date(answer.display_name_changeable_at).getTime() - Date.now()) /
    86_400_000;
  same(days > 29.9 && days <= 30, true);
  same(await changedAt(db) !== null, true);
};

Deno.test("nickname limit: the first change is allowed and says when the next is; a second within 30 days is refused", async () => {
  const db = await setUp();
  same(await changedAt(db), null);
  const first = await rename(db, "Alpha2");
  same(first.display_name, "Alpha2");
  await soonAfter(db, first);
  await failsWith(() => rename(db, "Alpha3"), "display_name_change_too_soon");
  same((await preferences(db)).display_name, "Alpha2");
});

Deno.test("nickname limit: allowed again after 30 days", async () => {
  const db = await setUp();
  await rename(db, "Alpha2");
  await db.exec(
    `update public.users set display_name_changed_at = now() - interval '30 days 1 minute' where id = '${A}'`,
  );
  same((await rename(db, "Alpha3")).display_name, "Alpha3");
  await failsWith(() => rename(db, "Alpha4"), "display_name_change_too_soon");
});

Deno.test("nickname limit: the same name again changes nothing and uses no time", async () => {
  const db = await setUp();
  // The sign-up name, kept: no stamp, no changeable_at.
  same(await rename(db, "Alpha"), { display_name: "Alpha" });
  same(await changedAt(db), null);
  // After a change, repeating the new name keeps the stamp as it was.
  await rename(db, "Alpha2");
  const stamp = await changedAt(db);
  const again = await rename(db, "Alpha2");
  same(again.display_name, "Alpha2");
  same(typeof again.display_name_changeable_at, "string");
  same(await changedAt(db), stamp);
  // Another case is a change, so it is refused within the 30 days.
  await failsWith(() => rename(db, "alpha2"), "display_name_change_too_soon");
});

Deno.test("nickname limit: the sign-up name does not count, and a refused or taken name uses nothing", async () => {
  const db = await setUp();
  await db.exec(`
    insert into auth.users (id, email, raw_app_meta_data, last_sign_in_at)
      values ('a0000000-0000-4000-8000-000000000e02', 'b@example.test', '{"provider":"kakao"}', now());
    update public.users set display_name = 'Taken' where id = 'a0000000-0000-4000-8000-000000000e02';
  `);
  await failsWith(() => rename(db, "taken"), "display_name_taken");
  await failsWith(() => rename(db, "x"), "display_name_invalid");
  same(await changedAt(db), null);
  same((await rename(db, "Alpha2")).display_name, "Alpha2");
});

Deno.test("nickname limit: preferences carry changeable_at only while it is in the future", async () => {
  const db = await setUp();
  same("display_name_changeable_at" in await preferences(db), false);
  await rename(db, "Alpha2");
  const now = await preferences(db);
  same(now.display_name, "Alpha2");
  same(typeof now.display_name_changeable_at, "string");
  await db.exec(
    `update public.users set display_name_changed_at = now() - interval '31 days' where id = '${A}'`,
  );
  same("display_name_changeable_at" in await preferences(db), false);
});
