// 한 병 공유 as the endpoint answers it, over a store held in memory.
import { same as equal } from "../helpers/assert.ts";
import type {
  AcceptAnswer,
  FriendStore,
  ShareRow,
  ShareTarget,
} from "../../_shared/friends/store.ts";
import type { FcmNotice } from "../../_shared/push/fcm.ts";
import { NO_CATALOG, QUIET_STORE } from "./fakes.ts";
import { handleFriendsRequest } from "../../friends/index.ts";

const ME = "a0000000-0000-4000-8000-000000000001";
const NOTICE = "d0000000-0000-4000-8000-000000000001";
const SENDER = "a0000000-0000-4000-8000-000000000002";
const DRINK = "b0000000-0000-4000-8000-000000000001";
const RECORD = "c0000000-0000-4000-8000-000000000001";
const TOKEN = "0123456789abcdef";

const BOTTLE = {
  id: DRINK,
  name: "라프로익 10년",
  name_en: null,
  category: "whisky",
  category_key: "whisky",
  style_key: null,
  style_label: "싱글 몰트",
  abv: null,
  country_code: null,
  region: null,
  photo_url: null,
  // deno-lint-ignore no-explicit-any
} as any;

const ROW: ShareRow = {
  sender_id: SENDER,
  sender_name: "시호",
  drink_id: DRINK,
  message: "이거 마셔 봐",
  record_id: RECORD,
  note: "연기가 부드러웠어요",
};

function storeOf(
  accept: AcceptAnswer,
  row: ShareRow | null = ROW,
  friendIds: string[] = [],
) {
  const asked: Record<string, unknown[]> = {};
  const note = (name: string, ...args: unknown[]) => {
    (asked[name] ??= []).push(args);
  };
  const store: FriendStore = {
    ...QUIET_STORE,
    of: () => Promise.resolve(friendIds.map((id) => ({ id, name: null }))),
    end: () => Promise.resolve(),
    addNotice: (...args) => (
      note("addNotice", ...args), Promise.resolve({ id: NOTICE })
    ),
    drinks: (ids) => Promise.resolve(ids.includes(DRINK) ? [BOTTLE] : []),
    photos: () => Promise.resolve(new Map([[SENDER, "https://p.test/s.jpg"]])),
    recordsById: (ids) =>
      Promise.resolve(
        !ids.length ? [] : [{
          record_id: RECORD,
          drink_id: DRINK,
          recorded_at: "2026-12-01T00:00:00Z",
          reading: {
            answers: { revisit: "want_again", gauges: [] },
            bottle: { category: "whisky", style_key: null, grapes: [] },
            // deno-lint-ignore no-explicit-any
          } as any,
        }],
      ),
    createShare: (userId: string, target: ShareTarget) => (
      note("createShare", userId, target),
        Promise.resolve(target.recordId === "gone" ? null : { token: TOKEN })
    ),
    ownRecordLine: (_user, id) =>
      Promise.resolve(id === RECORD ? { drink_id: DRINK, note: null } : null),
    shareOf: (token) => Promise.resolve(token === TOKEN ? row : null),
    acceptShare: (...args) => (
      note("acceptShare", ...args), Promise.resolve(accept)
    ),
  };
  return { store, asked };
}

async function call(
  store: FriendStore,
  userId: string | null,
  route: string,
  body?: unknown,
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
      active: () => Promise.resolve(true),
      notify: (userId, notice) => {
        notices.push([userId, notice]);
        return Promise.resolve();
      },
    },
    () => Promise.resolve(userId ? { user_id: userId } : null),
  );
  // deno-lint-ignore no-explicit-any
  return { status: response.status, body: await response.json() as any };
}

Deno.test("shares: a member makes a link to a bottle or to their own record, with a short line", async () => {
  const { store, asked } = storeOf({ status: "not_found" });
  equal((await call(store, ME, "/share", { drink_id: DRINK })).body, {
    token: TOKEN,
  });
  equal(
    (await call(store, ME, "/share", {
      record_id: RECORD,
      message: " 이거 마셔 봐 ",
    })).status,
    200,
  );
  equal(asked.createShare, [
    [ME, { drinkId: DRINK, recordId: null, message: null, tone: null }],
    [ME, {
      drinkId: null,
      recordId: RECORD,
      message: "이거 마셔 봐",
      tone: null,
    }],
  ]);
});

Deno.test("shares: nothing to share, a long line or a bottle that is not there is refused", async () => {
  const { store } = storeOf({ status: "not_found" });
  for (
    const body of [
      {},
      { drink_id: "x" },
      { drink_id: DRINK, message: "가".repeat(301) },
      { drink_id: DRINK, message: 5 },
    ]
  ) {
    const refused = await call(store, ME, "/share", body);
    equal(refused.status, 400, JSON.stringify(body));
    equal(refused.body.error_code, "share_invalid");
  }
  equal(
    (await call(store, ME, "/share", {
      drink_id: DRINK,
      message: "가".repeat(300),
    }))
      .status,
    200,
  );
  const gone = await call(store, ME, "/share", {
    drink_id: DRINK,
    record_id: "gone",
  });
  equal(gone.status, 400);
});

Deno.test("shares: the link shows the sender, the bottle, the line and the sender's note, to anyone", async () => {
  const { store } = storeOf({ status: "not_found" });
  const shown = await call(store, null, `/share?token=${TOKEN}`);
  equal(shown.status, 200);
  equal(shown.body.open, true);
  equal(shown.body.sender, { name: "시호", photo_url: "https://p.test/s.jpg" });
  equal(shown.body.drink.id, DRINK);
  equal(shown.body.message, "이거 마셔 봐");
  equal(shown.body.note, "연기가 부드러웠어요");
  equal(shown.body.revisit, "want_again");
  equal(shown.body.revisit_label, "꼭 다시 마시고 싶어요");
  // Reactions are for the sender's friends, not for the public read.
  equal("reactions" in shown.body, false);
  // The public read says nothing of how the bottle fits the reader.
  equal("badge" in shown.body, false);
  equal("fit_line" in shown.body, false);
  equal("friend_status" in shown.body, false);
  equal((await call(store, null, "/share?token=nope")).body, { open: false });
  equal((await call(store, null, "/share")).body, { open: false });
});

Deno.test("shares: a signed-in read, and the answer to opening a link, carry the viewer's fit", async () => {
  const { store } = storeOf({
    status: "already",
    friend: { id: SENDER, name: "시호" },
  });
  const read = (await call(store, ME, `/share?token=${TOKEN}`)).body;
  // No record of their own: nothing to compare with.
  equal(read.badge, "no_info");
  equal(read.fit_line, null);
  const taken = (await call(store, ME, "/share/accept", { token: TOKEN })).body;
  equal(taken.share.badge, "no_info");
  equal(taken.share.fit_line, null);
});

Deno.test("shares: a signed-in read says whether the viewer is friends with the sender, and never makes friends", async () => {
  const path = `/share?token=${TOKEN}`;
  const stranger = storeOf({ status: "not_found" });
  equal(
    (await call(stranger.store, ME, path)).body.friend_status,
    "not_friends",
  );
  const friend = storeOf({ status: "not_found" }, ROW, [SENDER]);
  const asFriend = (await call(friend.store, ME, path)).body;
  equal(asFriend.friend_status, "friends");
  equal(asFriend.sender.id, SENDER);
  const asSelf = (await call(friend.store, SENDER, path)).body;
  equal(asSelf.friend_status, "self");
  equal("id" in asSelf.sender, false);
  equal("id" in (await call(stranger.store, ME, path)).body.sender, false);
  equal(stranger.asked.acceptShare, undefined);
});

Deno.test("shares: a link of only a bottle shows no note", async () => {
  const { store } = storeOf(
    { status: "not_found" },
    { ...ROW, record_id: null, note: null, message: null },
  );
  const shown = (await call(store, null, `/share?token=${TOKEN}`)).body;
  equal(shown.note, null);
  equal(shown.revisit, null);
  equal(shown.revisit_label, null);
  equal(shown.message, null);
});

Deno.test("shares: opening a link makes friends at once, and the sender is told", async () => {
  const notices: Array<[string, FcmNotice]> = [];
  const { store, asked } = storeOf({
    status: "friends",
    friend: { id: SENDER, name: "시호" },
    by: "하린",
  });
  const taken = await call(
    store,
    ME,
    "/share/accept",
    { token: TOKEN },
    notices,
  );
  equal(taken.body.status, "friends");
  equal(taken.body.friend, { id: SENDER, name: "시호" });
  equal(taken.body.share.drink.id, DRINK);
  equal(asked.acceptShare, [[ME, TOKEN]]);
  equal(asked.addNotice, [[SENDER, "friend_made", ME]]);
  equal(notices, [[SENDER, {
    title: "술결",
    body: "하린님과 친구가 되었어요",
    data: {
      open: "notices",
      kind: "friend_made",
      friend_id: ME,
      notice_id: NOTICE,
    },
  }]]);
});

Deno.test("shares: already friends, one's own link or an unknown link tell nobody", async () => {
  for (
    const answer of [
      { status: "already", friend: { id: SENDER, name: "시호" } },
      { status: "self" },
      { status: "not_found" },
    ] as AcceptAnswer[]
  ) {
    const notices: Array<[string, FcmNotice]> = [];
    const { store } = storeOf(answer);
    const taken = await call(
      store,
      ME,
      "/share/accept",
      { token: TOKEN },
      notices,
    );
    equal(taken.body.status, answer.status);
    equal(notices, []);
    equal("share" in taken.body, answer.status === "already");
  }
  const { store } = storeOf({ status: "self" });
  equal((await call(store, ME, "/share/accept", {})).status, 400);
});

Deno.test("shares: every open read carries the lyric card, the record's own or the bottle's", async () => {
  const { store } = storeOf({
    status: "already",
    friend: { id: SENDER, name: "시호" },
  });
  const publicRead = (await call(store, null, `/share?token=${TOKEN}`)).body;
  // The record share's card is the owner's /share/card for that record.
  equal(publicRead.card.record_id, RECORD);
  equal(publicRead.card.drink_id, DRINK);
  // The sender's 한 줄 평 is not on the card; the words written for it are.
  equal(publicRead.card.quote, "이거 마셔 봐");
  equal("quote_kind" in publicRead.card, false);
  equal(publicRead.card.revisit, "want_again");
  equal(publicRead.card.tone, "#7a4a1c");
  equal(publicRead.card.tones[0], "#7a4a1c");
  const signedIn = (await call(store, ME, `/share?token=${TOKEN}`)).body;
  equal(signedIn.card, publicRead.card);
  const taken = (await call(store, ME, "/share/accept", { token: TOKEN })).body;
  equal(taken.share.card, publicRead.card);
  for (
    const key of ["price", "purchase_place", "purchase_date", "companion_place"]
  ) {
    equal(key in publicRead.card, false, key);
  }
});

Deno.test("shares: a bottle alone has a card with no record, its words, the kind's tone and no footer", async () => {
  const { store } = storeOf(
    { status: "not_found" },
    { ...ROW, record_id: null, note: null, message: null },
  );
  const { card } = (await call(store, null, `/share?token=${TOKEN}`)).body;
  equal("record_id" in card, false);
  equal(card.drink_id, DRINK);
  equal(card.name, "라프로익 10년");
  equal("quote" in card, false);
  equal(card.line, "싱글 몰트");
  equal(card.details, []);
  equal(card.tone, "#7a4a1c");
  for (const key of ["footer", "rating", "revisit", "quote_kind"]) {
    equal(key in card, false, key);
  }
});

Deno.test("shares: a written line and a chosen tone make the card the friend sees", async () => {
  const { store, asked } = storeOf(
    { status: "not_found" },
    { ...ROW, message: "이건 꼭 마셔 봐", tone: "#1f3a5f" },
  );
  const made = await call(store, ME, "/share", {
    record_id: RECORD,
    message: " 이건 꼭 마셔 봐 ",
    tone: "#1F3A5F",
  });
  equal(made.status, 200);
  equal(asked.createShare, [[ME, {
    drinkId: null,
    recordId: RECORD,
    message: "이건 꼭 마셔 봐",
    tone: "#1f3a5f",
  }]]);
  const { card } = (await call(store, null, `/share?token=${TOKEN}`)).body;
  equal(card.quote, "이건 꼭 마셔 봐");
  equal(card.tone, "#1f3a5f");
  equal(card.tones[0], "#7a4a1c");
  equal(card.tones.includes("#1f3a5f"), true);
});

Deno.test("shares: a tone that is not one of the card's tones is refused", async () => {
  const { store, asked } = storeOf({ status: "not_found" });
  for (const tone of ["#ffffff", "red", 5]) {
    const refused = await call(store, ME, "/share", {
      drink_id: DRINK,
      tone,
    });
    equal(refused.status, 400, String(tone));
    equal(refused.body.error_code, "share_invalid");
  }
  equal(asked.createShare, undefined);
  // The drink's own tone is one of them.
  equal(
    (await call(store, ME, "/share", { drink_id: DRINK, tone: "#7a4a1c" }))
      .status,
    200,
  );
});

Deno.test("shares: no written line leaves the bottle's taste words, never the sender's note", async () => {
  const { store } = storeOf({ status: "not_found" }, { ...ROW, message: null });
  const { card } = (await call(store, null, `/share?token=${TOKEN}`)).body;
  equal("quote" in card, false);
  equal("quote_kind" in card, false);
  equal(card.tone, "#7a4a1c");
});

Deno.test("shares: a blank line is sent as none", async () => {
  const { store, asked } = storeOf({ status: "not_found" });
  equal(
    (await call(store, ME, "/share", { drink_id: DRINK, message: "   " }))
      .status,
    200,
  );
  equal(asked.createShare, [[ME, {
    drinkId: DRINK,
    recordId: null,
    message: null,
    tone: null,
  }]]);
});
