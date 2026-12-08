import { assertEquals } from "jsr:@std/assert@1";
import {
  fitListAdding,
  fitListHeld,
  SupabaseFitListStore,
} from "../../_shared/fit_list/list.ts";
import { handleFitListRequest } from "../../fit-list/index.ts";
import type { FitList } from "../../_shared/contract/api.g.ts";
import { judgeBy, JUDGMENT, MemoryFitListStore } from "./fakes.ts";

const OTHER = "a0000000-0000-4000-8000-000000000002";
const DRINK = "b0000000-0000-4000-8000-000000000001";

const names = (list: FitList) => list.rows.map((row) => row.drink.id);

Deno.test("a list keeps every drink found: the judged best fit first, the guessed by face, the rest in the order found", async () => {
  const store = new MemoryFitListStore();
  const asked: string[][] = [];
  const judge = judgeBy(
    { caution: "caution", star: "star", neutral: "neutral", late: "star" },
    asked,
    true,
    { guess_caution: "caution", guess_star: "star" },
  );
  const first = await fitListAdding(
    judge,
    store,
    "user",
    JUDGMENT,
    "bottle",
    ["caution", "unjudged", "guess_caution", "star", "guess_star"],
  );
  assertEquals(names(first), ["star", "caution"]);
  assertEquals(first.guess_rows?.map((row) => row.drink.id), [
    "guess_star",
    "guess_caution",
  ]);
  assertEquals(first.unjudged_rows?.map((row) => row.drink.id), ["unjudged"]);
  // left_out still tells an app that lists only the faces.
  assertEquals([first.revision, first.left_out, first.has_cards], [
    1,
    true,
    true,
  ]);
  assertEquals(store.lists.get(JUDGMENT)?.ids, [
    "caution",
    "unjudged",
    "guess_caution",
    "star",
    "guess_star",
  ]);

  const second = await fitListAdding(
    judge,
    store,
    "user",
    JUDGMENT,
    "bottle",
    ["late", "neutral"],
  );
  assertEquals(names(second), ["star", "late", "neutral", "caution"]);
  assertEquals(second.revision, 2);
  // The new drinks, then the ones held before them, each judged once.
  assertEquals(asked, [
    ["caution", "unjudged", "guess_caution", "star", "guess_star"],
    ["late", "neutral"],
    ["caution", "unjudged", "guess_caution", "star", "guess_star"],
  ]);
});

Deno.test("a photo that found nothing makes no list, and a member without a card is told so", async () => {
  const store = new MemoryFitListStore();
  const empty = await fitListAdding(
    judgeBy({}),
    store,
    "user",
    JUDGMENT,
    "menu",
    [],
  );
  assertEquals([empty.rows, empty.revision, empty.left_out], [[], 0, false]);
  assertEquals(store.lists.size, 0);

  const cardless = await fitListAdding(
    judgeBy({ wine: "star" }, [], false),
    store,
    "user",
    JUDGMENT,
    "menu",
    ["wine"],
  );
  assertEquals([cardless.rows, cardless.left_out, cardless.has_cards], [
    [],
    true,
    false,
  ]);
  // Without a card nothing is judged or guessed: the drink waits unjudged.
  assertEquals(cardless.unjudged_rows?.map((row) => row.drink.id), ["wine"]);
  assertEquals(cardless.no_cards_note, "첫 기록을 남기면");
});

Deno.test("a list opened again is judged as the cards stand now", async () => {
  const store = new MemoryFitListStore();
  await fitListAdding(
    judgeBy({ a: "neutral", b: "star" }),
    store,
    "user",
    JUDGMENT,
    "album",
    ["a", "b"],
  );
  const now = await fitListHeld(
    judgeBy({ a: "star", b: "caution" }),
    store,
    "user",
    JUDGMENT,
  );
  assertEquals(names(now), ["a", "b"]);
});

function call(method: "GET" | "POST", body?: unknown, query = ""): Request {
  return new Request(`https://edge.test/functions/v1/fit-list${query}`, {
    method,
    headers: { "Content-Type": "application/json" },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
}

Deno.test("the endpoint adds a drink picked by name and answers a judgment's list, to its member only", async () => {
  const store = new MemoryFitListStore();
  const parts = { judge: () => judgeBy({ [DRINK]: "star" }), store };
  const member = () => Promise.resolve({ user_id: "user" });

  const added = await handleFitListRequest(
    call("POST", { judgment_id: JUDGMENT, source: "bottle", drink_id: DRINK }),
    parts,
    member,
  );
  assertEquals(added.status, 200);
  assertEquals(names(await added.json()), [DRINK]);

  const opened = await handleFitListRequest(
    call("GET", undefined, `?judgment_id=${JUDGMENT}`),
    parts,
    member,
  );
  assertEquals(names(await opened.json()), [DRINK]);

  const refusals: [Request, number, string][] = [
    [
      call("POST", { judgment_id: JUDGMENT, source: "shelf", drink_id: DRINK }),
      400,
      "judgment_source_invalid",
    ],
    [
      call("POST", { judgment_id: JUDGMENT, source: "menu", drink_id: "x" }),
      400,
      "drink_ids_invalid",
    ],
    [
      call("POST", { judgment_id: "x", source: "menu", drink_id: DRINK }),
      404,
      "judgment_not_found",
    ],
    [call("GET", undefined, "?judgment_id=x"), 404, "judgment_not_found"],
  ];
  for (const [request, status, code] of refusals) {
    const refused = await handleFitListRequest(request, parts, member);
    assertEquals([refused.status, (await refused.json()).error_code], [
      status,
      code,
    ]);
  }
  const anonymous = await handleFitListRequest(
    call("GET", undefined, `?judgment_id=${OTHER}`),
    parts,
    () => Promise.resolve(null),
  );
  assertEquals(anonymous.status, 401);
});

Deno.test("the store asks the database with the service role and words a refusal", async () => {
  const calls: [string, unknown][] = [];
  const held = {
    judgment_id: JUDGMENT,
    revision: 1,
    left_out: false,
    drinks: [],
  };
  let answer = () => new Response(JSON.stringify(held), { status: 200 });
  const store = new SupabaseFitListStore(
    "https://project.test",
    "service-key",
    ((input: string | URL | Request, init?: RequestInit) => {
      calls.push([String(input), JSON.parse(String(init?.body))]);
      return Promise.resolve(answer());
    }) as typeof fetch,
  );
  assertEquals(await store.add("user", JUDGMENT, "menu", [DRINK], true), held);
  assertEquals(await store.get("user", JUDGMENT), held);
  await store.record("user", "label_match", DRINK, "barolo");
  assertEquals(calls, [
    ["https://project.test/rest/v1/rpc/soolgyul_add_to_fit_list_for", {
      p_user_id: "user",
      p_judgment_id: JUDGMENT,
      p_source: "menu",
      p_drink_ids: [DRINK],
      p_left_out: true,
    }],
    ["https://project.test/rest/v1/rpc/soolgyul_get_fit_list_for", {
      p_user_id: "user",
      p_judgment_id: JUDGMENT,
    }],
    ["https://project.test/rest/v1/rpc/soolgyul_record_discovery_event_for", {
      p_user_id: "user",
      event_kind: "label_match",
      event_surface: "taste_fit",
      target_alcohol_item_id: DRINK,
      event_query: "barolo",
    }],
  ]);

  answer = () =>
    new Response(
      JSON.stringify({ code: "P0002", message: "judgment_not_found" }),
      { status: 404 },
    );
  const refused = await store.get("user", OTHER).then(
    () => null,
    (error) => error,
  );
  assertEquals([refused?.status, refused?.code], [404, "judgment_not_found"]);
  // A count that fails is let go.
  await store.record("user", "label_miss", null, "barolo");
});
