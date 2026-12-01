import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { rejects } from "../helpers/assert.ts";

// A phone signed in before the account's deletion was asked for elsewhere
// is refused on every call, so its screens do not read an empty account;
// a sign-in after the request (the restore) passes, as do guests.

const MEMBER = "a0000000-0000-4000-8000-000000000071";
const OTHER = "a0000000-0000-4000-8000-000000000072";

Deno.test("calls on a session from before the deletion request are refused", async () => {
  const db = await createSupabaseLikeDatabase();
  try {
    await db.exec(`
      insert into auth.users (id, email, raw_app_meta_data) values
        ('${MEMBER}', 'm@example.test', '{"provider":"kakao"}'),
        ('${OTHER}', 'o@example.test', '{"provider":"kakao"}');
      update public.users
        set deletion_requested_at = now() - interval '10 minutes'
        where id = '${MEMBER}';
    `);
    const epoch = (minutesAgo: number) =>
      Math.floor(Date.now() / 1000) - minutesAgo * 60;
    const check = async (
      claims: Record<string, unknown> | null,
      role = "authenticated",
    ) => {
      await db.exec(`set role ${role};`);
      await db.query("select set_config('request.jwt.claims', $1, false)", [
        claims === null ? "" : JSON.stringify(claims),
      ]);
      try {
        await db.query(
          "select public.soolgyul_refuse_sessions_before_deletion()",
        );
      } finally {
        await db.exec("reset role;");
        await db.query("select set_config('request.jwt.claims', '', false)");
      }
    };
    const member = (minutesAgo: number) => ({
      sub: MEMBER,
      role: "authenticated",
      iat: epoch(minutesAgo),
    });

    await rejects(
      () => check(member(30)),
      "account_deletion_requested",
      "signed in before the request",
    );
    // A new sign-in after the request: the restore asks with it.
    await check(member(1));
    // Another member, a guest, and a token without its time pass.
    await check({ sub: OTHER, role: "authenticated", iat: epoch(30) });
    await check({ role: "anon" }, "anon");
    await check(null, "anon");
    await check({ sub: MEMBER, role: "authenticated" });

    await db.exec(
      `update public.users set deletion_requested_at = null where id = '${MEMBER}'`,
    );
    // Once restored, the old session is the member's again.
    await check(member(30));
  } finally {
    await db.close();
  }
});
