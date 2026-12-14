// 같이 마실 술 as its endpoint answers it, over a gathering held in memory and
// the fit check as it runs.
import "../dictionary_help_fixture.ts";
import "../producer_styles_fixture.ts";
import { assert, same as equal } from "../helpers/assert.ts";
import type { Drink } from "../../_shared/contract/api.g.ts";
import {
  productRow,
  type TasteFitRepository,
} from "../../_shared/taste_fit/repository.ts";
import type {
  CandidateRow,
  Gathering,
  GatheringStore,
  JoinAnswer,
  Seat,
} from "../../_shared/gathering/store.ts";
import { handleGatheringRequest } from "../../gathering/index.ts";

const HOST = "a0000000-0000-4000-8000-000000000001";
const FRIEND = "a0000000-0000-4000-8000-000000000002";
const GATHERING = "b0000000-0000-4000-8000-000000000001";
const id = (n: number) =>
  `c0000000-0000-4000-8000-${String(n).padStart(12, "0")}`;

/** A whisky as the catalog rows give it. */
const whisky = (
  n: number,
  name: string,
  style: string,
  making: string[],
  abv = 40,
) => ({
  id: id(n),
  name_ko: name,
  name_en: null,
  abv_percent: abv,
  region_key: null,
  style_key: style,
  ingredient_keys: [],
  production_process_keys: making,
  grape_variety_keys: [],
  vintage_year: null,
  age_statement_years: null,
  category: { category_key: "whisky" },
  producer: null,
});
const BOTTLES = [
  whisky(1, "버번 캐스크 몰트", "single_malt_whisky", ["ex_bourbon_cask"]),
  whisky(2, "셰리 캐스크 몰트", "single_malt_whisky", ["ex_sherry_cask"], 43),
  whisky(3, "피트 몰트", "single_malt_whisky", ["peated_malt"], 46),
  whisky(4, "버번", "bourbon", ["wooden_cask"], 45),
  whisky(5, "다른 버번 캐스크 몰트", "single_malt_whisky", ["ex_bourbon_cask"]),
  whisky(
    6,
    "다른 셰리 캐스크 몰트",
    "single_malt_whisky",
    ["ex_sherry_cask"],
    43,
  ),
];
const drink = (n: number): Drink => ({
  id: id(n),
  name: BOTTLES[n - 1].name_ko,
  name_en: null,
  category: "whisky",
  category_key: "whisky",
  style_key: BOTTLES[n - 1].style_key,
  style_label: "위스키",
  abv: BOTTLES[n - 1].abv_percent,
  country_code: null,
  region: null,
  photo_url: null,
});
const LINEUP = [1, 2, 3, 4].map(drink);
const CANDIDATES: CandidateRow[] = [1, 2, 3, 4, 5, 6].map((n) => ({
  id: id(n),
  known: n !== 6,
  alike: null,
  price_won: 50_000 + n * 10_000,
}));

const fit: TasteFitRepository = {
  loadReader: () => Promise.resolve({ active: true, display_name: null }),
  loadRecords: () => Promise.resolve([]),
  loadProducts: (ids) =>
    Promise.resolve(
      BOTTLES.filter((bottle) => ids.includes(bottle.id)).map((bottle) =>
        productRow(bottle, null)
      ),
    ),
};

const seat = (n: number, who: Partial<Seat>): Seat => ({
  id: `d0000000-0000-4000-8000-00000000000${n}`,
  userId: null,
  name: null,
  keyHash: null,
  liked: [],
  minded: [],
  direction: null,
  ...who,
});

/** A store holding one gathering; what was asked of it is kept in `asked`. */
function storeOf(seats: Seat[], closesAt = "2999-01-01T00:00:00Z") {
  const gathering: Gathering = {
    id: GATHERING,
    hostUserId: HOST,
    name: "연말 모임",
    meetOn: "2026-12-24",
    kind: "whisky",
    budgetKey: null,
    styleKey: null,
    inviteCode: "482913",
    inviteToken: "t".repeat(64),
    closesAt,
    seats,
  };
  const asked: Record<string, unknown[]> = {};
  const note = (name: string, ...args: unknown[]) => {
    (asked[name] ??= []).push(args);
  };
  let joinAnswer: JoinAnswer = { status: "not_found" };
  const store: GatheringStore = {
    create: (made) => (note("create", made), Promise.resolve(GATHERING)),
    byId: (wanted) => Promise.resolve(wanted === GATHERING ? gathering : null),
    byToken: (token) =>
      Promise.resolve(token === gathering.inviteToken ? gathering : null),
    ofUser: () => Promise.resolve([gathering]),
    join: (
      invitation,
      as,
    ) => (note("join", invitation, as), Promise.resolve(joinAnswer)),
    setPicks: (
      seatId,
      picks,
    ) => (note("setPicks", seatId, picks), Promise.resolve()),
    removeSeat: (seatId) => (note("removeSeat", seatId), Promise.resolve()),
    blockedBy: () => Promise.resolve({ users: [FRIEND], seats: [] }),
    block: (
      userId,
      blocked,
    ) => (note("block", userId, blocked.id), Promise.resolve()),
    report: (...args) => (note("report", ...args), Promise.resolve()),
    lineup: () => Promise.resolve(LINEUP),
    standIns: () =>
      Promise.resolve([{
        key: "sweet",
        label: "달달",
        hint: "달콤한 맛",
        drinkIds: [id(2)],
      }]),
    candidates: (
      ...args
    ) => (note("candidates", ...args), Promise.resolve(CANDIDATES)),
    drinks: (ids) =>
      Promise.resolve(ids.map((d) => drink(Number(d.slice(-2))))),
  };
  return {
    store,
    asked,
    answerJoin: (answer: JoinAnswer) => joinAnswer = answer,
  };
}

/** Calls the endpoint as [userId] (null: a web guest) and reads its answer. */
async function call(
  store: GatheringStore,
  userId: string | null,
  route: string,
  body?: unknown,
) {
  const response = await handleGatheringRequest(
    new Request(`https://x.test/functions/v1/gathering${route}`, {
      method: body === undefined ? "GET" : "POST",
      headers: { "Content-Type": "application/json" },
      body: body === undefined ? undefined : JSON.stringify(body),
    }),
    { store, fit, active: () => Promise.resolve(true) },
    () => Promise.resolve(userId ? { user_id: userId } : null),
  );
  // deno-lint-ignore no-explicit-any
  return { status: response.status, body: await response.json() as any };
}

Deno.test("gathering: two people's picks give a result drawn from bottles they did not pick", async () => {
  const { store } = storeOf([
    seat(1, { userId: HOST, name: "시호", liked: [id(1)], minded: [id(3)] }),
    seat(2, { userId: FRIEND, name: "지수", liked: [id(2)] }),
    seat(3, { userId: "a0000000-0000-4000-8000-000000000003", name: "민수" }),
  ]);
  const { status, body } = await call(store, HOST, "/view", { id: GATHERING });
  equal(status, 200);
  equal(body.is_host, true);
  equal(body.people.map((p: { has_taste: boolean }) => p.has_taste), [
    true,
    true,
    false,
  ]);
  // The host blocked the friend: the name is not shown.
  equal(body.people.map((p: { name: string | null }) => p.name), [
    "시호",
    null,
    "민수",
  ]);
  equal(body.result.ours.map((d: Drink) => d.id), [id(1), id(2)]);
  const ranks = body.result.ranks.map((r: { drink: Drink }) => r.drink.id);
  assert(
    !ranks.includes(id(1)) && !ranks.includes(id(2)),
    "picked bottles are not ranked",
  );
  // The bottle the host said they would not have again is the one to leave out.
  assert(!ranks.includes(id(3)), "a minded bottle is not ranked");
  equal(body.result.mine.drink.id, id(3));
  equal(body.result.mine.by, [body.people[0].id]);
  equal(body.result.adventure, null);
  equal(typeof body.result.chemistry.percent, "number");
  equal(
    body.result.ranks[0].price_won,
    50_000 + Number(ranks[0].slice(-1)) * 10_000,
  );
});

Deno.test("gathering: no result until two people have a taste", async () => {
  const { store } = storeOf([
    seat(1, { userId: HOST, name: "시호", liked: [id(1)] }),
    seat(2, { userId: FRIEND, name: "지수" }),
  ]);
  const { body } = await call(store, HOST, "/view", { id: GATHERING });
  equal(body.result, null);
  equal(body.lineup.length, 4);
  equal(body.directions, [{ key: "sweet", label: "달달", hint: "달콤한 맛" }]);
});

Deno.test("gathering: a taste direction counts in the ranks and is no ground for 지뢰 or 모험", async () => {
  const { store } = storeOf([
    seat(1, { userId: HOST, name: "시호", direction: "sweet" }),
    seat(2, { userId: FRIEND, name: "지수", direction: "sweet" }),
  ]);
  const { body } = await call(store, HOST, "/view", { id: GATHERING });
  assert(body.result.ranks.length > 0, "ranks from stand-ins");
  equal(body.result.mine, null);
  equal(body.result.adventure, null);
});

Deno.test("gathering: the chips chosen on the screen narrow the candidates", async () => {
  const { store, asked } = storeOf([seat(1, { userId: HOST, name: "시호" })]);
  await call(store, HOST, "/view", { id: GATHERING, budget: "50k_100k" });
  equal(asked.candidates[0], ["whisky", null, 50_000, 100_000]);
  const wrong = await call(store, HOST, "/view", {
    id: GATHERING,
    budget: "under_30k",
  });
  equal([wrong.status, wrong.body.error_code], [
    400,
    "gathering_budget_invalid",
  ]);
});

Deno.test("gathering: a guest is known by their seat's key, and by nothing else", async () => {
  const key = "k".repeat(64);
  const hash = [
    ...new Uint8Array(
      await crypto.subtle.digest("SHA-256", new TextEncoder().encode(key)),
    ),
  ]
    .map((b) => b.toString(16).padStart(2, "0")).join("");
  const guest = seat(2, { name: "지수", keyHash: hash });
  const { store, asked } = storeOf([
    seat(1, { userId: HOST, name: "시호" }),
    guest,
  ]);
  const seen = await call(store, null, "/view", {
    id: GATHERING,
    seat: `${guest.id}.${key}`,
  });
  equal([seen.status, seen.body.my_seat_id, seen.body.is_host], [
    200,
    guest.id,
    false,
  ]);
  const wrong = await call(store, null, "/view", {
    id: GATHERING,
    seat: `${guest.id}.wrong`,
  });
  equal([wrong.status, wrong.body.error_code], [404, "gathering_not_found"]);
  const none = await call(store, null, "/view", { id: GATHERING });
  equal(none.status, 401);
  // A guest picks; a guest cannot block, which is kept with an account.
  const picks = await call(store, null, "/picks", {
    id: GATHERING,
    seat: `${guest.id}.${key}`,
    liked: [id(1), id(2)],
  });
  equal(picks.status, 200);
  equal(asked.setPicks[0], [guest.id, {
    liked: [id(1), id(2)],
    minded: [],
    direction: null,
  }]);
  const block = await call(store, null, "/block", {
    id: GATHERING,
    seat: `${guest.id}.${key}`,
    member_id: guest.id,
  });
  equal(block.status, 401);
});

Deno.test("gathering: a web guest sees the first ranks and no crown; the rest are counted for the app", async () => {
  const key = "k".repeat(64);
  const hash = [
    ...new Uint8Array(
      await crypto.subtle.digest("SHA-256", new TextEncoder().encode(key)),
    ),
  ].map((b) => b.toString(16).padStart(2, "0")).join("");
  const guest = seat(2, { name: "지수", keyHash: hash, liked: [id(4)] });
  const { store } = storeOf([
    seat(1, { userId: HOST, name: "시호", liked: [id(1)] }),
    guest,
  ]);
  const asked = { id: GATHERING, crown: guest.id };
  const member = await call(store, HOST, "/view", asked);
  const web = await call(store, null, "/view", {
    ...asked,
    seat: `${guest.id}.${key}`,
  });
  const all = member.body.result.ranks.length;
  assert(all > 2, "the member sees every rank");
  equal([member.body.result.locked_ranks, member.body.result.crown], [
    0,
    guest.id,
  ]);
  equal(
    [
      web.body.result.ranks.length,
      web.body.result.locked_ranks,
      web.body.result.crown,
    ],
    [2, all - 2, null],
  );
  // Of the first rank kept back: its kind and a rounded price, not its name.
  const third = member.body.result.ranks[2];
  equal(web.body.result.locked_peek, {
    photo_url: null,
    style_label: "위스키",
    price_floor_won: Math.floor(third.price_won / 10_000) * 10_000,
  });
  equal(member.body.result.locked_peek, undefined);
});

Deno.test("gathering: after its guests' seats are deleted a closed gathering still opens, and a guest's old key finds nothing", async () => {
  // A week after closing the nightly job deleted the two guests' seats.
  const { store } = storeOf(
    [seat(1, { userId: HOST, name: "시호", liked: [id(1)] })],
    "2020-01-01T00:00:00Z",
  );
  const mine = await call(store, HOST, "/view", { id: GATHERING });
  equal(mine.status, 200);
  equal([mine.body.open, mine.body.result, mine.body.people.length], [
    false,
    null,
    1,
  ]);
  equal(mine.body.my_picks.liked, [id(1)]);
  const gone = `d0000000-0000-4000-8000-000000000002.${"k".repeat(64)}`;
  for (const route of ["/view", "/picks", "/leave"]) {
    const answer = await call(store, null, route, {
      id: GATHERING,
      seat: gone,
      liked: [id(1)],
    });
    equal([route, answer.status, answer.body.error_code], [
      route,
      404,
      "gathering_not_found",
    ]);
  }
  // The link still shows the invitation, as closed.
  const shown = await call(store, null, `/invite?token=${"t".repeat(64)}`);
  equal([shown.status, shown.body.open, shown.body.host_name], [
    200,
    false,
    "시호",
  ]);
});

Deno.test("gathering: picks are lineup bottles, a few of them, liked or minded", async () => {
  const { store } = storeOf([seat(1, { userId: HOST, name: "시호" })]);
  const cases: unknown[] = [
    { liked: [id(5)] },
    { liked: [id(1)], minded: [id(1)] },
    { liked: [id(1), id(2), id(3), id(4)] },
    { liked: [id(1)], direction: "bold" },
  ];
  for (const picks of cases) {
    const { status } = await call(store, HOST, "/picks", {
      id: GATHERING,
      ...picks as object,
    });
    equal(status, 400);
  }
});

Deno.test("gathering: a guest joins by the link with a name and their word of age, and gets the seat's key once", async () => {
  const { store, asked, answerJoin } = storeOf([
    seat(1, { userId: HOST, name: "시호" }),
  ]);
  answerJoin({
    status: "joined",
    gathering_id: GATHERING,
    member_id: "d0000000-0000-4000-8000-000000000009",
  });
  const token = "t".repeat(64);
  const young = await call(store, null, "/join", {
    token,
    guest: { name: "지수", adult: false },
  });
  equal([young.status, young.body.error_code], [
    400,
    "adult_confirmation_required",
  ]);
  const byCode = await call(store, null, "/join", {
    code: "482913",
    guest: { name: "지수", adult: true },
  });
  equal(byCode.status, 400);
  const joined = await call(store, null, "/join", {
    token,
    guest: { name: " 지수 ", adult: true },
  });
  equal([joined.status, joined.body.status, joined.body.gathering_id], [
    200,
    "joined",
    GATHERING,
  ]);
  const [seatId, key] = joined.body.seat.split(".");
  equal(seatId, "d0000000-0000-4000-8000-000000000009");
  const [, as] = asked.join[0] as [
    unknown,
    { guestName: string; keyHash: string },
  ];
  equal(as.guestName, "지수");
  assert(
    /^[0-9a-f]{64}$/.test(as.keyHash) && !as.keyHash.includes(key),
    "only the key's hash is kept",
  );
});

Deno.test("gathering: a member who joined on the web first is asked which seat was theirs", async () => {
  const { store, asked, answerJoin } = storeOf([
    seat(1, { userId: HOST, name: "시호" }),
  ]);
  const seats = [{ id: "d0000000-0000-4000-8000-000000000002", name: "지수" }];
  answerJoin({ status: "choose_seat", seats });
  const first = await call(store, FRIEND, "/join", { code: "482913" });
  equal(first.body, { status: "choose_seat", seats });
  answerJoin({
    status: "joined",
    gathering_id: GATHERING,
    member_id: seats[0].id,
  });
  const taken = await call(store, FRIEND, "/join", {
    code: "482913",
    take_seat: seats[0].id,
  });
  equal(taken.body, { status: "joined", gathering_id: GATHERING });
  equal(asked.join[1], [{ code: "482913" }, {
    userId: FRIEND,
    takeSeatId: seats[0].id,
    asNew: false,
  }]);
});

Deno.test("gathering: only the host takes someone out, and the host stays", async () => {
  const friend = seat(2, { userId: FRIEND, name: "지수" });
  const host = seat(1, { userId: HOST, name: "시호" });
  const { store, asked } = storeOf([host, friend]);
  equal(
    (await call(store, FRIEND, "/remove", {
      id: GATHERING,
      member_id: host.id,
    })).status,
    403,
  );
  equal(
    (await call(store, HOST, "/remove", { id: GATHERING, member_id: host.id }))
      .status,
    400,
  );
  equal((await call(store, HOST, "/leave", { id: GATHERING })).status, 400);
  equal(
    (await call(store, HOST, "/remove", {
      id: GATHERING,
      member_id: friend.id,
    })).status,
    200,
  );
  equal((await call(store, FRIEND, "/leave", { id: GATHERING })).status, 200);
  equal(asked.removeSeat, [[friend.id], [friend.id]]);
  equal(
    (await call(store, FRIEND, "/report", {
      id: GATHERING,
      member_id: host.id,
    })).status,
    200,
  );
  equal(
    (await call(store, FRIEND, "/block", { id: GATHERING, member_id: host.id }))
      .status,
    200,
  );
  equal(asked.block, [[FRIEND, host.id]]);
});

Deno.test("gathering: making one takes a name, a date, a drink and its chips", async () => {
  const { store, asked } = storeOf([]);
  const made = await call(store, HOST, "", {
    name: " 연말 모임 ",
    meet_on: "2026-12-24",
    kind: "wine",
    budget: "30k_50k",
    style: "red_wine",
  });
  equal([made.status, made.body], [200, { id: GATHERING }]);
  equal(asked.create[0], [{
    userId: HOST,
    name: "연말 모임",
    meetOn: "2026-12-24",
    kind: "wine",
    budgetKey: "30k_50k",
    styleKey: "red_wine",
  }]);
  for (
    const bad of [
      { name: "", kind: "wine" },
      { name: "모임", kind: "korean_traditional" },
      { name: "모임", kind: "whisky", style: "red_wine" },
      { name: "모임", kind: "sake", meet_on: "12/24" },
    ]
  ) {
    equal((await call(store, HOST, "", bad)).status, 400);
  }
  equal(
    (await call(store, null, "", { name: "모임", kind: "wine" })).status,
    401,
  );
});

Deno.test("gathering: the invitation shows who invites, when and for what, to anyone with the link", async () => {
  // The friend joined and has not picked yet: their taste is not in.
  const { store } = storeOf([
    seat(1, { userId: HOST, name: "시호", liked: [id(1)] }),
    seat(2, { name: "지수", keyHash: "x" }),
  ]);
  const shown = await call(store, null, `/invite?token=${"t".repeat(64)}`);
  equal(shown.body, {
    name: "연말 모임",
    host_name: "시호",
    meet_on: "2026-12-24",
    kind: "whisky",
    open: true,
    full: false,
    people: ["시호"],
  });
  equal((await call(store, null, "/invite?token=nope")).status, 404);
});
