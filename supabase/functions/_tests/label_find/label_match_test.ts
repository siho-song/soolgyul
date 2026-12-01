// The label match: the fold, the ranker and the sure decision must give what
// the models were trained with (the fixture holds the training side's
// answers), and the measures and the asking must be what they learned from.
import fixture from "../fixtures/label_match.json" with { type: "json" };
import { same } from "../helpers/assert.ts";
import { LabelGroup } from "../../_shared/label_find/layout.ts";
import {
  labelSearch,
  PhotoSearch,
} from "../../_shared/label_find/line_search.ts";
import {
  labelMatchFold,
  labelMatchMeasures,
  labelMatchQueryWords,
  labelRankerScore,
  labelSureScore,
  labelWordsAhead,
  lineFindsOf,
  matchLabelPhoto,
  MOST_FOUND,
  rankLabelMatch,
} from "../../_shared/label_find/match.ts";
import { candidate, drink, FakeLabelCatalog, line } from "./helpers.ts";

const ids = (drinks: { drink: { id: string } }[]) =>
  drinks.map((one) => one.drink.id);

Deno.test("label match: folds text as the catalog and the training did", () => {
  for (const [text, folded] of Object.entries(fixture.folds)) {
    same(labelMatchFold(text), folded, text);
  }
});

Deno.test("label match: the ranker and the sure decision score as trained", () => {
  for (const probe of fixture.ranker) {
    const score = labelRankerScore(probe.input);
    if (Math.abs(score - probe.score) > 1e-9) {
      throw new Error(`ranker ${score} != ${probe.score}`);
    }
  }
  for (const probe of fixture.sure) {
    const p = labelSureScore(probe.input);
    if (Math.abs(p - probe.p) > 1e-9) {
      throw new Error(`sure ${p} != ${probe.p}`);
    }
  }
});

Deno.test("label match: asks with the words read, each two neighbours joined, once each", () => {
  same(
    labelMatchQueryWords([
      line("GLEN GRANT"),
      line("12 YEARS OLD"),
      line("Glen Grant"),
    ]),
    ["glen", "glengrant", "grant", "12years", "years", "yearsold", "old"],
  );
});

Deno.test("label match: puts first the drink whose rare words were read", () => {
  const match = rankLabelMatch(
    [line("GLENGRANT", { height: 0.1 }), line("12 YEARS")],
    [
      candidate("a", "글렌피딕 12년", "Glenfiddich 12 Year Old"),
      candidate("b", "글렌그란트 12년", "Glengrant 12 Year Old"),
    ],
  );
  same(match.drinks[0].drink.id, "b");
  if (match.state === "none") throw new Error("a drink was read");
});

Deno.test("label match: keeps one row a drink, its years being the same drink", () => {
  const match = rankLabelMatch([line("CAYMUS")], [
    candidate(
      "a",
      "케이머스 까베르네 소비뇽 2019",
      "Caymus Cabernet Sauvignon 2019",
    ),
    candidate(
      "b",
      "케이머스 까베르네 소비뇽 2020",
      "Caymus Cabernet Sauvignon 2020",
    ),
  ]);
  same(match.drinks.length, 1);
});

Deno.test("label match: says nothing without candidates or words", () => {
  same(rankLabelMatch([line("CAYMUS")], []).state, "none");
  same(
    rankLabelMatch([], [candidate("a", "케이머스", "Caymus")]).state,
    "none",
  );
});

Deno.test("label match: names the brand alone when its bottles lead and the label names it", () => {
  const producer = ["Glenfarclas", "글렌파클라스"];
  const match = rankLabelMatch(
    [line("GLENFARCLAS", { height: 0.1 }), line("HIGHLAND")],
    ([["a", 10], ["b", 12], ["c", 15]] as const).map(([id, age]) =>
      candidate(id, `글렌파클라스 ${age}년`, `Glenfarclas ${age} Year Old`, {
        producer,
        age,
      })
    ),
  );
  same(match.state, "brand");
});

Deno.test("label match: asks with the words read and the line search's finds", async () => {
  const found = candidate("b", "글렌그란트 12년", "Glengrant 12 Year Old");
  const catalog = new FakeLabelCatalog({}, [found]);
  const lines = [line("GLENGRANT")];
  const lineSearch = new PhotoSearch([{
    group: new LabelGroup(lines),
    search: labelSearch(["GLENGRANT"], [found.drink]),
  }], ["GLENGRANT"]);
  const match = await matchLabelPhoto(catalog, lines, { lineSearch });
  same(catalog.wordCalls[0].words, ["glengrant"]);
  same(catalog.wordCalls[0].alsoIds, ["b"]);
  same(ids(match.drinks), ["b"]);
});

Deno.test("label match: words asked ahead of the line search rank the same drinks as asked after it", async () => {
  const listed = [
    candidate("a", "글렌그란트 12년", "Glengrant 12 Year Old", { found: 9 }),
    candidate("b", "글렌그란트 10년", "Glengrant 10 Year Old", { found: 9 }),
    // Found by the line search alone: the words do not reach these.
    candidate("d", "글렌 그란트 아르보랄리스", "Glen Grant Arboralis", {
      found: 0,
    }),
    candidate("c", "글렌 그란트 18년", "Glen Grant 18 Year Old", { found: 0 }),
  ];
  const lines = [line("GLENGRANT")];
  const lineSearch = new PhotoSearch([{
    group: new LabelGroup(lines),
    search: labelSearch(["GLENGRANT"], [
      listed[0].drink,
      listed[2].drink,
      listed[3].drink,
    ]),
  }], ["GLENGRANT"]);
  const after = new FakeLabelCatalog({}, listed, 2);
  const oneAfterTheOther = await matchLabelPhoto(after, lines, { lineSearch });
  const ahead = new FakeLabelCatalog({}, listed, 2);
  const sideBySide = await matchLabelPhoto(ahead, lines, {
    lineSearch,
    wordsAhead: labelWordsAhead(ahead, lines),
  });
  same(ids(sideBySide.drinks), ids(oneAfterTheOther.drinks));
  same(sideBySide.drinks.length, 4);
  same(sideBySide.state, oneAfterTheOther.state);
  same(ahead.wordCalls.map((ask) => ask.alsoIds), [[], ["d", "c"]]);
  same(ahead.wordCalls.map((ask) => ask.most), [MOST_FOUND, 1]);

  const held = new FakeLabelCatalog({}, listed, 4);
  await matchLabelPhoto(held, lines, {
    lineSearch,
    wordsAhead: labelWordsAhead(held, lines),
  });
  same(held.wordCalls.length, 1, "the answer held them all");
});

Deno.test("label match: a bare number read speaks for the drink whose name carries it", () => {
  const measures = labelMatchMeasures(
    [line("BOWMORE"), line("15"), line("43% vol"), line("2019")],
    [
      candidate("a", "보모어 15년", "Bowmore 15 Year Old"),
      candidate("b", "보모어 12년", "Bowmore 12 Year Old"),
      candidate("c", "보모어 레전드", "Bowmore Legend"),
      candidate("d", "보모어 넘버 원", "Bowmore No. 1", { age: 15 }),
    ],
  );
  same(measures.get("보모어 15년")!.get("num"), 1);
  same(measures.get("보모어 12년")!.get("num"), 0);
  same(measures.get("보모어 12년")!.get("num_other"), 1);
  same(measures.get("보모어 레전드")!.get("num_other"), 0);
  same(measures.get("보모어 레전드")!.get("num_unread"), 0);
  same(measures.get("보모어 넘버 원")!.get("num"), 1, "its age is 15");
});

Deno.test("label match: a cut-out is matched by its words alone", async () => {
  const catalog = new FakeLabelCatalog({}, [
    candidate("b", "글렌그란트 12년", "Glengrant 12 Year Old"),
  ]);
  const match = await matchLabelPhoto(catalog, [
    line("GLENGRANT"),
    line("12"),
  ], { cut: true });
  same(catalog.wordCalls[0].alsoIds, []);
  same(ids(match.drinks), ["b"]);
});

Deno.test("label match: lineFindsOf reads a whole photo as the models learned it", () => {
  const lines = [line("A")];
  const find = (name: string, sure = false) => ({
    group: new LabelGroup(lines),
    search: labelSearch([], [drink(name, `${name} 2019`)], { sure }),
  });
  const finds = lineFindsOf(
    new PhotoSearch([find("가", true), find("나")], []),
  );
  same(finds[0].names, ["가"]);
  same(finds[0].first, true);
  same(finds[0].sure, true);
});
