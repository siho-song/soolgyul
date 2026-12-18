import { PGlite } from "npm:@electric-sql/pglite@0.3.14";
import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { asUser, failsWith, sortedJson } from "../helpers/db_session.ts";
import { same as sameValue } from "../helpers/assert.ts";

// jsonb orders keys its own way; compare with keys sorted.
const same = (got: unknown, wanted: unknown) =>
  sameValue(JSON.parse(sortedJson(got)), JSON.parse(sortedJson(wanted)));

// 친구 요청: found by the whole nickname, asked, accepted or declined; a
// nickname belongs to one member.

const A = "a0000000-0000-4000-8000-000000000a01";
const B = "a0000000-0000-4000-8000-000000000a02";
const C = "a0000000-0000-4000-8000-000000000a03";
const LEFT = "a0000000-0000-4000-8000-000000000a04";
const CATEGORY = "c0000000-0000-4000-8000-000000000a01";
const ITEM = "b0000000-0000-4000-8000-000000000a01";
const RECORD = "d0000000-0000-4000-8000-000000000a01";

async function setUp(): Promise<PGlite> {
  const db = await createSupabaseLikeDatabase();
  await db.exec(`
    insert into auth.users (id, email, raw_app_meta_data, last_sign_in_at) values
      ('${A}', 'a@example.test', '{"provider":"kakao"}', now()),
      ('${B}', 'b@example.test', '{"provider":"kakao"}', now()),
      ('${C}', 'c@example.test', '{"provider":"kakao"}', now()),
      ('${LEFT}', 'l@example.test', '{"provider":"kakao"}', now());
    update public.users set display_name = 'Alpha' where id = '${A}';
    update public.users set display_name = 'Beta' where id = '${B}';
    update public.users set display_name = 'Gamma' where id = '${C}';
    update public.users set display_name = 'Gone', deletion_requested_at = now() where id = '${LEFT}';
    insert into public.alcohol_categories (id, category_key, name_ko, sort_order)
      values ('${CATEGORY}', 'wine', '와인', 1);
    insert into public.alcohol_items (id, name_ko, alcohol_category_id, publish_status, published_at)
      values ('${ITEM}', '테스트 술', '${CATEGORY}', 'published', now());
    insert into public.drink_records (id, user_id, alcohol_item_id, questionnaire_version, is_public)
      values ('${RECORD}', '${B}', '${ITEM}', 'sensory-questionnaire-v2', true);
    insert into public.taste_cards (id, drink_record_id, snapshot_id, snapshot_ref, lifecycle,
        canonical_schema_version, semantic_snapshot, rendered_snapshot)
      values (gen_random_uuid(), '${RECORD}', gen_random_uuid(), repeat('a', 64), 'final', 'test', '{}'::jsonb, '{}'::jsonb);
  `);
  return db;
}

// deno-lint-ignore no-explicit-any
async function rpc(db: PGlite, name: string, ...args: unknown[]): Promise<any> {
  const marks = args.map((_, i) => `$${i + 1}`).join(", ");
  const { rows } = await db.query<{ answer: unknown }>(
    `select public.${name}(${marks}) as answer`,
    args,
  );
  return rows[0].answer;
}
const search = (db: PGlite, who: string, nickname: string) =>
  rpc(db, "soolgyul_friend_search", who, nickname);
const ask = (db: PGlite, who: string, target: string) =>
  rpc(db, "soolgyul_request_friend", who, target);

Deno.test("search: the whole nickname in any case with outer spaces, never part of one, never a member who is leaving", async () => {
  const db = await setUp();
  same(await search(db, A, " bETa "), { id: B, name: "Beta", status: "none" });
  same(await search(db, A, "Bet"), null);
  same(await search(db, A, "Betas"), null);
  same(await search(db, A, "b@example.test"), null);
  same(await search(db, A, "Gone"), null);
  same((await search(db, A, "alpha")).status, "self");
});

Deno.test("search: how the two stand — none, requested, incoming, friends", async () => {
  const db = await setUp();
  same(await ask(db, A, B), { status: "requested", by: "Alpha" });
  same((await search(db, A, "Beta")).status, "requested");
  same((await search(db, B, "Alpha")).status, "incoming");
  same(
    (await rpc(db, "soolgyul_accept_friend_request", B, A)).status,
    "friends",
  );
  same((await search(db, A, "Beta")).status, "friends");
  same((await search(db, B, "Alpha")).status, "friends");
});

Deno.test("request: asking twice tells once; the other asking first makes friends at once", async () => {
  const db = await setUp();
  same(await ask(db, A, B), { status: "requested", by: "Alpha" });
  // Asked again: still requested, nobody to tell.
  same(await ask(db, A, B), { status: "requested" });
  same(await rpc(db, "soolgyul_friend_requests_of", B), [{
    id: A,
    name: "Alpha",
    requested_at:
      (await rpc(db, "soolgyul_friend_requests_of", B))[0].requested_at,
  }]);
  // B asks A while A's request stands: friends now, the request is gone.
  same(await ask(db, B, A), {
    status: "friends",
    friend: { id: A, name: "Alpha" },
    by: "Beta",
  });
  same(await rpc(db, "soolgyul_friend_requests_of", B), []);
  same(await rpc(db, "soolgyul_friend_requests_of", A), []);
  same(
    (await rpc(db, "soolgyul_friends_of", A)).map((f: { id: string }) => f.id),
    [B],
  );
  same((await ask(db, A, B)).status, "already");
  same((await ask(db, A, A)).status, "self");
  same((await ask(db, A, LEFT)).status, "not_found");
});

Deno.test("request: the newest first; accept, decline and cancel; ending a friendship clears requests", async () => {
  const db = await setUp();
  await ask(db, A, C);
  await ask(db, B, C);
  // Two asks in one millisecond tie; A's is set a minute older so the order is sure.
  await db.query(
    "update public.user_friend_requests set created_at = created_at - interval '1 minute' where requester_id = $1",
    [A],
  );
  same(
    (await rpc(db, "soolgyul_friend_requests_of", C)).map((r: { id: string }) =>
      r.id
    ),
    [B, A],
  );
  // Accept: friends, and the answer carries the name for the notice.
  same(await rpc(db, "soolgyul_accept_friend_request", C, A), {
    status: "friends",
    friend: { id: A, name: "Alpha" },
    by: "Gamma",
  });
  same(
    (await rpc(db, "soolgyul_accept_friend_request", C, A)).status,
    "already",
  );
  same(
    (await rpc(db, "soolgyul_accept_friend_request", C, LEFT)).status,
    "not_found",
  );
  // Decline: the request goes and nobody becomes a friend.
  await rpc(db, "soolgyul_drop_friend_request", C, B, false);
  same(await rpc(db, "soolgyul_friend_requests_of", C), []);
  same(
    (await rpc(db, "soolgyul_accept_friend_request", C, B)).status,
    "not_found",
  );
  // Cancel: the asker takes back their own.
  await ask(db, B, C);
  await rpc(db, "soolgyul_drop_friend_request", B, C, true);
  same(await rpc(db, "soolgyul_friend_requests_of", C), []);
  // A request made after the friendship ended is not cleared by an earlier end.
  await ask(db, B, A);
  await rpc(db, "soolgyul_end_friendship", B, A);
  same(await rpc(db, "soolgyul_friend_requests_of", A), []);
  // Ending an old friendship clears a request that stands.
  await ask(db, A, C); // already friends: no request is made
  same(await rpc(db, "soolgyul_friend_requests_of", C), []);
  await rpc(db, "soolgyul_end_friendship", C, A);
  await ask(db, A, C);
  await rpc(db, "soolgyul_end_friendship", A, C);
  same(await rpc(db, "soolgyul_friend_requests_of", C), []);
});

Deno.test("nicknames: one member each, ignoring case and spaces; sign-up and renaming refuse a taken one", async () => {
  const db = await setUp();
  const rename = (name: string) =>
    asUser(
      db,
      C,
      () =>
        db.query("select public.soolgyul_update_my_display_name($1)", [name]),
    );
  await failsWith(() => rename("alpha"), "display_name_taken");
  await rename("Gamma2");
  await rename("Gamma2"); // keeping one's own
  const available = (name: string) =>
    asUser(db, C, async () =>
      (await db.query<{ ok: boolean }>(
        "select public.soolgyul_display_name_available($1) as ok",
        [name],
      )).rows[0].ok);
  same(await available("ALPHA "), false);
  same(await available("gamma2"), true);
  same(await available("Delta"), true);
  // Sign-up: a member who has no name yet.
  const NEW = "a0000000-0000-4000-8000-000000000a05";
  await db.exec(
    `insert into auth.users (id, email, raw_app_meta_data, last_sign_in_at)
    values ('${NEW}', 'n@example.test', '{"provider":"kakao"}', now())`,
  );
  await failsWith(
    () =>
      asUser(db, NEW, () =>
        db.query(
          `select public.soolgyul_complete_my_profile(
             gen_random_uuid(), 'BETA', date '1990-03-21', true, 'soolgyul-terms-v1',
             'soolgyul-privacy-v1', 'soolgyul-marketing-v1', true, true, false)`,
        )),
    "display_name_taken",
  );
  await asUser(db, NEW, () =>
    db.query(
      `select public.soolgyul_complete_my_profile(
         gen_random_uuid(), 'Epsilon', date '1990-03-21', true, 'soolgyul-terms-v1',
         'soolgyul-privacy-v1', 'soolgyul-marketing-v1', true, true, false)`,
    ));
  // A purged account frees its nickname.
  await db.exec(
    `update public.users set purged_at = now() where id = '${LEFT}'`,
  );
  await db.exec(
    `update public.users set display_name = 'Gone' where id = '${NEW}'`,
  );
});
