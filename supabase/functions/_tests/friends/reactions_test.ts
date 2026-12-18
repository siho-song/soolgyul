// Light reactions on a friend's note, the real answer of the revisit question,
// marking one notice read, over a store in memory.
import { same as equal } from "../helpers/assert.ts";
import type { FriendStore, ShareRow } from "../../_shared/friends/store.ts";
import type { RawReaction } from "../../_shared/friends/reactions.ts";
import { bottleShare } from "../../_shared/friends/shares.ts";
import { revisitOf } from "../../_shared/friends/revisit.ts";
import type { FcmNotice } from "../../_shared/push/fcm.ts";
import { handleFriendsRequest } from "../../friends/index.ts";
import { NO_CATALOG, QUIET_STORE } from "./fakes.ts";

const ME = "a0000000-0000-4000-8000-000000000001";
const FRIEND = "a0000000-0000-4000-8000-000000000002";
const STRANGER = "a0000000-0000-4000-8000-000000000003";
const NOTE = "e0000000-0000-4000-8000-000000000001";
const OWN_NOTE = "e0000000-0000-4000-8000-000000000002";
const HIDDEN_NOTE = "e0000000-0000-4000-8000-000000000003";
const NOTICE = "d0000000-0000-4000-8000-000000000001";
const KINDS = ["cheers", "yummy", "tried", "drink_together"];

/** Who set which kind on [NOTE], as the database keeps it; only [NOTE] can be seen by ME (a friend's shown note). */
function reactionStore() {
  const said = new Set<string>(["a:cheers", `${FRIEND}:cheers`]);
  const countOf = (viewer: string): RawReaction[] =>
    KINDS.flatMap((kind) => {
      const users = [...said].filter((key) => key.endsWith(`:${kind}`));
      return users.length
        ? [{
          kind,
          count: users.length,
          mine: said.has(`${viewer}:${kind}`),
        }]
        : [];
    });
  const store: FriendStore = {
    ...QUIET_STORE,
    of: () => Promise.resolve([{ id: FRIEND, name: "도윤" }]),
    end: () => Promise.resolve(),
    toggleReaction: (userId, recordId, kind) => {
      // Not a friend's shown note: the member's own, a hidden one, any other.
      if (recordId !== NOTE) return Promise.resolve(null);
      const key = `${userId}:${kind}`;
      if (!said.delete(key)) said.add(key);
      return Promise.resolve(countOf(userId));
    },
    reactions: (userId, ids) =>
      Promise.resolve(
        new Map(ids.includes(NOTE) ? [[NOTE, countOf(userId)]] : []),
      ),
  };
  return store;
}

async function call(
  store: FriendStore,
  route: string,
  body: unknown,
  notices: Array<[string, FcmNotice]> = [],
) {
  const response = await handleFriendsRequest(
    new Request(`https://x.test/functions/v1/friends${route}`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(body),
    }),
    {
      ...NO_CATALOG,
      store,
      active: () => Promise.resolve(true),
      notify: (to, notice) => (notices.push([to, notice]), Promise.resolve()),
    },
    () => Promise.resolve({ user_id: ME }),
  );
  // deno-lint-ignore no-explicit-any
  return { status: response.status, body: await response.json() as any };
}

Deno.test("reactions: a tap sets a kind, the same tap clears it, and all four come in order", async () => {
  const store = reactionStore();
  const notices: Array<[string, FcmNotice]> = [];
  const first = await call(store, "/feed/react", {
    record_id: NOTE,
    kind: "yummy",
  }, notices);
  equal(first.status, 200);
  equal(first.body, {
    reactions: [
      { kind: "cheers", count: 2, mine: false },
      { kind: "yummy", count: 1, mine: true },
      { kind: "tried", count: 0, mine: false },
      { kind: "drink_together", count: 0, mine: false },
    ],
  });
  // Several kinds by one member; each counts once.
  const second = await call(store, "/feed/react", {
    record_id: NOTE,
    kind: "cheers",
  });
  equal(second.body.reactions[0], { kind: "cheers", count: 3, mine: true });
  equal(second.body.reactions[1], { kind: "yummy", count: 1, mine: true });
  // The same tap again clears only that kind.
  const cleared = await call(store, "/feed/react", {
    record_id: NOTE,
    kind: "yummy",
  });
  equal(cleared.body.reactions[1], { kind: "yummy", count: 0, mine: false });
  equal(cleared.body.reactions[0], { kind: "cheers", count: 3, mine: true });
  equal(cleared.body.reactions.map((r: { kind: string }) => r.kind), KINDS);
  // Reactions tell nobody.
  equal(notices, []);
});

Deno.test("reactions: only a friend who can see the note reacts; a wrong kind or id is refused", async () => {
  const store = reactionStore();
  // Their own note, a hidden one, or a stranger's: the same answer as 찜.
  for (const record_id of [OWN_NOTE, HIDDEN_NOTE]) {
    const refused = await call(store, "/feed/react", {
      record_id,
      kind: "cheers",
    });
    equal(refused.status, 404);
    equal(refused.body.error_code, "note_not_found");
  }
  equal(
    (await call(store, "/feed/react", { record_id: NOTE, kind: "wow" })).status,
    400,
  );
  equal(
    (await call(store, "/feed/react", { record_id: "x", kind: "cheers" }))
      .status,
    400,
  );
  equal((await call(store, "/feed/react", { record_id: NOTE })).status, 400);
});

Deno.test("reactions: a share shows them to the sender's friends and the sender, never to the public", async () => {
  const row: ShareRow = {
    sender_id: FRIEND,
    sender_name: "도윤",
    drink_id: "b0000000-0000-4000-8000-000000000001",
    message: null,
    record_id: NOTE,
    note: null,
  };
  const drink = { id: row.drink_id, name: "술", name_en: null } as never;
  const partsFor = (friends: string[]) => ({
    ...NO_CATALOG,
    store: {
      ...reactionStore(),
      of: () => Promise.resolve(friends.map((id) => ({ id, name: null }))),
      shareOf: () => Promise.resolve(row),
      drinks: () => Promise.resolve([drink]),
    } as FriendStore,
  });
  const friend = await bottleShare(partsFor([FRIEND]), "t", ME);
  equal(friend.reactions?.length, 4);
  equal(friend.reactions?.[0], { kind: "cheers", count: 2, mine: false });
  equal("reactions" in await bottleShare(partsFor([]), "t", STRANGER), false);
  equal("reactions" in await bottleShare(partsFor([FRIEND]), "t"), false);
  equal(
    (await bottleShare(partsFor([]), "t", FRIEND)).reactions?.length,
    4,
  );
});

Deno.test("revisit: the label is the questionnaire's own option text", () => {
  equal(revisitOf("want_again"), {
    revisit: "want_again",
    revisit_label: "꼭 다시 마시고 싶어요",
  });
  equal(revisitOf("would_accept_again").revisit_label, "무난하게 괜찮았어요");
  equal(
    revisitOf("do_not_want_again").revisit_label,
    "아니요, 다른 술을 마셔볼래요",
  );
  // Skipped or unknown says nothing.
  equal(revisitOf("unknown"), { revisit: null, revisit_label: null });
  equal(revisitOf(undefined), { revisit: null, revisit_label: null });
});

Deno.test("marking a notice read takes one id or none", async () => {
  const read: Array<string | undefined> = [];
  const store: FriendStore = {
    ...QUIET_STORE,
    of: () => Promise.resolve([]),
    end: () => Promise.resolve(),
    readNotices: (_user, id) => (read.push(id), Promise.resolve()),
  };
  equal((await call(store, "/notices/read", { id: NOTICE })).body, {
    ok: true,
  });
  equal((await call(store, "/notices/read", {})).body, { ok: true });
  equal(read, [NOTICE, undefined]);
  equal((await call(store, "/notices/read", { id: "nope" })).status, 400);
});
