import { type SaveScan, scanStore } from "../../_shared/scan_photo.ts";
import { scanPhoto } from "../helpers/scan_photo.ts";
// The label camera's question: the drink the lines read off a bottle name,
// decided on the server and checked against the bottle's photo when the
// phone sent it.
import { same } from "../helpers/assert.ts";
import { SupabaseLabelCatalog } from "../../_shared/label_find/catalog.ts";
import {
  checkedByPhoto,
  type PhotoCheck,
} from "../../_shared/label_find/find.ts";
import { LabelGroup } from "../../_shared/label_find/layout.ts";
import {
  labelSearch,
  LabelSearchFailed,
} from "../../_shared/label_find/line_search.ts";
import {
  alikeDrinks,
  CATALOG_PHOTO_MODEL,
  oneOrder,
} from "../../_shared/label_find/photo_alike.ts";
import {
  findLabelDrinks,
  photoCheckOf,
} from "../../_shared/label_find/service.ts";
import type { LabelJudge } from "../../_shared/label_pick/judge.ts";
import { handleLabelFindRequest } from "../../label-find/index.ts";
import { candidate, drink, FakeLabelCatalog, line } from "./helpers.ts";
import type { FitListRow } from "../../_shared/contract/api.g.ts";
import { judgeBy, JUDGMENT, MemoryFitListStore } from "../fit_list/fakes.ts";

const PHOTO = "/9j/4AAQSkZJRg==";
const GRANT_12 = "11111111-1111-4111-8111-111111111111";
const GRANT_10 = "22222222-2222-4222-8222-222222222222";

const grant12 = candidate(GRANT_12, "글렌그란트 12년", "Glengrant 12 Year Old");
const grant10 = candidate(
  GRANT_10,
  "글렌그란트 10년",
  "Glengrant 10 Year Old",
  {
    found: 5,
  },
);
const label = [
  line("GLENGRANT", { height: 0.1 }),
  line("12 YEARS", { top: 0.55 }),
];

/** A check that answers [answer] and keeps what it was asked. */
function checkSaying(answer: string | null | Error) {
  const asked: { ids: string[]; labelSure: boolean }[] = [];
  const check: PhotoCheck = (_photo, ids, labelSure) => {
    asked.push({ ids, labelSure });
    return answer instanceof Error
      ? Promise.reject(answer)
      : Promise.resolve(answer);
  };
  return { check, asked };
}

Deno.test("label find: a whole photo is ranked by the label match from its words and the line search", async () => {
  const catalog = new FakeLabelCatalog(
    { "GLENGRANT": [grant12.drink], "GLENGRANT 12 YEARS": [grant12.drink] },
    [grant12, grant10],
  );
  const answer = await findLabelDrinks(catalog, null, {
    lines: label,
    cut: false,
    photo: null,
    photoVector: null,
  });
  same(answer.drinks.map((one) => one.id)[0], GRANT_12);
  same(answer.queries, ["GLENGRANT"]);
  same(answer.back_side, false);
  same(catalog.wordCalls[0].words.includes("glengrant"), true);
});

Deno.test("label find: the line search's own answer stands when the word search fails", async () => {
  const failing = new FakeLabelCatalog({ "GLENGRANT": [grant12.drink] });
  failing.byWords = () => Promise.reject(new LabelSearchFailed());
  const answer = await findLabelDrinks(failing, null, {
    lines: [line("GLENGRANT")],
    cut: false,
    photo: null,
    photoVector: null,
  });
  same(answer.drinks.map((one) => one.id), [GRANT_12]);
  same(answer.state, "unsure");
});

Deno.test("label find: a line timeout shows the word candidates for confirmation", async () => {
  const called: string[] = [];
  const catalog = new SupabaseLabelCatalog(
    "https://example.test",
    "test-key",
    (input) => {
      const rpc = new URL(String(input)).pathname.split("/").at(-1)!;
      called.push(rpc);
      return Promise.resolve(
        rpc === "soolgyul_find_label_line_drinks"
          ? Response.json({
            code: "57014",
            message: "canceling statement due to statement timeout",
          }, { status: 500 })
          : Response.json([{
            drink: grant12.drink.drink,
            label_facts: null,
            name_rarity: Object.fromEntries(grant12.nameRarity),
            found: grant12.found,
          }]),
      );
    },
  );
  const answer = await findLabelDrinks(catalog, null, {
    lines: label,
    cut: false,
    photo: null,
    photoVector: null,
  });
  same(answer.state, "unsure");
  same(answer.drinks.map((one) => one.id), [GRANT_12]);
  same(called.sort(), [
    "soolgyul_find_label_line_drinks",
    "soolgyul_find_label_word_drinks",
  ]);
});

Deno.test("label find: a line timeout without word candidates is still a failure", async () => {
  const catalog = new FakeLabelCatalog();
  const timeout = new LabelSearchFailed("statement timeout", "57014");
  catalog.byLines = () => Promise.reject(timeout);
  const response = await handleLabelFindRequest(
    call({
      lines: label,
      cut: false,
    }),
    catalog,
    null,
    () => Promise.resolve({ user_id: "member" }),
  );
  same(response.status, 503);
  same(await response.json(), { error_code: "label_search_unavailable" });
});

Deno.test("label find: of a photo of several bottles the answer is the one nearest the middle", async () => {
  const ardbeg = drink("ardbeg-10", "아드벡 10년", "Ardbeg 10 Years Old");
  const glenfiddich = drink(
    "glenfiddich-12",
    "글렌피딕 12년",
    "Glenfiddich 12",
  );
  const catalog = new FakeLabelCatalog({
    "아드벡": [ardbeg],
    "글렌피딕": [glenfiddich],
  });
  const at = (text: string, left: number, top: number, height: number) =>
    line(text, { left, top, width: 0.3, height });
  const answer = await findLabelDrinks(catalog, null, {
    lines: [
      // A neighbour at the edge, then the bottle nearer the middle.
      at("아드벡", 0.02, 0.30, 0.04),
      at("10년", 0.02, 0.36, 0.03),
      at("글렌피딕", 0.50, 0.30, 0.08),
      at("12년", 0.50, 0.40, 0.03),
    ],
    cut: false,
    photo: null,
    photoVector: null,
  });
  same(answer.drinks.map((one) => one.id), [glenfiddich.drink.id]);
  same(answer.queries, ["글렌피딕"]);
});

Deno.test("label find: a cut-out bottle is matched by its words alone", async () => {
  const catalog = new FakeLabelCatalog({}, [grant12]);
  const answer = await findLabelDrinks(catalog, null, {
    lines: [line("12 YEARS", { height: 0.02 }), line("GLENGRANT")],
    cut: true,
    photo: null,
    photoVector: null,
  });
  same(catalog.lineCalls, []);
  same(answer.drinks.map((one) => one.id), [GRANT_12]);
  same(answer.queries, ["GLENGRANT"], "the age is no name");
});

Deno.test("label find: a label that names nothing says so, and a back label asks for the front", async () => {
  const empty = await findLabelDrinks(new FakeLabelCatalog(), null, {
    lines: [line("750ml"), line("ALC. 13.5% VOL.")],
    cut: false,
    photo: null,
    photoVector: null,
  });
  same(empty, { state: "none", drinks: [], queries: [], back_side: false });
  const back = await findLabelDrinks(new FakeLabelCatalog(), null, {
    lines: [
      line("원재료명: 포도"),
      line("수입원: 주식회사"),
      line("내용량 750ml"),
    ],
    cut: false,
    photo: null,
    photoVector: null,
  });
  same(back.state, "none");
  same(back.back_side, true);
});

Deno.test("label find: the photo check decides, and a check that fails leaves the label match's answer", async () => {
  const catalog = () =>
    new FakeLabelCatalog({ "GLENGRANT": [grant12.drink] }, [grant12, grant10]);
  const asked = { lines: label, cut: false, photo: PHOTO, photoVector: null };

  const named = checkSaying(GRANT_10);
  const picked = await findLabelDrinks(catalog(), named.check, asked);
  same(picked.state, "sure");
  same(picked.drinks.map((one) => one.id), [GRANT_10]);
  same(named.asked[0].ids, [GRANT_12, GRANT_10]);

  const none = await findLabelDrinks(catalog(), checkSaying(null).check, asked);
  same(none.state, "none");
  same(none.drinks, []);
  same(none.queries, ["GLENGRANT"]);

  const failed = await findLabelDrinks(
    catalog(),
    checkSaying(new Error("label_pick_unavailable")).check,
    asked,
  );
  const unchecked = await findLabelDrinks(catalog(), null, {
    ...asked,
    photo: null,
    photoVector: null,
  });
  same(failed, unchecked);

  const without = checkSaying(GRANT_10);
  await findLabelDrinks(catalog(), without.check, { ...asked, photo: null });
  same(without.asked, [], "no photo, no check");
});

Deno.test("label find: a check that takes too long is no answer", async () => {
  const slow: LabelJudge = {
    pickCandidate: () => new Promise(() => {}),
    matchCatalogPhoto: () => new Promise(() => {}),
  };
  const check = photoCheckOf(
    {
      loadCandidates: (ids) =>
        Promise.resolve(
          ids.map((id) => ({ id, name: id, maker: "", photo_url: null })),
        ),
    },
    slow,
    10,
  );
  let failed = false;
  await check(PHOTO, [GRANT_12], false).catch(() => failed = true);
  same(failed, true);
});

const POGGIO = "33333333-3333-4333-8333-333333333333";
const poggio = drink(POGGIO, "포지오 알라 구아르디아", "Poggio Alla Guardia");

/** 768 numbers as the phone sends them: four bytes each, low byte first, base64. */
function wireNumbers(first: number[] = [0.5, -0.25]): string {
  const bytes = new Uint8Array(768 * 4);
  const view = new DataView(bytes.buffer);
  first.forEach((number, n) => view.setFloat32(n * 4, number, true));
  return btoa(String.fromCharCode(...bytes));
}
const VECTOR = { model: CATALOG_PHOTO_MODEL, values: new Float32Array(768) };

Deno.test("label find: one order of the label match's drinks and the picture search's", () => {
  // Named by both goes ahead; between equals the label match's goes first.
  same(oneOrder(["a", "b", "c"], ["x", "b"]), ["b", "a", "x", "c"]);
  same(oneOrder(["a", "b"], []), ["a", "b"]);
  same(oneOrder([], ["x", "y"]), ["x", "y"]);
});

Deno.test("label find: the drinks that look like the bottle are checked beside the label match's, and one of them can be the answer", async () => {
  const catalog = new FakeLabelCatalog(
    { "GLENGRANT": [grant12.drink] },
    [grant12, grant10],
  );
  catalog.alike = [poggio.drink, grant10.drink.drink];
  const named = checkSaying(POGGIO);
  const answer = await findLabelDrinks(catalog, named.check, {
    lines: label,
    cut: false,
    photo: PHOTO,
    photoVector: VECTOR,
  });
  same(catalog.photoCalls.map((call) => call.most), [20]);
  same(named.asked, [{
    ids: [GRANT_10, GRANT_12, POGGIO],
    labelSure: false,
  }]);
  same(answer.state, "sure");
  same(answer.drinks.map((one) => one.id), [POGGIO]);
  same(answer.queries, ["GLENGRANT"]);
});

Deno.test("label find: a bottle whose label names nothing is checked against the drinks that look like it", async () => {
  const catalog = new FakeLabelCatalog();
  catalog.alike = [poggio.drink];
  const named = checkSaying(POGGIO);
  const asked = {
    lines: [line("750ml")],
    cut: false,
    photo: PHOTO,
    photoVector: VECTOR,
  };
  const answer = await findLabelDrinks(catalog, named.check, asked);
  same(named.asked, [{ ids: [POGGIO], labelSure: false }]);
  same(answer, {
    state: "sure",
    drinks: [poggio.drink],
    queries: [],
    back_side: false,
  });
  const none = await findLabelDrinks(catalog, checkSaying(null).check, asked);
  same(none.state, "none");
});

Deno.test("label find: without the bottle's photo, with another picture model's numbers or with a picture search that fails, the label match's drinks are checked alone", async () => {
  const catalog = () => {
    const one = new FakeLabelCatalog({ "GLENGRANT": [grant12.drink] }, [
      grant12,
      grant10,
    ]);
    one.alike = [poggio.drink];
    return one;
  };
  const asked = { lines: label, cut: false, photo: PHOTO, photoVector: VECTOR };

  const unseen = catalog();
  await findLabelDrinks(unseen, checkSaying(null).check, {
    ...asked,
    photo: null,
  });
  same(unseen.photoCalls, [], "no photo, no check, no picture search");

  const other = catalog();
  const otherCheck = checkSaying(null);
  await findLabelDrinks(other, otherCheck.check, {
    ...asked,
    photoVector: { ...VECTOR, model: "another-model" },
  });
  same(other.photoCalls, []);
  same(otherCheck.asked[0].ids, [GRANT_12, GRANT_10]);

  const down = catalog();
  down.alike = new Error("photo search down");
  const downCheck = checkSaying(GRANT_12);
  const answer = await findLabelDrinks(down, downCheck.check, asked);
  same(downCheck.asked[0].ids, [GRANT_12, GRANT_10]);
  same(answer.drinks.map((one) => one.id), [GRANT_12]);

  const slow = catalog();
  slow.byPhotoVector = () => new Promise(() => {});
  same(await alikeDrinks(slow, VECTOR, 10), [], "late is none");
});

Deno.test("label find: the label match's sure word reaches the check only while its drink stands first", async () => {
  const found = {
    finds: [{
      group: new LabelGroup([...label]),
      search: labelSearch(["GLENGRANT"], [grant12.drink, grant10.drink], {
        sure: true,
      }),
    }],
    queries: ["GLENGRANT"],
    backSide: false,
  };
  const alone = checkSaying(null);
  await checkedByPhoto(found, PHOTO, alone.check);
  same(alone.asked, [{ ids: [GRANT_12, GRANT_10], labelSure: true }]);

  const agreed = checkSaying(null);
  await checkedByPhoto(found, PHOTO, agreed.check, [
    grant12.drink.drink,
    poggio.drink,
  ]);
  same(agreed.asked, [{ ids: [GRANT_12, GRANT_10, POGGIO], labelSure: true }]);

  // The picture search names the second drink first: it goes ahead.
  const moved = checkSaying(null);
  await checkedByPhoto(found, PHOTO, moved.check, [grant10.drink.drink]);
  same(moved.asked, [{ ids: [GRANT_10, GRANT_12], labelSure: false }]);
});

function call(body: unknown): Request {
  return new Request("https://example.test/functions/v1/label-find", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
}

Deno.test("label find: the endpoint answers a signed-in member and refuses anyone else and a malformed call", async () => {
  const member = () => Promise.resolve({ user_id: "member" });
  const catalog = new FakeLabelCatalog({ "GLENGRANT": [grant12.drink] }, [
    grant12,
  ]);
  const wire = label.map((one) => ({ ...one }));
  const answered = await handleLabelFindRequest(
    call({ lines: wire, cut: false }),
    catalog,
    null,
    member,
  );
  same(answered.status, 200);
  const body = await answered.json();
  same(body.drinks[0].id, GRANT_12);
  same(Object.keys(body).sort(), ["back_side", "drinks", "queries", "state"]);

  const anonymous = await handleLabelFindRequest(
    call({ lines: wire, cut: false }),
    catalog,
    null,
    () => Promise.resolve(null),
  );
  same(anonymous.status, 401);

  const refusals: [unknown, string][] = [
    [{ lines: "GLENGRANT", cut: false }, "lines_invalid"],
    [{ lines: wire }, "lines_invalid"],
    [{ lines: [{ text: "A", left: 0 }], cut: false }, "lines_invalid"],
    [{ lines: wire, cut: false, photo: "not a photo" }, "photo_invalid"],
    [
      { lines: wire, cut: false, photo_vector: "numbers" },
      "photo_vector_invalid",
    ],
    [{
      lines: wire,
      cut: false,
      photo_vector: { model: CATALOG_PHOTO_MODEL, values: "AAAA" },
    }, "photo_vector_invalid"],
    [{
      lines: wire,
      cut: false,
      photo_vector: { model: "Not A Name", values: wireNumbers() },
    }, "photo_vector_invalid"],
    [{
      lines: wire,
      cut: false,
      // Infinity where a number should stand.
      photo_vector: {
        model: CATALOG_PHOTO_MODEL,
        values: wireNumbers([Infinity]),
      },
    }, "photo_vector_invalid"],
  ];
  for (const [refused, code] of refusals) {
    const response = await handleLabelFindRequest(
      call(refused),
      catalog,
      null,
      member,
    );
    same(response.status, 400, code);
    same(await response.json(), { error_code: code });
  }

  const down = new FakeLabelCatalog({}, [], 0, new Set(["GLENGRANT"]));
  const unavailable = await handleLabelFindRequest(
    call({ lines: wire, cut: false }),
    down,
    null,
    member,
  );
  same(unavailable.status, 503);
  same(await unavailable.json(), { error_code: "label_search_unavailable" });

  const checked = checkSaying(GRANT_12);
  const withPhoto = await handleLabelFindRequest(
    call({ lines: wire, cut: false, photo: PHOTO }),
    catalog,
    checked.check,
    member,
  );
  same((await withPhoto.json()).state, "sure");
  same(checked.asked.length, 1);

  // The phone's numbers reach the picture search as they were sent.
  const looked = new FakeLabelCatalog({ "GLENGRANT": [grant12.drink] }, [
    grant12,
  ]);
  looked.alike = [poggio.drink];
  const byLook = await handleLabelFindRequest(
    call({
      lines: wire,
      cut: false,
      photo: PHOTO,
      photo_vector: { model: CATALOG_PHOTO_MODEL, values: wireNumbers() },
    }),
    looked,
    checkSaying(POGGIO).check,
    member,
  );
  same((await byLook.json()).drinks.map((one: { id: string }) => one.id), [
    POGGIO,
  ]);
  same(looked.photoCalls[0].vector.model, CATALOG_PHOTO_MODEL);
  same(looked.photoCalls[0].vector.values.length, 768);
  same([...looked.photoCalls[0].vector.values.slice(0, 3)], [0.5, -0.25, 0]);
});

function listCall(body: unknown): Request {
  return new Request("https://example.test/functions/v1/label-find/list", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
}

Deno.test("label find: at /list the drink the server is sure of joins the member's camera list, which is answered whole, and the find or miss is counted", async () => {
  const member = () => Promise.resolve({ user_id: "member" });
  const catalog = () =>
    new FakeLabelCatalog({ "GLENGRANT": [grant12.drink] }, [grant12, grant10]);
  const store = new MemoryFitListStore();
  const fitList = { judge: () => judgeBy({ [GRANT_12]: "star" }), store };
  const wire = label.map((one) => ({ ...one }));

  const found = await handleLabelFindRequest(
    listCall({ judgment_id: JUDGMENT, lines: wire, cut: false, photo: PHOTO }),
    catalog(),
    checkSaying(GRANT_12).check,
    member,
    fitList,
  );
  same(found.status, 200);
  const list = await found.json();
  same(list.rows.map((row: FitListRow) => row.drink.id), [GRANT_12]);
  same(store.lists.get(JUDGMENT)?.source, "bottle");

  // The model says the photo is none of them: nothing joins.
  const missed = await handleLabelFindRequest(
    listCall({ judgment_id: JUDGMENT, lines: wire, cut: false, photo: PHOTO }),
    catalog(),
    checkSaying(null).check,
    member,
    fitList,
  );
  same((await missed.json()).rows.length, 1);
  same(store.recorded, [
    {
      user: "member",
      kind: "label_match",
      drink: GRANT_12,
      query: "GLENGRANT",
    },
    { user: "member", kind: "label_miss", drink: null, query: "GLENGRANT" },
  ]);

  const unlisted = await handleLabelFindRequest(
    listCall({ judgment_id: "nope", lines: wire, cut: false }),
    catalog(),
    null,
    member,
    fitList,
  );
  same(unlisted.status, 404);
  same(await unlisted.json(), { error_code: "judgment_not_found" });
});

Deno.test("a full scan is opt-in, stripped of APP metadata and separate from the model's photo", async () => {
  const photo = scanPhoto("bottle");
  const catalog = new FakeLabelCatalog({ "GLENGRANT": [grant12.drink] }, [
    grant12,
  ]);
  const saved: Parameters<SaveScan>[] = [];
  const checked: string[] = [];
  const ask = (scan_photo: unknown, lines = label) =>
    handleLabelFindRequest(
      call({
        lines,
        cut: false,
        photo: lines.length ? PHOTO : null,
        scan_photo,
      }),
      catalog,
      (input) => {
        checked.push(input);
        return Promise.resolve(GRANT_12);
      },
      () => Promise.resolve({ user_id: "member" }),
      undefined,
      null,
      (...args) => {
        saved.push(args);
        return Promise.reject(new Error("offline"));
      },
    );
  for (
    const refused of [
      undefined,
      { ...photo, consent_version: null },
      { ...photo, source: "menu" },
      { ...photo, id: "invalid" },
      { ...photo, jpeg: "/9j/bad" },
      { ...photo, jpeg: "/9j/" + "A".repeat(1048576) },
    ]
  ) {
    same((await ask(refused)).status, 200);
  }
  same(saved.length, 0);
  const answer = await ask(photo);
  same(answer.status, 200);
  same((await answer.json()).drinks[0].id, GRANT_12);
  same(checked.length > 0 && checked.every((input) => input === PHOTO), true);
  same(saved.length, 1);
  const [member, id, time, bytes, result] = saved[0];
  same([member, id, time], ["member", photo.id, "2026-12-01T01:02:03.000Z"]);
  same([...bytes.slice(0, 4)], [255, 216, 255, 192]);
  same([...bytes.slice(-3)], [42, 255, 217]);
  same(result.drinkIds, [GRANT_12]);
  same(result.source, "bottle");
  same(result.state, "sure");
  const blank = await ask(scanPhoto("album"), []);
  same((await blank.json()).state, "none");
  same(saved[1][2], null);
  same(saved[1][4].state, "unreadable");
});

Deno.test("a scan is uploaded only to the reserved private path, with no account in the object name", async () => {
  const photo = scanPhoto("bottle");
  const path = `scan-photos/bottle/${photo.id}.jpg`;
  const calls: string[] = [];
  let allowed = false;
  const save = scanStore("https://example.test", "service", (input, init) => {
    const url = new URL(String(input));
    calls.push(url.pathname);
    if (url.pathname.startsWith("/rest/")) {
      const body = JSON.parse(String(init?.body));
      same(body.p_lines, ["label"]);
      same(body.p_user_id, "member");
      return Promise.resolve(Response.json(allowed ? path : null));
    }
    same(new Headers(init?.headers).get("Content-Type"), "image/jpeg");
    same(init?.body instanceof Uint8Array, true);
    return Promise.resolve(Response.json({}));
  });
  const args: Parameters<SaveScan> = [
    "member",
    photo.id,
    null,
    new Uint8Array([1]),
    {
      lines: [{ text: "label" }],
      source: "bottle",
      state: "none",
      cut: false,
      drinkIds: [],
      model: null,
    },
  ];
  await save(...args);
  allowed = true;
  await save(...args);
  const rpc = "/rest/v1/rpc/soolgyul_reserve_scan_photo";
  same(calls, [rpc, rpc, "/storage/v1/object/soolgyul-private/" + path]);
});
