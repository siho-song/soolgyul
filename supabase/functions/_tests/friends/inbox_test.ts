// 알림함: notices are kept besides the push (also with no phone), read, counted and paged.
import { same as equal } from "../helpers/assert.ts";
import type { FriendStore, NoticeRow } from "../../_shared/friends/store.ts";
import { requestFriend } from "../../_shared/friends/service.ts";
import { NOTICE_PAGE, tell } from "../../_shared/friends/inbox.ts";
import { friendsMade } from "../../_shared/friends/notices.ts";
import { handleFriendsRequest } from "../../friends/index.ts";
import { NO_CATALOG, QUIET_STORE } from "./fakes.ts";

const ME = "a0000000-0000-4000-8000-000000000001";
const FRIEND = "a0000000-0000-4000-8000-000000000002";

const row = (n: number, extra: Partial<NoticeRow> = {}): NoticeRow => ({
  id: `b0000000-0000-4000-8000-${String(n).padStart(12, "0")}`,
  kind: "friend_made",
  created_at: `2027-02-22T00:00:${String(60 - n).padStart(2, "0")}Z`.replace(
    ":60Z",
    ":59Z",
  ),
  read: false,
  actor_id: FRIEND,
  actor_name: "지수",
  request_state: null,
  ...extra,
});

function setup(rows: NoticeRow[], unread = rows.length) {
  const log: string[] = [];
  const asked: unknown[][] = [];
  const store: FriendStore = {
    ...QUIET_STORE,
    of: () => Promise.resolve([]),
    end: () => Promise.resolve(),
    photos: () => Promise.resolve(new Map([[FRIEND, "https://p.test/f.jpg"]])),
    notices: (...args) => (
      asked.push(args),
        Promise.resolve({
          items: rows.filter((r) => !args[1] || r.created_at < args[1])
            .slice(0, args[2]),
          unread,
        })
    ),
    unreadNotices: () => Promise.resolve(unread),
    readNotices: () => (log.push("read"), Promise.resolve()),
  };
  return { store, log, asked };
}

async function call(
  store: FriendStore,
  route: string,
  post = false,
  body = "{}",
) {
  const response = await handleFriendsRequest(
    new Request(`https://x.test/functions/v1/friends${route}`, {
      method: post ? "POST" : "GET",
      headers: { "Content-Type": "application/json" },
      body: post ? body : undefined,
    }),
    {
      ...NO_CATALOG,
      store,
      active: () => Promise.resolve(true),
    },
    () => Promise.resolve({ user_id: ME }),
  );
  // deno-lint-ignore no-explicit-any
  return { status: response.status, body: await response.json() as any };
}

Deno.test("inbox: the row is kept even when the push has nowhere to go or fails", async () => {
  const kept: unknown[][] = [];
  const store = {
    ...QUIET_STORE,
    request: () => Promise.resolve({ status: "requested", by: "시호" }),
    addNotice: (...args: unknown[]) => (kept.push(args), Promise.resolve()),
  } as unknown as FriendStore;
  // No phone: the notifier sends nothing.
  await requestFriend(store, ME, { user_id: FRIEND }, () => Promise.resolve());
  // A failing push never fails the request.
  await requestFriend(
    store,
    ME,
    { user_id: FRIEND },
    () => Promise.reject(new Error("fcm down")),
  );
  equal(kept.length, 2);
  equal(kept[0], [FRIEND, "friend_request", ME]);
});

Deno.test("inbox: a failing row write never fails what the member did, and the push still goes", async () => {
  const sent: string[] = [];
  const store = {
    ...QUIET_STORE,
    addNotice: () => Promise.reject(new Error("db down")),
  } as unknown as FriendStore;
  await tell(store, (to) => (sent.push(to), Promise.resolve()), FRIEND, {
    kind: "friend_made",
    actorId: ME,
    push: () => friendsMade("시호", ME),
  });
  equal(sent, [FRIEND]);
});

Deno.test("inbox: a page is newest first with actor, photo and request state", async () => {
  const { store } = setup([
    row(1, { kind: "friend_request", request_state: "pending" }),
    row(2),
    row(3, { read: true }),
  ]);
  const { body } = await call(store, "/notices");
  equal(body.unread, 3);
  equal(body.has_more, false);
  equal(body.notices.map((n: { kind: string }) => n.kind), [
    "friend_request",
    "friend_made",
    "friend_made",
  ]);
  equal(body.notices[0].actor, {
    id: FRIEND,
    name: "지수",
    photo_url: "https://p.test/f.jpg",
  });
  equal(body.notices[0].request_state, "pending");
  equal(body.notices[2].read, true);
  equal("request_state" in body.notices[2], false);
});

Deno.test("inbox: 30 a page, the rest after the last one's time", async () => {
  const rows = Array.from({ length: 31 }, (_, i) => row(i + 1));
  const { store, asked } = setup(rows);
  const first = (await call(store, "/notices")).body;
  equal(first.notices.length, NOTICE_PAGE);
  equal(first.has_more, true);
  equal(asked[0], [ME, null, NOTICE_PAGE + 1]);
  const last = first.notices[NOTICE_PAGE - 1].created_at;
  const next = (await call(store, `/notices?before=${last}`)).body;
  equal(next.notices.length, 1);
  equal(next.has_more, false);
  equal(asked[1][1], last);
  equal((await call(store, "/notices?before=yesterday")).status, 400);
});

Deno.test("inbox: the unread count alone, and marking everything read", async () => {
  const { store, log } = setup([], 4);
  equal((await call(store, "/notices/unread")).body, { unread: 4 });
  equal((await call(store, "/notices/read", true)).body, { ok: true });
  equal(log, ["read"]);
  // Reads are GET, the mark is POST.
  equal((await call(store, "/notices/read")).status, 405);
  equal((await call(store, "/notices/unread", true)).status, 405);
});

Deno.test("inbox: deletes one notice of the member, and needs which", async () => {
  const deleted: unknown[][] = [];
  const store: FriendStore = {
    ...setup([]).store,
    deleteNotice: (...args) => (deleted.push(args), Promise.resolve()),
  };
  const id = row(1).id;
  const done = await call(
    store,
    "/notices/delete",
    true,
    JSON.stringify({ id }),
  );
  equal(done.status, 200);
  equal(deleted, [[ME, id]]);
  const bad = await call(store, "/notices/delete", true);
  equal(bad.status, 400);
  equal(bad.body.error_code, "notice_invalid");
  equal(deleted.length, 1);
});
