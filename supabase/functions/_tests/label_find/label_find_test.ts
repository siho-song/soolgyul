// The label camera's question: the drink the lines read off a bottle name,
// decided on the server and checked against the bottle's photo when the
// phone sent it.
import { same } from "../helpers/assert.ts";
import type { PhotoCheck } from "../../_shared/label_find/find.ts";
import { LabelSearchFailed } from "../../_shared/label_find/line_search.ts";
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
  });
  same(answer.drinks.map((one) => one.id), [GRANT_12]);
  same(answer.state, "unsure");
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
  });
  same(back.state, "none");
  same(back.back_side, true);
});

Deno.test("label find: the photo check decides, and a check that fails leaves the label match's answer", async () => {
  const catalog = () =>
    new FakeLabelCatalog({ "GLENGRANT": [grant12.drink] }, [grant12, grant10]);
  const asked = { lines: label, cut: false, photo: PHOTO };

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
