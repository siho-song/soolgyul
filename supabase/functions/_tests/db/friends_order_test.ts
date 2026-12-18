import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { same } from "../helpers/assert.ts";

// The friends list: newest friendship first.

const ME = "a0000000-0000-4000-8000-000000000091";
const OLD = "a0000000-0000-4000-8000-000000000092";
const NEW = "a0000000-0000-4000-8000-000000000093";

Deno.test("friends come newest friendship first, not by id", async () => {
  const db = await createSupabaseLikeDatabase();
  await db.exec(`
    insert into auth.users (id, email, raw_app_meta_data, last_sign_in_at) values
      ('${ME}', 'me@example.test', '{"provider":"kakao"}', now()),
      ('${OLD}', 'old@example.test', '{"provider":"kakao"}', now()),
      ('${NEW}', 'new@example.test', '{"provider":"kakao"}', now());
    insert into public.user_friends (user_low, user_high, created_at) values
      ('${ME}', '${OLD}', now() - interval '3 days'),
      ('${ME}', '${NEW}', now() - interval '1 day');
  `);
  const { rows } = await db.query<{ friends: { id: string }[] }>(
    "select public.soolgyul_friends_of($1) as friends",
    [ME],
  );
  // The newer friend has the larger id, so by id the order would be the other, so the order is the friendship's.
  same(rows[0].friends.map((friend) => friend.id), [NEW, OLD]);
});
