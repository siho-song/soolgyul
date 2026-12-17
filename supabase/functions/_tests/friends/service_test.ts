// 친구 as its endpoint answers it, over a store held in memory.
import { same as equal } from "../helpers/assert.ts";
import type { AcceptAnswer, FriendStore } from "../../_shared/friends/store.ts";
import { NO_CATALOG, QUIET_STORE } from "./fakes.ts";
import { handleFriendsRequest } from "../../friends/index.ts";

const ME = "a0000000-0000-4000-8000-000000000001";
const FRIEND = "a0000000-0000-4000-8000-000000000002";
const TOKEN = "t".repeat(64);

/** A store with one friend and one invitation; what was asked of it is kept in `asked`. */
function storeOf(accept: AcceptAnswer = { status: "not_found" }) {
  const asked: Record<string, unknown[]> = {};
  const note = (name: string, ...args: unknown[]) => {
    (asked[name] ??= []).push(args);
  };
  const store: FriendStore = {
    ...QUIET_STORE,
    of: () => Promise.resolve([{ id: FRIEND, name: "지수" }]),
    inviteFor: (userId) => (note("inviteFor", userId),
      Promise.resolve({
        token: TOKEN,
        expires_at: "2026-12-21T00:00:00Z",
      })),
    inviter: (token) =>
      Promise.resolve(
        token === TOKEN ? { id: ME, name: "시호" } : null,
      ),
    accept: (...args) => (note("accept", ...args), Promise.resolve(accept)),
    end: (userId, other) => (note("end", userId, other), Promise.resolve()),
  };
  return { store, asked };
}

/** Calls the endpoint as [userId] (null: nobody signed in) and reads its answer. */
async function call(
  store: FriendStore,
  userId: string | null,
  route: string,
  body?: unknown,
  active = true,
) {
  const response = await handleFriendsRequest(
    new Request(`https://x.test/functions/v1/friends${route}`, {
      method: body === undefined ? "GET" : "POST",
      headers: { "Content-Type": "application/json" },
      body: body === undefined ? undefined : JSON.stringify(body),
    }),
    { ...NO_CATALOG, store, active: () => Promise.resolve(active) },
    () => Promise.resolve(userId ? { user_id: userId } : null),
  );
  // deno-lint-ignore no-explicit-any
  return { status: response.status, body: await response.json() as any };
}

Deno.test("friends: a member reads their friends and their own invitation", async () => {
  const { store, asked } = storeOf();
  equal((await call(store, ME, "", {})).body, {
    friends: [{ id: FRIEND, name: "지수" }],
  });
  const invite = await call(store, ME, "/invite", {});
  equal(invite.body.token, TOKEN);
  equal(asked.inviteFor, [[ME]]);
});

Deno.test("friends: only a signed-in, active member is answered", async () => {
  const { store } = storeOf();
  equal((await call(store, null, "", {})).status, 401);
  const inactive = await call(store, ME, "", {}, false);
  equal(inactive.status, 403);
  equal(inactive.body.error_code, "active_account_required");
  equal((await call(store, ME, "/nowhere", {})).status, 404);
});

Deno.test("friends: an invitation link shows who invites, to anyone who holds it", async () => {
  const { store } = storeOf();
  equal((await call(store, null, `/invite?token=${TOKEN}`)).body, {
    open: true,
    name: "시호",
  });
  equal((await call(store, null, "/invite?token=gone")).body, {
    open: false,
    name: null,
  });
  equal((await call(store, null, "/invite")).body.open, false);
});

Deno.test("friends: an invitation is taken by its token, and the two are friends at once", async () => {
  const made: AcceptAnswer = {
    status: "friends",
    friend: { id: FRIEND, name: "지수" },
  };
  const { store, asked } = storeOf(made);
  equal((await call(store, ME, "/accept", { token: TOKEN })).body, made);
  equal(asked.accept, [[ME, TOKEN]]);
  for (
    const body of [{}, { code: "482913" }, { token: "" }]
  ) {
    const refused = await call(store, ME, "/accept", body);
    equal(refused.status, 400);
    equal(refused.body.error_code, "friend_invitation_invalid");
  }
  equal(asked.accept.length, 1);
});

Deno.test("friends: a friendship is ended; never one's own or a malformed id", async () => {
  const { store, asked } = storeOf();
  equal((await call(store, ME, "/remove", { user_id: FRIEND })).body, {
    ok: true,
  });
  equal(asked.end, [[ME, FRIEND]]);
  equal((await call(store, ME, "/remove", { user_id: ME })).status, 400);
  equal((await call(store, ME, "/remove", { user_id: "x" })).status, 400);
});
