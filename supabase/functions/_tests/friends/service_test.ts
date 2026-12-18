// 친구 as its endpoint answers it, over a store held in memory.
import { same as equal } from "../helpers/assert.ts";
import type {
  AcceptAnswer,
  FriendStore,
  RequestAnswer,
  SearchStanding,
} from "../../_shared/friends/store.ts";
import type { FcmNotice } from "../../_shared/push/fcm.ts";
import { NO_CATALOG, QUIET_STORE } from "./fakes.ts";
import { handleFriendsRequest } from "../../friends/index.ts";

const ME = "a0000000-0000-4000-8000-000000000001";
const FRIEND = "a0000000-0000-4000-8000-000000000002";
const NOTICE = "d0000000-0000-4000-8000-000000000001";

type World = {
  standing?: SearchStanding;
  request?: RequestAnswer;
  accept?: AcceptAnswer;
};

/** A store with one friend; what was asked of it is kept in `asked`. */
function storeOf({ standing, request, accept }: World = {}) {
  const asked: Record<string, unknown[]> = {};
  const note = (name: string, ...args: unknown[]) => {
    (asked[name] ??= []).push(args);
  };
  const store: FriendStore = {
    ...QUIET_STORE,
    of: () => Promise.resolve([{ id: FRIEND, name: "지수" }]),
    search: (...args) => (
      note("search", ...args),
        Promise.resolve(
          args[1] === "지수"
            ? { id: FRIEND, name: "지수", status: standing ?? "none" }
            : null,
        )
    ),
    request: (...args) => (
      note("request", ...args),
        Promise.resolve(request ?? { status: "not_found" })
    ),
    requestsOf: () =>
      Promise.resolve([
        { id: FRIEND, name: "지수", requested_at: "2027-02-21T01:00:00Z" },
      ]),
    acceptRequest: (...args) => (
      note("acceptRequest", ...args),
        Promise.resolve(accept ?? { status: "not_found" })
    ),
    declineRequest: (...args) => (
      note("declineRequest", ...args), Promise.resolve()
    ),
    cancelRequest: (...args) => (
      note("cancelRequest", ...args), Promise.resolve()
    ),
    addNotice: (...args) => (
      note("addNotice", ...args), Promise.resolve({ id: NOTICE })
    ),
    photos: () => Promise.resolve(new Map([[FRIEND, "https://p.test/f.jpg"]])),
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
  notices: Array<[string, FcmNotice]> = [],
) {
  const response = await handleFriendsRequest(
    new Request(`https://x.test/functions/v1/friends${route}`, {
      method: body === undefined ? "GET" : "POST",
      headers: { "Content-Type": "application/json" },
      body: body === undefined ? undefined : JSON.stringify(body),
    }),
    {
      ...NO_CATALOG,
      store,
      active: () => Promise.resolve(active),
      notify: (to, notice) => {
        notices.push([to, notice]);
        return Promise.resolve();
      },
    },
    () => Promise.resolve(userId ? { user_id: userId } : null),
  );
  // deno-lint-ignore no-explicit-any
  return { status: response.status, body: await response.json() as any };
}

Deno.test("friends: a member reads their friends", async () => {
  const { store } = storeOf();
  equal((await call(store, ME, "", {})).body, {
    friends: [{ id: FRIEND, name: "지수", photo_url: "https://p.test/f.jpg" }],
  });
});

Deno.test("friends: only a signed-in, active member is answered", async () => {
  const { store } = storeOf();
  equal((await call(store, null, "", {})).status, 401);
  equal((await call(store, null, "/search?nickname=지수")).status, 401);
  equal((await call(store, null, "/requests")).status, 401);
  const inactive = await call(store, ME, "", {}, false);
  equal(inactive.status, 403);
  equal(inactive.body.error_code, "active_account_required");
  equal((await call(store, ME, "/nowhere", {})).status, 404);
  // The invitation routes are gone.
  for (const route of ["/invite", "/invite/read", "/accept"]) {
    equal((await call(store, ME, route, {})).status, 404);
  }
});

Deno.test("friends: a nickname search answers the person with how they stand, or nobody", async () => {
  for (
    const standing of [
      "self",
      "friends",
      "requested",
      "incoming",
      "none",
    ] as const
  ) {
    const { store } = storeOf({ standing });
    equal((await call(store, ME, "/search?nickname=지수")).body, {
      person: {
        id: FRIEND,
        name: "지수",
        photo_url: "https://p.test/f.jpg",
        status: standing,
      },
    });
  }
  const { store, asked } = storeOf();
  // Outer spaces are trimmed before the store looks; it matches whole nicknames only.
  equal(
    (await call(store, ME, "/search?nickname=%20지수%20")).body.person.id,
    FRIEND,
  );
  equal(asked.search[0], [ME, "지수"]);
  equal((await call(store, ME, "/search?nickname=지")).body, {});
  equal((await call(store, ME, "/search?nickname=")).body, {});
  equal((await call(store, ME, "/search")).body, {});
  equal(asked.search.length, 2);
  // Search is a read: POST is refused.
  equal((await call(store, ME, "/search", {})).status, 405);
});

Deno.test("friends: asking tells the one asked, and asking again tells nobody again", async () => {
  const notices: Array<[string, FcmNotice]> = [];
  const made = storeOf({ request: { status: "requested", by: "시호" } });
  equal(
    (await call(made.store, ME, "/request", { user_id: FRIEND }, true, notices))
      .body,
    { status: "requested" },
  );
  equal(made.asked.request, [[ME, FRIEND]]);
  equal(made.asked.addNotice, [[FRIEND, "friend_request", ME]]);
  equal(notices, [[FRIEND, {
    title: "술결",
    body: "시호님이 친구 요청을 보냈어요",
    data: {
      open: "notices",
      kind: "friend_request",
      friend_id: ME,
      notice_id: NOTICE,
    },
  }]]);
  const again = storeOf({ request: { status: "requested" } });
  equal(
    (await call(
      again.store,
      ME,
      "/request",
      { user_id: FRIEND },
      true,
      notices,
    ))
      .body,
    { status: "requested" },
  );
  equal(notices.length, 1);
  // Asking again writes no second inbox row either.
  equal(again.asked.addNotice, undefined);
});

Deno.test("friends: asking someone who had asked first makes friends at once and tells them so", async () => {
  const notices: Array<[string, FcmNotice]> = [];
  const { store } = storeOf({
    request: {
      status: "friends",
      friend: { id: FRIEND, name: "지수" },
      by: "시호",
    },
  });
  equal(
    (await call(store, ME, "/request", { user_id: FRIEND }, true, notices))
      .body,
    { status: "friends" },
  );
  equal(notices, [[FRIEND, {
    title: "술결",
    body: "시호님과 친구가 되었어요",
    data: {
      open: "notices",
      kind: "friend_made",
      friend_id: ME,
      notice_id: NOTICE,
    },
  }]]);
});

Deno.test("friends: asking answers already, self and not_found without a notice", async () => {
  const notices: Array<[string, FcmNotice]> = [];
  for (
    const request of [
      { status: "already", friend: { id: FRIEND, name: "지수" } },
      { status: "not_found" },
    ] as RequestAnswer[]
  ) {
    const { store } = storeOf({ request });
    equal(
      (await call(store, ME, "/request", { user_id: FRIEND }, true, notices))
        .body,
      { status: request.status },
    );
  }
  const { store, asked } = storeOf();
  // One's own id is refused before the store is asked.
  equal((await call(store, ME, "/request", { user_id: ME })).status, 400);
  equal((await call(store, ME, "/request", { user_id: "x" })).status, 400);
  equal((await call(store, ME, "/request", {})).status, 400);
  equal(asked.request, undefined);
  equal(notices, []);
});

Deno.test("friends: the member reads the requests made to them", async () => {
  const { store } = storeOf();
  equal((await call(store, ME, "/requests")).body, {
    incoming: [{
      id: FRIEND,
      name: "지수",
      requested_at: "2027-02-21T01:00:00Z",
      photo_url: "https://p.test/f.jpg",
    }],
  });
});

Deno.test("friends: accepting makes friends and tells the one who asked; declining and cancelling tell nobody", async () => {
  const notices: Array<[string, FcmNotice]> = [];
  const { store, asked } = storeOf({
    accept: {
      status: "friends",
      friend: { id: FRIEND, name: "지수" },
      by: "시호",
    },
  });
  equal(
    (await call(
      store,
      ME,
      "/request/accept",
      { user_id: FRIEND },
      true,
      notices,
    ))
      .body,
    { status: "friends", friend: { id: FRIEND, name: "지수" } },
  );
  equal(asked.acceptRequest, [[ME, FRIEND]]);
  equal(asked.addNotice, [[FRIEND, "friend_made", ME]]);
  equal(notices, [[FRIEND, {
    title: "술결",
    body: "시호님과 친구가 되었어요",
    data: {
      open: "notices",
      kind: "friend_made",
      friend_id: ME,
      notice_id: NOTICE,
    },
  }]]);
  equal(
    (await call(
      store,
      ME,
      "/request/decline",
      { user_id: FRIEND },
      true,
      notices,
    ))
      .body,
    { ok: true },
  );
  equal(asked.declineRequest, [[ME, FRIEND]]);
  equal(
    (await call(
      store,
      ME,
      "/request/cancel",
      { user_id: FRIEND },
      true,
      notices,
    ))
      .body,
    { ok: true },
  );
  equal(asked.cancelRequest, [[ME, FRIEND]]);
  equal(notices.length, 1);
  const none = storeOf();
  equal(
    (await call(none.store, ME, "/request/accept", { user_id: FRIEND })).body,
    { status: "not_found" },
  );
  equal(
    (await call(store, ME, "/request/accept", { user_id: ME })).status,
    400,
  );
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
