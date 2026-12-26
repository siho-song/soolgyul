import "../dictionary_help_fixture.ts";
import "../producer_styles_fixture.ts";
import {
  assert,
  assertAlmostEquals,
  assertEquals,
  assertNotEquals,
} from "jsr:@std/assert@1";
import { readRecord } from "../../_shared/record_reading/read_record.ts";
import { bottleFacts } from "../../_shared/record_reading/bottle.ts";
import {
  expectedLevels,
  type FitBottle,
} from "../../_shared/taste_fit/fit_bottle.ts";
import type { SensoryProduct } from "../../_shared/record_reading/record/sensory_record.ts";
import { recordFrom } from "../helpers/card_fixture_record.ts";
import { badgeForBottle } from "../../_shared/taste_fit/badge_for_bottle.ts";
import { borrowed } from "../../_shared/taste_fit/untried_side.ts";
import {
  kindGroup,
  useKindSpreads,
} from "../../_shared/record_reading/facts/kind_place.ts";
import shippedSpreads from "../../../../catalog/dictionary/kind_spreads.json" with {
  type: "json",
};
import {
  preferencesFromRecords,
  type RecordForFit,
} from "../../_shared/taste_fit/preferences_from_records.ts";
import { composeCopy } from "../../_shared/taste_fit/copy.ts";
import { buildV1SensoryRecord } from "../../_shared/record_reading/record/questionnaire_v1.ts";
import { RECORD_BUILDERS } from "../../_shared/record_reading/load_record_readings.ts";
import {
  gaugeSheet,
  SENSORY_QUESTIONNAIRE_VERSION,
} from "../../_shared/record_reading/record/questionnaire.ts";
import { productFacts } from "../../_shared/taste_fit/facts.ts";
import {
  fitOfBottlesForUser,
  rankOf,
  shownLevels,
} from "../../_shared/taste_fit/service.ts";
import {
  SupabaseTasteFitRepository,
  type TasteFitProductRow,
  type TasteFitReader,
  type TasteFitRepository,
} from "../../_shared/taste_fit/repository.ts";
import { handleTasteFitRequest } from "../../taste-fit/index.ts";
import type {
  FitRowsCatalog,
  SearchPage,
} from "../../_shared/taste_fit/rows.ts";
import { handleSaveDrinkRequest } from "../../save-drink/index.ts";
import {
  anonymousSessionDigest,
  HmacConversionTokenSigner,
} from "../../_shared/taste_card/service/conversion_token.ts";
import type {
  BandDrink,
  VisitorRankingStore,
} from "../../_shared/taste_fit/visitor_ranking.ts";
import { SupabaseSavedDrinksRepository } from "../../_shared/taste_fit/save_drink.ts";
import type {
  Drink,
  FitListRow,
  TasteFitBadge,
} from "../../_shared/contract/api.g.ts";

const fixtures = new URL("../fixtures/", import.meta.url);

/** A copy sentence: 해요체, the reader's name only when one was given. */
function assertSentence(sentence: string, name: string | null, term: string) {
  assert(/요[.?!]$/.test(sentence), `해요체: ${sentence}`);
  assert(sentence.includes(term), `${term}: ${sentence}`);
  assertEquals(
    sentence.includes("민지님"),
    name !== null,
    `name ${name}: ${sentence}`,
  );
}

type SampleProduct = TasteFitProductRow & { name_ko: string };

async function readProducts(): Promise<SampleProduct[]> {
  const raw = JSON.parse(
    await Deno.readTextFile(new URL("taste_fit_products.json", fixtures)),
  ) as Array<
    Pick<
      Bottle,
      "abv_percent" | "style_key" | "category_key" | "levels" | "aroma_tags"
    > & {
      name_ko: string;
    }
  >;
  return raw.map((p, i) => ({
    id: `product-${i}`,
    name_ko: p.name_ko,
    bottle: fit({ ...p, name: p.name_ko, production_process_keys: [] }),
    category_key: p.category_key,
    levels: p.levels,
    product: productOf({ ...p, name: p.name_ko, production_process_keys: [] }),
  }));
}

type Bottle = {
  name: string;
  style_key: string;
  category_key: string;
  abv_percent: number;
  levels: Record<string, number>;
  aroma_tags: string[];
  palate_tags?: string[];
  finish_tags?: string[];
  production_process_keys: string[];
  grapes?: string[];
  producer?: string;
};

const whisky = (
  name: string,
  abv: number,
  levels: Record<string, number>,
  aromas: string[],
  processes: string[] = [],
  style = "single_malt_whisky",
): Bottle => ({
  name,
  style_key: style,
  category_key: "whisky",
  abv_percent: abv,
  levels,
  aroma_tags: aromas,
  production_process_keys: processes,
});
const wine = (
  name: string,
  style: string,
  levels: Record<string, number>,
  aromas: string[],
): Bottle => ({
  name,
  style_key: style,
  category_key: "wine",
  abv_percent: 13.5,
  levels,
  aroma_tags: aromas,
  production_process_keys: [],
});

// The catalog's own values for these bottles, read on 2026-11-14.
const BALVENIE = whisky(
  "발베니 더블우드 12년",
  40,
  { sweetness: 4, acidity: 1, bitterness: 2, body: 3, finish_length: 4 },
  ["fresh_fruit", "aged_aromatic", "honey"],
  ["cask_finishing", "ex_sherry_cask", "multi_cask_blend"],
);
const GLENFIDDICH = whisky(
  "글렌피딕 12년",
  40,
  { sweetness: 4, acidity: 2, bitterness: 2, body: 3, finish_length: 3 },
  ["floral", "pear", "oak"],
  ["ex_bourbon_cask", "ex_sherry_cask"],
);
const MACALLAN = whisky(
  "맥캘란 12년 셰리 오크",
  40,
  { sweetness: 2, acidity: 2, bitterness: 2, body: 4, finish_length: 4 },
  ["dried_fruit", "oak", "spice"],
  ["ex_sherry_cask"],
);
const LAPHROAIG = whisky(
  "라프로익 10년",
  40,
  { sweetness: 1, acidity: 2, bitterness: 3, body: 4, finish_length: 4 },
  ["peat", "smoke", "mineral"],
  ["ex_bourbon_cask", "peated_malt"],
);
/** Its aroma tags name no smoke; only its making does. */
const ARDBEG = whisky(
  "아드벡 10년",
  46,
  { sweetness: 1, acidity: 2, bitterness: 2, body: 3, finish_length: 4 },
  ["chocolate", "lemon_lime"],
  ["ex_bourbon_cask", "non_chill_filtered", "peated_malt"],
);
const DRY_RED = wine("드라이 레드", "red_wine", {
  sweetness: 1,
  acidity: 3,
  astringency: 4,
  body: 4,
}, ["berry", "tobacco"]);
const SOFT_RED = wine("부드러운 레드", "red_wine", {
  sweetness: 1,
  acidity: 3,
  astringency: 3,
  body: 4,
}, ["berry", "oak"]);
const SWEET_WHITE = wine("모스카토", "white_wine", {
  sweetness: 5,
  acidity: 2,
  astringency: 1,
  body: 2,
}, ["peach", "floral"]);
const SWEET_RED = wine("스위트 레드", "red_wine", {
  sweetness: 5,
  acidity: 2,
  astringency: 2,
  body: 3,
}, ["berry"]);
const DRY_WHITE = wine("드라이 화이트", "white_wine", {
  sweetness: 1,
  acidity: 4,
  astringency: 1,
  body: 2,
}, ["lemon_lime", "mineral"]);
const OAKED_WHITE = wine("오크 화이트", "white_wine", {
  sweetness: 1,
  acidity: 3,
  astringency: 1,
  body: 4,
}, ["oak", "butter"]);
const ROSE = wine("로제", "rose_wine", {
  sweetness: 1,
  acidity: 3,
  astringency: 1,
  body: 2,
}, ["berry"]);
const ORANGE = wine("오렌지", "orange_wine", {
  sweetness: 1,
  acidity: 3,
  astringency: 3,
  body: 3,
}, ["dried_fruit"]);
const SHERRY = wine("피노 셰리", "sherry_wine", {
  sweetness: 1,
  acidity: 2,
  astringency: 1,
  body: 2,
}, ["nut"]);
/** A kind of its own: a record of a red or a white does not judge it. */
const PORT = wine("포트", "fortified_wine", {
  sweetness: 5,
  acidity: 2,
  astringency: 3,
  body: 5,
}, ["dried_fruit", "chocolate"]);
const TAKJU: Bottle = {
  name: "해창 12도",
  style_key: "takju",
  category_key: "korean_traditional",
  abv_percent: 12,
  levels: { sweetness: 4, acidity: 3, bitterness: 1, body: 5 },
  aroma_tags: ["rice", "yogurt"],
  production_process_keys: [],
};
const sake = (name: string, makings: string[] = []): Bottle => ({
  name,
  style_key: "junmai",
  category_key: "sake",
  abv_percent: 15,
  levels: { sweetness: 3, acidity: 3, umami: 3, body: 3 },
  aroma_tags: ["rice"],
  production_process_keys: makings,
});

const soju = (
  name: string,
  abv: number,
  levels: Record<string, number> = { sweetness: 2, body: 3 },
): Bottle => ({
  name,
  style_key: "distilled_soju",
  category_key: "korean_traditional",
  abv_percent: abv,
  levels,
  aroma_tags: ["rice"],
  production_process_keys: [],
});
/** A malt from a bourbon cask, at a strength. */
const maltAt = (abv: number): Bottle =>
  whisky(`몰트 ${abv}도`, abv, { sweetness: 3, body: 3 }, ["oak", "vanilla"], [
    "ex_bourbon_cask",
  ]);

/** The bottle as the catalog serves it to the card engine, its levels read for it. */
function productOf(bottle: Bottle): SensoryProduct {
  return {
    name: bottle.name,
    category: bottle.category_key as SensoryProduct["category"],
    styleKey: bottle.style_key,
    regionKey: null,
    abv: bottle.abv_percent,
    ingredients: [],
    grapeVarietyKeys: bottle.grapes ?? [],
    producer: bottle.producer ?? null,
    processes: bottle.production_process_keys,
    levels: bottle.levels as SensoryProduct["levels"],
    levelSources: Object.fromEntries(
      Object.keys(bottle.levels).map((dimension) => [dimension, 2]),
    ),
    levelRefs: {},
    descriptors: (
      [
        ["aroma", bottle.aroma_tags],
        ["palate", bottle.palate_tags ?? []],
        ["finish", bottle.finish_tags ?? []],
      ] as const
    ).flatMap(([section, keys]) =>
      keys.map((key) => ({
        key,
        label: key,
        section,
        family: "test",
        traits: [],
        description: null,
        evidenceRefs: ["test"],
      }))
    ),
  };
}

/** The bottle as the fit check reads it, the same reading as a recorded bottle's. */
const fit = (bottle: Bottle): FitBottle => bottleFacts(productOf(bottle));

/** One record of the bottle answered with these options, as the fit reads it. */
function recordOf(bottle: Bottle, keys: string[]): RecordForFit {
  const { answers, bottle: read } = readRecord(
    recordFrom(bottle.name, keys, productOf(bottle)),
  );
  return { answers, bottle: read };
}

/** Every gauge of the bottle's kind, liked on the middle step. */
function gaugesLiked(bottle: Bottle): string[] {
  const sheet = gaugeSheet(
    bottle.category_key as SensoryProduct["category"],
    bottle.style_key,
  );
  return [...sheet.palate, ...sheet.finish]
    .filter((gauge) => gauge.axis !== "finish_character")
    .map((gauge) => `level:${gauge.axis}:3:liked`);
}

/**
 * A record as the record screen leaves it: the bottle wanted again, every
 * gauge of its kind liked on the middle step.
 */
function plainRecordOf(bottle: Bottle, extra: string[] = []): RecordForFit {
  return recordOf(bottle, [
    "revisit:wantAgain",
    ...gaugesLiked(bottle),
    ...extra,
  ]);
}

/** A whisky nobody tagged: levels alone. */
const UNTAGGED: Bottle = {
  ...BALVENIE,
  name: "태그 없는 병",
  aroma_tags: [],
  production_process_keys: [],
};

/** One record of a whisky in which everything named was liked. */
const BALVENIE_LIKED = recordOf(BALVENIE, [
  "revisit:wantAgain",
  "aroma:nose:vanilla:liked",
  "level:sweetness:4:liked",
  "level:body:3:liked",
  "level:finish_length:4:liked",
]);

Deno.test("one liked whisky does not make every whisky a match", () => {
  const preferences = preferencesFromRecords([BALVENIE_LIKED]);
  // A bottle that stands where the liked one stands: a match.
  assertEquals(badgeForBottle(fit(GLENFIDDICH), preferences).badge, "star");
  // Smoke the reader has never met in a whisky: different, not disliked.
  const smoky = badgeForBottle(fit(LAPHROAIG), preferences);
  assertEquals(smoky.badge, "unfamiliar");
  assertEquals(smoky.reasons[0], { family: "effect_smoke" });
});

/** What a bottle of a kind without a record says when no guess could be made. */
const noGuessOf = (kind: string, kindWithParticle: string) =>
  `아직 마셔본 ${kind} 기록이 없어 다른 술 기록만으로는 추측하기 어려웠어요. ` +
  `${kindWithParticle} 드신 날 가벼운 메모라도 남겨 주시면, 다음부턴 취향에 맞을지 콕 짚어 드릴게요!`;

/** A white at the sharp end of whites. */
const SHARP_WHITE = wine("아주 산뜻한 화이트", "white_wine", {
  sweetness: 1,
  acidity: 5,
  astringency: 1,
  body: 2,
}, ["lemon_lime", "mineral"]);
/** A red and a white that stand sharper than most of their colour and carry oak. */
const SHARP_OAKED_RED = wine("산뜻한 오크 레드", "red_wine", {
  sweetness: 1,
  acidity: 4,
  astringency: 3,
  body: 3,
}, ["berry", "oak"]);
const SHARP_OAKED_WHITE = wine("산뜻한 오크 화이트", "white_wine", {
  sweetness: 1,
  acidity: 4,
  astringency: 1,
  body: 3,
}, ["oak", "lemon_lime"]);

/** The verdict the records come to for a bottle. */
const verdictOf = (bottle: Bottle, records: RecordForFit[]) =>
  badgeForBottle(fit(bottle), preferencesFromRecords(records));

/** What the records of the other sides say of a bottle, before a verdict is made of it. */
const lentTo = (bottle: Bottle, records: RecordForFit[]) =>
  borrowed(
    fit(bottle),
    kindGroup(bottle.style_key, bottle.category_key)!,
    preferencesFromRecords(records),
  )!;

/** A verdict's headline and sentence, said to no one by name. */
function saidOf(verdict: ReturnType<typeof badgeForBottle>) {
  const copy = composeCopy(verdict, null);
  return [copy.headline, copy.sentence];
}

Deno.test("a bottle of a kind the reader has no record of is held against what they recorded of other kinds, under the face the guess leans to", () => {
  const sweetAndHeavy = [
    recordOf(TAKJU, ["level:sweetness:4:liked", "level:body:5:liked"]),
  ];

  // A taste crosses by where the bottle stands among its own kind. A port is
  // as sweet and as heavy among fortified wines as the takju was among takju,
  // which few fortified wines are: a near guess, wearing the smile of a
  // match.
  const port = verdictOf(PORT, sweetAndHeavy);
  assertEquals(port.unjudged, undefined);
  assertEquals(
    [port.badge, port.guess?.side, port.guess?.from],
    ["star", "near", ["탁주"]],
  );
  assertEquals(port.reasons, [
    { axis: "body", level: "high" },
    { axis: "sweetness", level: "high" },
  ]);
  // The headline alone says it is a guess; the sentence holds the bottle
  // against the reader's taste and names no one.
  const portCopy = composeCopy(port, "민지");
  assertEquals(portCopy.headline, "잘 맞을 것 같아요");
  assertEquals(
    portCopy.sentence,
    "주정강화 와인 중에서도 평소 좋아하시는 묵직하고 단맛이 또렷한 특징을 갖고 있어요.",
  );
  assertEquals(portCopy.tags, ["#묵직한_무게감", "#또렷한_단맛"]);

  // Alike on one taste and unlike on the other: a plain guess that says both
  // sides of it.
  const moscato = verdictOf(SWEET_WHITE, sweetAndHeavy);
  assertEquals([moscato.badge, moscato.guess?.side], ["neutral", "plain"]);
  assertEquals(moscato.reasons, [{ axis: "sweetness", level: "high" }]);
  assertEquals(moscato.guess?.other, [{ axis: "body", level: "low" }]);
  assertEquals(saidOf(moscato), [
    "무난할 것 같아요",
    "와인 중에서도 가벼운 편이에요. " +
    "평소 좋아하시는 묵직한 술과는 다르지만, 좋아하시는 또렷한 단맛은 갖추고 있어요.",
  ]);

  // Only a difference, and one many whites share: what the bottle is like,
  // then what the reader likes.
  const white = verdictOf(DRY_WHITE, sweetAndHeavy);
  assertEquals(
    [white.guess?.side, white.reasons, white.guess?.other],
    ["plain", [], [{ axis: "body", level: "low" }]],
  );
  assertEquals(
    composeCopy(white, null).sentence,
    "와인 중에서도 가벼운 편이에요. 평소 좋아하시는 묵직한 술과는 조금 다른 특징을 갖고 있어요.",
  );

  // A dry red stands where nearly every red stands, neither near where the
  // takju stood nor far from it: nothing is said for it or against it.
  const red = verdictOf(DRY_RED, sweetAndHeavy);
  assertEquals(
    [red.guess?.side, red.reasons, red.guess?.other],
    ["plain", [], []],
  );
  assertEquals(saidOf(red), [
    "무난할 것 같아요",
    "취향에서 크게 벗어나는 특징은 없어요.",
  ]);

  // The same reader's takju is judged, not guessed.
  const own = verdictOf(TAKJU, sweetAndHeavy);
  assertEquals([own.unjudged, own.guess], [undefined, undefined]);
});

Deno.test("one record tells the bottles of a side it holds none of apart", () => {
  // A red of middling acidity that sees oak, and the reader picked the oak.
  const red = [plainRecordOf(SOFT_RED, ["aroma:nose:oak:liked"])];

  // A white that stands where the red stood on acidity and carries oak, as
  // one white in ten does: alike on two things the reader said, which few
  // whites are.
  const oaked = verdictOf(OAKED_WHITE, red);
  assertEquals([oaked.badge, oaked.guess?.side], ["star", "near"]);
  assertEquals(oaked.reasons, [
    { family: "effect_wood" },
    { axis: "acidity", level: "mid" },
  ]);
  assertEquals(saidOf(oaked), [
    "잘 맞을 것 같아요",
    "와인 중에서도 평소 좋아하시는 산미가 적당한 편이고, 좋아하시는 나무 향도 갖추고 있어요.",
  ]);

  // A sharper white without the oak lies neither near the red nor far.
  const dry = verdictOf(DRY_WHITE, red);
  assertEquals(
    [dry.badge, dry.guess?.side, dry.reasons, dry.guess?.other],
    ["neutral", "plain", [], []],
  );

  // The sharpest whites lie as far from the red as one white in twenty.
  const sharp = verdictOf(SHARP_WHITE, red);
  assertEquals([sharp.badge, sharp.guess?.side], ["unfamiliar", "different"]);
  assertEquals(sharp.reasons, [{ axis: "acidity", level: "high" }]);
  assertEquals(saidOf(sharp), [
    "낯설 것 같아요",
    "와인 중에서도 산미가 산뜻한 편이에요. " +
    "평소 좋아하시는 산미가 적당한 와인과는 조금 다른 특징을 갖고 있어요.",
  ]);

  // A list puts them in that order.
  assert(oaked.closeness > dry.closeness && dry.closeness > sharp.closeness);
});

Deno.test("two reds of different styles are near different whites", () => {
  // Both readers picked the oak of their red and both whites carry it: what
  // tells the whites apart is where each stands on acidity among its own
  // colour.
  const soft = [plainRecordOf(SOFT_RED, ["aroma:nose:oak:liked"])];
  const sharp = [plainRecordOf(SHARP_OAKED_RED, ["aroma:nose:oak:liked"])];
  assertEquals(verdictOf(OAKED_WHITE, soft).guess?.side, "near");
  assertEquals(verdictOf(SHARP_OAKED_WHITE, soft).guess?.side, "plain");
  assertEquals(verdictOf(SHARP_OAKED_WHITE, sharp).guess?.side, "near");
  // What sets the softer white apart is said beside the plain guess.
  const softer = verdictOf(OAKED_WHITE, sharp);
  assertEquals(
    [softer.guess?.side, softer.guess?.other],
    ["plain", [{ axis: "acidity", level: "mid" }]],
  );
  assertEquals(
    composeCopy(softer, null).sentence,
    "와인 중에서도 산미가 적당한 편이에요. " +
      "평소 좋아하시는 산미가 산뜻한 와인과는 다른 결이지만, 좋아하시는 나무 향을 갖추고 있어요.",
  );
});

Deno.test("an aroma the reader picked is named in a guess, and a taste they minded is a burden on another side", () => {
  // A picked aroma speaks for any bottle that carries it.
  const oak = verdictOf(SOFT_RED, [
    recordOf(GLENFIDDICH, [
      "aroma:nose:oak:liked",
      "aroma:nose:vanilla:liked",
      "level:body:3:liked",
    ]),
  ]);
  assertEquals([oak.badge, oak.guess?.side], ["neutral", "plain"]);
  assertEquals(oak.reasons, [{ family: "effect_wood" }]);
  const oakCopy = composeCopy(oak, null);
  assertEquals(oakCopy.sentence, "평소 좋아하시는 나무 향을 갖추고 있어요.");
  assertEquals(oakCopy.tags, ["#오크향"]);

  // What they minded in one kind is a burden in another, under the frown.
  const tooSweet = [
    recordOf(TAKJU, ["level:sweetness:4:disliked", "revisit:doNotWantAgain"]),
  ];
  const sweet = verdictOf(SWEET_WHITE, tooSweet);
  assertEquals([sweet.badge, sweet.guess?.side], ["caution", "burden"]);
  assertEquals(saidOf(sweet), [
    "아쉬울 것 같아요",
    "와인 중에서도 단맛이 또렷한 편이에요. 평소 조금 부담스러워하신 특징을 갖고 있어요.",
  ]);
  // A dry white is not spoken for.
  assertEquals(lentTo(DRY_WHITE, tooSweet).minded, []);
  assertEquals(verdictOf(DRY_WHITE, tooSweet).guess?.side, "plain");
});

Deno.test("a guess that can name no reason is still a guess, in its side's stand-in line", () => {
  // No taste crosses from a whisky, and the wines carry nothing the reader
  // picked of it.
  const whisky = [BALVENIE_LIKED];
  for (const bottle of [DRY_RED, SOFT_RED, SWEET_WHITE]) {
    const verdict = verdictOf(bottle, whisky);
    assertEquals(verdict.unjudged, undefined, bottle.name);
    assertEquals(verdict.guess?.from, ["위스키"], bottle.name);
    assertEquals(verdict.reasons, [], bottle.name);
    const copy = composeCopy(verdict, "민지");
    assertEquals(
      [copy.headline, copy.sentence],
      ["무난할 것 같아요", "취향에서 크게 벗어나는 특징은 없어요."],
      bottle.name,
    );
  }
  // A reader with no record is not guessed at, and is told so.
  const none = verdictOf(DRY_RED, []);
  assertEquals([none.badge, none.unjudged], ["no_info", "no_record"]);
  const copy = composeCopy(none, "민지");
  assertEquals(copy.headline, "아직 와인 기록이 없어요");
  assertEquals(copy.tags, []);
  assertEquals(copy.sentence, noGuessOf("와인", "와인을"));
});

Deno.test("a taste crosses on a gauge both kinds are recorded by: body not between a red and a white, nothing to or from a whisky, the finish never", () => {
  // A bottle on one step of every taste: the top of its kind, or the bottom.
  const bottleOf = (
    [style, category]: readonly [string, string],
    level: number,
  ): Bottle => ({
    name: `${style} ${level}`,
    style_key: style,
    category_key: category,
    abv_percent: 13,
    levels: {
      sweetness: level,
      acidity: level,
      astringency: level,
      bitterness: level,
      body: level,
      finish_length: level,
    },
    aroma_tags: [],
    production_process_keys: [],
  });
  // The tastes a bottle at the bottom of one kind is held on against a
  // bottle at the top of another the reader wanted again, every gauge of it
  // liked: every number stored for it could speak.
  const crossing = (
    from: readonly [string, string],
    to: readonly [string, string],
  ) => {
    const { held } = lentTo(bottleOf(to, 1), [
      plainRecordOf(bottleOf(from, 5)),
    ]);
    return [...held.alike, ...held.unlike].flatMap(({ reason }) =>
      reason && "axis" in reason ? [reason.axis] : []
    ).sort();
  };
  const RED = ["red_wine", "wine"] as const;
  const WHITE = ["white_wine", "wine"] as const;
  const TAKJU_KIND = ["takju", "korean_traditional"] as const;
  const SOJU = ["distilled_soju", "korean_traditional"] as const;
  const MALT = ["single_malt_whisky", "whisky"] as const;

  // Neither a record of a white nor one that asks of a white speaks of
  // tannin, and a heavy red says nothing of how heavy a white suits.
  assertEquals(crossing(RED, WHITE), ["acidity", "sweetness"]);
  assertEquals(crossing(WHITE, RED), ["acidity", "sweetness"]);
  // An orange wine is asked its tannin, and a port is made as a red is.
  assertEquals(
    crossing(RED, ["orange_wine", "wine"]),
    ["acidity", "astringency", "sweetness"],
  );
  assertEquals(
    crossing(RED, ["port_wine", "wine"]),
    ["acidity", "astringency", "body", "sweetness"],
  );
  // A rosé is made as a white is.
  assertEquals(
    crossing(WHITE, ["rose_wine", "wine"]),
    ["acidity", "body", "sweetness"],
  );
  // Outside wine the body crosses.
  assertEquals(crossing(RED, TAKJU_KIND), ["acidity", "body", "sweetness"]);
  assertEquals(
    crossing(TAKJU_KIND, ["yakju", "korean_traditional"]),
    ["acidity", "body", "sweetness"],
  );
  // A soju is asked no acidity. Its sweetness and body are how it tastes,
  // though no sugar is left in it, and cross like any taste.
  assertEquals(crossing(RED, SOJU), ["body", "sweetness"]);
  assertEquals(crossing(TAKJU_KIND, SOJU), ["body", "sweetness"]);
  assertEquals(crossing(SOJU, TAKJU_KIND), ["body", "sweetness"]);
  // Nothing of taste crosses to or from a whisky, though it is asked its
  // body and sweetness, and the finish crosses nowhere.
  assertEquals(crossing(RED, MALT), []);
  assertEquals(crossing(MALT, TAKJU_KIND), []);

  // A number is stored for a taste the bottle's own kind is never asked: a
  // white's tannin, 1 for nearly every white. Where the white stands on it
  // among whites says nothing of a red, and the most tannic red is neither
  // nearer nor farther for it.
  const tannic = {
    ...DRY_RED,
    name: "타닌 센 레드",
    levels: { ...DRY_RED.levels, astringency: 5 },
  };
  const fromWhite = lentTo(tannic, [plainRecordOf(DRY_WHITE)]).held;
  assertEquals([fromWhite.side, fromWhite.alike, fromWhite.unlike], [
    "plain",
    [],
    [],
  ]);
});

Deno.test("inside 와인 a colour the reader has no record of is guessed, and the colours they have recorded are judged together", () => {
  const red = [plainRecordOf(DRY_RED)];
  // Their own colour is judged.
  assertEquals(verdictOf(SOFT_RED, red).guess, undefined);
  // A white and a rosé are guessed from the red, and are no 낯선 for being
  // of another colour.
  for (const bottle of [DRY_WHITE, OAKED_WHITE, ROSE]) {
    const verdict = verdictOf(bottle, red);
    assertEquals(
      [verdict.badge, verdict.guess?.side, verdict.guess?.from],
      ["neutral", "plain", ["와인"]],
      bottle.name,
    );
  }

  // With a record of each, both colours are judged, by the records of both:
  // the red's weight still speaks for a white.
  const both = [plainRecordOf(DRY_RED), plainRecordOf(DRY_WHITE)];
  assertEquals(verdictOf(SOFT_RED, both).guess, undefined);
  const heavyWhite = verdictOf(OAKED_WHITE, both);
  assertEquals([heavyWhite.badge, heavyWhite.guess], ["star", undefined]);
  assert(
    heavyWhite.reasons.some((reason) =>
      "axis" in reason && reason.axis === "body" && reason.level === "high"
    ),
  );
  // A rosé is still a colour they have not recorded.
  assertEquals(verdictOf(ROSE, both).guess?.side, "plain");
});

Deno.test("a taste liked where nearly every bottle of its kind stands weighs nothing, and a bottle at the far end of its own kind is still said to differ", () => {
  // Nearly every red is dry: liking one says nothing of how sweet a wine
  // suits the reader, and a dry white is no nearer for being dry.
  const red = [plainRecordOf(SOFT_RED)];
  const sweetness = (bottle: Bottle) =>
    [...lentTo(bottle, red).held.alike, ...lentTo(bottle, red).held.unlike]
      .filter(({ reason }) =>
        reason && "axis" in reason && reason.axis === "sweetness"
      );
  assertEquals(sweetness(OAKED_WHITE), []);

  // The sweetest whites are told apart all the same: the same white with a
  // moscato's sweetness is said to differ, at no weight, and is not near.
  const sweetOaked = {
    ...OAKED_WHITE,
    name: "달콤한 오크 화이트",
    levels: { ...OAKED_WHITE.levels, sweetness: 5 },
  };
  assertEquals(sweetness(sweetOaked).map((tie) => tie.weight), [0]);
  const oakPicked = [plainRecordOf(SOFT_RED, ["aroma:nose:oak:liked"])];
  assertEquals(
    [OAKED_WHITE, sweetOaked].map((bottle) =>
      verdictOf(bottle, oakPicked).guess?.side
    ),
    ["near", "plain"],
  );
  const sweet = verdictOf(sweetOaked, red);
  assertEquals(
    [sweet.badge, sweet.guess?.side, sweet.guess?.other],
    ["neutral", "plain", [{ axis: "sweetness", level: "high" }]],
  );
  assertEquals(
    composeCopy(sweet, "민지").sentence,
    "와인 중에서도 단맛이 또렷한 편이에요. " +
      "평소 좋아하시는 단맛이 적은 와인과는 다르지만, 좋아하시는 적당한 산미는 갖추고 있어요.",
  );
  assert(sweet.closeness < verdictOf(OAKED_WHITE, red).closeness);
});

Deno.test("a guess reads a bottle by the number read for it, where its own side reads the grape's", () => {
  const cabernet = {
    ...DRY_RED,
    name: "까베르네",
    grapes: ["cabernet_sauvignon"],
  };
  // A cabernet is sharper than this bottle was read: on its own side the
  // grape's number stands until the bottle's differs clearly.
  assertEquals(expectedLevels(fit(cabernet)).acidity, {
    level: 4,
    of: "facts",
  });
  assertEquals(expectedLevels(fit(cabernet), { asRead: true }).acidity, {
    level: 3,
    of: "bottle",
  });
  // The like is kept both ways,
  const liked = preferencesFromRecords([plainRecordOf(cabernet)]);
  const acidity = liked.get("wine")!.tastes.find((line) =>
    line.axis === "acidity"
  )!;
  assertEquals([acidity.level, acidity.asRead?.level], [4, 3]);
  // and held against a white as the bottle was read: as the same red is
  // when no grape is named. The sharpest white lies far from a red read on
  // 3, and would lie near one on 4.
  const toWhite = (red: Bottle) =>
    lentTo(SHARP_WHITE, [plainRecordOf(red)]).held;
  assertEquals(toWhite(cabernet), toWhite(DRY_RED));
  assertEquals(toWhite(cabernet).side, "different");
});

Deno.test("a making that divides drinkers, and smoke the reader has not met, are 낯설 것 같아요 whatever else the bottle is; a whole kind never is", () => {
  const red = [plainRecordOf(DRY_RED)];
  // An orange wine and a sherry are held against the red like any wine, and
  // are no 낯선 for being of their kind.
  for (const bottle of [ORANGE, SHERRY]) {
    const verdict = verdictOf(bottle, red);
    assertEquals(
      [verdict.badge, verdict.guess?.side, verdict.guess?.from],
      ["neutral", "plain", ["와인"]],
      bottle.name,
    );
  }
  assertEquals(saidOf(verdictOf(ORANGE, red)), [
    "무난할 것 같아요",
    "와인 중에서도 평소 좋아하시는 산미가 적당한 특징을 갖고 있어요.",
  ]);
  // A sake aged long or started the old way, not a plain junmai.
  const takju = [plainRecordOf(TAKJU)];
  for (
    const making of [
      "extended_maturation",
      "kimoto_starter",
      "yamahai_starter",
    ]
  ) {
    assertEquals(
      verdictOf(sake("사케", [making]), takju).guess?.side,
      "different",
      making,
    );
  }
  assertEquals(verdictOf(sake("준마이"), takju).guess?.side, "plain");
  // The smoke of a peated malt, which the guess names.
  const smoky = verdictOf(LAPHROAIG, red);
  assertEquals(
    [smoky.guess?.side, smoky.reasons],
    ["different", [{ family: "effect_smoke" }]],
  );
  assertEquals(
    composeCopy(smoky, null).sentence,
    "지금까지 드신 기록엔 없던 스모키한 향을 갖고 있어요.",
  );
  assertEquals(verdictOf(BALVENIE, red).guess?.side, "plain");
  // Once the reader has recorded the side, their record speaks.
  assertEquals(
    verdictOf({ ...ORANGE, name: "다른 오렌지" }, [plainRecordOf(ORANGE)])
      .guess,
    undefined,
  );
  assertEquals(
    verdictOf(sake("기모토", ["kimoto_starter"]), [
      plainRecordOf(sake("준마이")),
    ]).guess,
    undefined,
  );
});

Deno.test("the maker of a bottle wanted again and an aroma both bottles carry speak for a bottle of another side, and neither is named", () => {
  // The same house made a white.
  const houseRed = [
    plainRecordOf({
      ...SOFT_RED,
      name: "한 집 레드",
      producer: "한 집",
      grapes: ["cabernet_sauvignon"],
    }),
  ];
  const houseWhite = { ...DRY_WHITE, name: "한 집 화이트", producer: "한 집" };
  const otherWhite = {
    ...DRY_WHITE,
    name: "다른 집 화이트",
    producer: "다른 집",
  };
  assert(
    verdictOf(houseWhite, houseRed).closeness >
      verdictOf(otherWhite, houseRed).closeness,
  );
  assertEquals(verdictOf(houseWhite, houseRed).reasons, []);
  // Of where the red comes from only its maker crosses: its grape stays on
  // its own side.
  assertEquals(
    lentTo(houseWhite, houseRed).held.alike.map((tie) => tie.reason),
    [{ fact: "producer", name: "한 집" }],
  );

  // An oaked white comes closer to an oaked red than the same white without
  // the oak. The reader never picked it: the guess does not name it, and it
  // does not make the white near.
  const oakedRed = [plainRecordOf(SOFT_RED)];
  const unoaked = {
    ...OAKED_WHITE,
    name: "오크 없는 화이트",
    aroma_tags: ["butter"],
  };
  const oaked = verdictOf(OAKED_WHITE, oakedRed);
  assertEquals(
    [oaked.guess?.side, verdictOf(unoaked, oakedRed).guess?.side],
    ["plain", "plain"],
  );
  assert(oaked.closeness > verdictOf(unoaked, oakedRed).closeness);
  assertEquals(oaked.reasons, [{ axis: "acidity", level: "mid" }]);
  // A white's oak says nothing of a red: nearly every red sees oak.
  const oakedWhite = [plainRecordOf(OAKED_WHITE)];
  const unoakedRed = {
    ...SOFT_RED,
    name: "오크 없는 레드",
    aroma_tags: ["berry"],
  };
  assertEquals(
    verdictOf(SOFT_RED, oakedWhite).closeness,
    verdictOf(unoakedRed, oakedWhite).closeness,
  );
  // Oak the reader picked themselves is named, and speaks either way.
  const picked = verdictOf(OAKED_WHITE, [
    plainRecordOf(SOFT_RED, ["aroma:nose:oak:liked"]),
  ]);
  assertEquals(picked.reasons, [
    { family: "effect_wood" },
    { axis: "acidity", level: "mid" },
  ]);
  assertEquals(
    composeCopy(picked, null).sentence,
    "와인 중에서도 평소 좋아하시는 산미가 적당한 편이고, 좋아하시는 나무 향도 갖추고 있어요.",
  );
  const pickedOnWhite = [plainRecordOf(OAKED_WHITE, ["aroma:nose:oak:liked"])];
  assert(
    verdictOf(SOFT_RED, pickedOnWhite).closeness >
      verdictOf(unoakedRed, pickedOnWhite).closeness,
  );
});

Deno.test("records of another side that say the same thing weigh as one", () => {
  const wanted = (name: string) =>
    recordOf({ ...TAKJU, name }, [
      "revisit:wantAgain",
      "level:sweetness:4:liked",
      "level:body:5:liked",
    ]);
  const one = verdictOf(PORT, [wanted("해창 12도")]);
  const three = verdictOf(PORT, ["가", "나", "다"].map(wanted));
  assertEquals([one.guess?.side, three.guess?.side], ["near", "near"]);
  assertAlmostEquals(three.closeness, one.closeness);
});

Deno.test("잘 맞을 것 같아요 takes more than one likeness, and likenesses few bottles of the side share", () => {
  // Oak the reader picked is as rare a likeness as a white has, and alone
  // it is not enough: this white stands sharper than the red did.
  const picked = [plainRecordOf(SOFT_RED, ["aroma:nose:oak:liked"])];
  const oakAlone = verdictOf(SHARP_OAKED_WHITE, picked);
  assertEquals(
    [oakAlone.guess?.side, oakAlone.reasons],
    ["plain", [{ family: "effect_wood" }]],
  );
  assertEquals(
    composeCopy(oakAlone, null).sentence,
    "평소 좋아하시는 나무 향을 갖추고 있어요.",
  );
  assertEquals(verdictOf(OAKED_WHITE, picked).guess?.side, "near");

  // Two likenesses many bottles of the side share fall short together: a
  // rosé where the red stood on acidity, carrying a fruit many rosés carry.
  const rose = lentTo(ROSE, [plainRecordOf(SOFT_RED)]).held;
  assertEquals([rose.side, rose.alike.length, rose.unlike], ["plain", 2, []]);
  assert(rose.weight < 1);

  // What a bottle wanted again leaves unsaid is alike less surely than an
  // answer: the same port, the same takju, its sweetness and body unsaid.
  const unsaid = verdictOf(PORT, [
    recordOf(TAKJU, ["revisit:wantAgain", "level:acidity:3:liked"]),
  ]);
  assertEquals(
    [unsaid.guess?.side, unsaid.reasons],
    ["plain", [
      { axis: "body", level: "high" },
      { axis: "sweetness", level: "high" },
    ]],
  );
});

Deno.test("a record of another group takes nothing from a guess, and many varied records do not make a bottle near", () => {
  const red = plainRecordOf(SOFT_RED, ["aroma:nose:oak:liked"]);
  const alone = verdictOf(OAKED_WHITE, [red]);
  assertEquals(alone.guess?.side, "near");
  // A whisky beside the red: the red still speaks for the white as it did.
  const withWhisky = verdictOf(OAKED_WHITE, [red, BALVENIE_LIKED]);
  assertEquals(
    [withWhisky.guess?.side, withWhisky.guess?.from],
    ["near", ["와인", "위스키"]],
  );
  assertAlmostEquals(withWhisky.closeness, alone.closeness);

  // A port as sweet and as heavy among fortified wines as a takju was among
  // takju is near, and still is where it is alike one takju of two. Alike
  // one of four takju of four styles it must be more alike than this: with
  // enough varied records every port would be alike one of them.
  const liked = (name: string, sweetness: number, body: number) =>
    recordOf(
      { ...TAKJU, name, levels: { ...TAKJU.levels, sweetness, body } },
      [`level:sweetness:${sweetness}:liked`, `level:body:${body}:liked`],
    );
  const first = liked("해창 12도", 4, 5);
  const others = [
    liked("가벼운 탁주", 1, 1),
    liked("드라이 탁주", 1, 3),
    liked("달고 가벼운 탁주", 5, 1),
  ];
  const one = verdictOf(PORT, [first]);
  assertEquals(one.guess?.side, "near");
  assertEquals(verdictOf(PORT, [first, others[0]]).guess?.side, "near");
  const varied = verdictOf(PORT, [first, ...others]);
  assertEquals(varied.guess?.side, "plain");
  // It comes as close in a list and says what it is alike all the same.
  assertAlmostEquals(varied.closeness, one.closeness);
  assertEquals(varied.reasons, one.reasons);
});

Deno.test("an aroma the reader never picked supports a likeness and does not make one", () => {
  // A red left as the record screen leaves it, nothing picked. A white
  // stands where it stood on acidity, as two whites in five do, and carries
  // its oak, as one white in ten does. The oak was never said: however few
  // whites carry it, it weighs no more than a second thing must, and the
  // one taste the reader answered does not make the white near.
  const red = [plainRecordOf(SOFT_RED)];
  const oaked = lentTo(OAKED_WHITE, red).held;
  assertEquals([oaked.side, oaked.alike.map((tie) => tie.reason)], [
    "plain",
    [{ axis: "acidity", level: "mid" }, { family: "effect_wood" }],
  ]);
  assert(
    oaked.alike[1].unsaid && oaked.alike[1].weight < oaked.alike[0].weight,
  );
  // Picked, the same oak leads the guess.
  const picked = lentTo(OAKED_WHITE, [
    plainRecordOf(SOFT_RED, ["aroma:nose:oak:liked"]),
  ]).held;
  assertEquals([picked.side, picked.alike.map((tie) => tie.reason)], [
    "near",
    [{ family: "effect_wood" }, { axis: "acidity", level: "mid" }],
  ]);

  // Beside something the reader said that few bottles share, it is the
  // second thing: a port as heavy among fortified wines as the takju was
  // among takju is near where both smell of flowers, and is not without.
  // The guess names the weight alone.
  const takju = [
    plainRecordOf({ ...TAKJU, aroma_tags: ["rice", "floral"] }),
  ];
  const heavy = (aromas: string[]): Bottle => ({
    ...PORT,
    name: "묵직한 포트",
    levels: { body: 5 },
    aroma_tags: aromas,
  });
  const scented = verdictOf(heavy(["floral"]), takju);
  assertEquals(
    [scented.guess?.side, scented.reasons],
    ["near", [{ axis: "body", level: "high" }]],
  );
  assertEquals(
    composeCopy(scented, null).sentence,
    "주정강화 와인 중에서도 평소 좋아하시는 묵직한 특징을 갖고 있어요.",
  );
  assertEquals(verdictOf(heavy([]), takju).guess?.side, "plain");
});

Deno.test("a taste the reader minded speaks for a bottle of another side that stands beyond where it was minded", () => {
  // The acidity of a red felt at 4 was too much, of a bottle wanted again.
  const minded = [
    recordOf(SOFT_RED, [
      "revisit:wantAgain",
      "level:acidity:4:disliked",
      "level:body:3:liked",
    ]),
  ];
  // The sharpest whites stand wholly beyond that place among whites.
  const sharp = verdictOf(SHARP_WHITE, minded);
  assertEquals([sharp.badge, sharp.guess?.side], ["caution", "burden"]);
  assertEquals(saidOf(sharp), [
    "아쉬울 것 같아요",
    "와인 중에서도 산미가 산뜻한 편이에요. 평소 조금 부담스러워하신 특징을 갖고 있어요.",
  ]);
  // A white on 4 is an ordinary white, yet as sharp by its number as the red
  // was felt, and two wines are read on one scale: it is kept from 잘 맞을
  // 것 같아요 and no more.
  assertEquals(lentTo(DRY_WHITE, minded).minded, [
    { reason: { axis: "acidity", level: "high" }, weight: 0.7, light: true },
  ]);
  assertEquals(verdictOf(DRY_WHITE, minded).guess?.side, "plain");
  // A softer white is not spoken for.
  assertEquals(lentTo(OAKED_WHITE, minded).minded, []);

  // Liked on another red at the place the white stands, the taste says
  // nothing either way, as a like and a burden on one place do at home.
  const sharpestRed = wine("아주 산뜻한 레드", "red_wine", {
    sweetness: 1,
    acidity: 5,
    astringency: 2,
    body: 2,
  }, ["berry"]);
  const both = lentTo(SHARP_WHITE, [...minded, plainRecordOf(sharpestRed)]);
  assertEquals([both.minded, both.held.alike, both.held.unlike], [[], [], []]);
});

Deno.test("an aroma the reader minded speaks for a bottle that carries it, as far as it would on the side they drank", () => {
  const oakMinded = (revisit: string) => [
    recordOf(SOFT_RED, [
      revisit,
      "aroma:nose:oak:disliked",
      "level:acidity:3:liked",
    ]),
  ];
  // Of a red they would not have again: an oaked white is 아쉬울 것 같아요,
  // and a white without oak is not spoken for.
  const notAgain = oakMinded("revisit:doNotWantAgain");
  const oaked = verdictOf(OAKED_WHITE, notAgain);
  assertEquals(
    [oaked.badge, oaked.guess?.side, oaked.reasons],
    ["caution", "burden", [{ family: "effect_wood" }]],
  );
  assertEquals(saidOf(oaked), [
    "아쉬울 것 같아요",
    "평소 조금 부담스러워하신 나무 향을 갖고 있어요.",
  ]);
  assertEquals(lentTo(DRY_WHITE, notAgain).minded, []);

  // Of a red they wanted again all the same: the bottle spares the mark, as
  // it does at home. The oak is no likeness, and the white, alike the red
  // on acidity, is only kept from coming close.
  const wanted = oakMinded("revisit:wantAgain");
  const spared = lentTo(OAKED_WHITE, wanted);
  assertEquals(spared.minded, [
    { reason: { family: "effect_wood" }, weight: 0.7, light: true },
  ]);
  assertEquals(
    spared.held.alike.map((tie) => tie.reason),
    [{ axis: "acidity", level: "mid" }],
  );
  const kept = verdictOf(OAKED_WHITE, wanted);
  assertEquals(kept.guess?.side, "plain");
  assert(kept.closeness < verdictOf(DRY_WHITE, wanted).closeness);

  // Nearly every bourbon carries oak: the mark tells no bourbon from
  // another, and makes none of them 아쉬울 것 같아요.
  const bourbon = whisky(
    "버번",
    45,
    { sweetness: 3, body: 3, finish_length: 3 },
    ["vanilla", "caramel"],
    ["new_oak_cask"],
    "bourbon",
  );
  assertEquals(lentTo(bourbon, notAgain).minded, [
    { reason: { family: "effect_wood" }, weight: 1, light: true },
  ]);
  assertEquals(verdictOf(bourbon, notAgain).guess?.side, "plain");
});

Deno.test("the maker of a bottle the reader would not have again speaks for the maker's other bottles", () => {
  const house = (name: string, base: Bottle) => ({
    ...base,
    name,
    producer: "한 집",
  });
  const notAgain = (name: string, base: Bottle) =>
    recordOf(house(name, base), [
      "revisit:doNotWantAgain",
      "level:body:3:liked",
    ]);
  const white = house("한 집 오크 화이트", OAKED_WHITE);
  const red = plainRecordOf(SOFT_RED, ["aroma:nose:oak:liked"]);
  assertEquals(verdictOf(white, [red]).guess?.side, "near");

  // One bottle of the house turned down: its white is kept from 잘 맞을 것
  // 같아요.
  const once = verdictOf(white, [red, notAgain("한 집 레드", DRY_RED)]);
  assertEquals(once.guess?.side, "plain");
  assert(once.closeness < verdictOf(white, [red]).closeness);
  // Two: 아쉬울 것 같아요. A guess does not name a maker.
  const twice = verdictOf(white, [
    notAgain("한 집 레드", DRY_RED),
    notAgain("한 집 레드 둘", SOFT_RED),
  ]);
  assertEquals(
    [twice.badge, twice.guess?.side, twice.reasons],
    ["caution", "burden", []],
  );
  assertEquals(saidOf(twice), [
    "아쉬울 것 같아요",
    "평소 조금 부담스러워하신 특징과 비슷한 면이 있어요.",
  ]);
  // A bottle of the house they wanted again answers the one turned down.
  assertEquals(
    verdictOf(white, [
      notAgain("한 집 레드", DRY_RED),
      plainRecordOf(house("한 집 부드러운 레드", SOFT_RED)),
    ]).guess?.side,
    "near",
  );
});

Deno.test("a whisky and a drink of another kind are held against each other by the nose alone, and a whisky's nose is what its sheet is sure of", () => {
  const sherried = [plainRecordOf(MACALLAN)];
  const driedFruitRed = wine("말린 과일 레드", "red_wine", {
    sweetness: 1,
    acidity: 3,
    astringency: 3,
    body: 4,
  }, ["dried_fruit", "tobacco"]);
  // No taste crosses, so every aroma family the two share counts: a red
  // with the dried fruit and the aged notes a sherry cask leaves is near.
  const near = verdictOf(driedFruitRed, sherried);
  assertEquals(
    [near.badge, near.guess?.side, near.guess?.from],
    ["star", "near", ["위스키"]],
  );
  // The reader picked neither aroma, so the guess names nothing.
  assertEquals(near.reasons, []);
  assertEquals(saidOf(near), [
    "잘 맞을 것 같아요",
    "평소 좋아하시는 스타일과 비슷한 특징을 갖고 있어요.",
  ]);
  // One shared family is not enough.
  const one = verdictOf(DRY_RED, sherried);
  assertEquals(one.guess?.side, "plain");
  assert(one.closeness > 0 && one.closeness < near.closeness);
  // The oak a taster wrote of the whisky is not of its sheet: an oaked white
  // shares nothing with it.
  assert(MACALLAN.aroma_tags.includes("oak"));
  assertEquals(lentTo(OAKED_WHITE, sherried).held.alike, []);

  // The other way round the whisky is read the same way.
  const red = [plainRecordOf(driedFruitRed)];
  const whiskyAsked = lentTo(MACALLAN, red).held;
  assertEquals(
    whiskyAsked.alike.map((tie) => tie.reason),
    [{ family: "effect_ripe_fruit" }, { family: "effect_aged" }],
  );
  assertEquals(whiskyAsked.side, "plain");
});

Deno.test("a recorded bottle a taste crosses from is heard before one held on the nose alone", () => {
  // A red with the dried fruit and the aged notes a sherry cask leaves is
  // near for the reader of a sherried whisky, wherever it stands on acidity.
  const sherried = plainRecordOf(MACALLAN);
  const red = (acidity: number) =>
    wine("말린 과일 레드", "red_wine", {
      sweetness: 1,
      acidity,
      astringency: 3,
      body: 4,
    }, ["dried_fruit", "tobacco"]);
  assertEquals(verdictOf(red(1), [sherried]).guess?.side, "near");

  // The reader also liked a white at the sharp end of whites, and this red
  // stands at the soft end of reds: strange to them by the taste they
  // answered. The whisky's nose, which they never said, does not make it
  // near, and the guess says what the white says of it.
  const sharp = plainRecordOf(SHARP_WHITE);
  const alone = verdictOf(red(1), [sharp]);
  const both = verdictOf(red(1), [sharp, sherried]);
  assertEquals(
    [alone.guess?.side, both.guess?.side],
    ["different", "different"],
  );
  assertEquals(saidOf(both), saidOf(alone));
  assertAlmostEquals(both.closeness, alone.closeness);

  // A red the white does not find strange is near by the whisky, as it
  // would be without the white.
  assertEquals(
    [red(3), red(4)].map((bottle) => [
      verdictOf(bottle, [sharp]).guess?.side,
      verdictOf(bottle, [sharp, sherried]).guess?.side,
    ]),
    [["plain", "near"], ["plain", "near"]],
  );

  // Where neither makes a bottle near, the one a taste crosses from speaks:
  // a white with the same notes says what the red says of it, however much
  // of the whisky's nose it shares.
  const white = wine("말린 과일 화이트", "white_wine", {
    sweetness: 1,
    acidity: 3,
    astringency: 1,
    body: 2,
  }, ["dried_fruit", "tobacco"]);
  const soft = plainRecordOf(SOFT_RED);
  const fromRed = verdictOf(white, [soft]);
  const withWhisky = verdictOf(white, [soft, sherried]);
  assertEquals(fromRed.reasons, [{ axis: "acidity", level: "mid" }]);
  assertEquals(
    [withWhisky.guess?.side, withWhisky.reasons],
    ["plain", fromRed.reasons],
  );
  assertAlmostEquals(withWhisky.closeness, fromRed.closeness);
  assert(
    verdictOf(white, [sherried]).closeness > fromRed.closeness,
  );
});

Deno.test("an aroma the reader minded is caught from the bottle's making too", () => {
  const preferences = preferencesFromRecords([
    recordOf(LAPHROAIG, [
      "aroma:nose:smoke:disliked",
      "revisit:doNotWantAgain",
    ]),
  ]);
  // Ardbeg's tags name no smoke; peated malt does.
  for (const bottle of [LAPHROAIG, ARDBEG]) {
    const verdict = badgeForBottle(fit(bottle), preferences);
    assertEquals(verdict.badge, "caution", bottle.name);
    assertEquals(verdict.reasons, [{ family: "effect_smoke" }]);
  }
  // A whisky without it is no caution.
  assertEquals(badgeForBottle(fit(BALVENIE), preferences).badge, "neutral");
  const copy = composeCopy(badgeForBottle(fit(ARDBEG), preferences), null);
  assertEquals(copy.headline, "아쉬운 PICK");
  assertEquals(copy.tags[0], "#스모키향");
  assertEquals(new Set(copy.tags).size, copy.tags.length);
});

Deno.test("a dry-red drinker is told a sweet red is different, never that it is a burden", () => {
  const preferences = preferencesFromRecords([
    recordOf(DRY_RED, ["level:sweetness:1:liked", "level:body:4:liked"]),
  ]);
  const verdict = badgeForBottle(fit(SWEET_RED), preferences);
  assertEquals([verdict.badge, verdict.guess], ["unfamiliar", undefined]);
  const copy = composeCopy(verdict, "민지");
  assertEquals(copy.headline, "낯선 PICK");
  assertSentence(copy.sentence, "민지", "와인과는 꽤 다른");
  assertSentence(
    composeCopy(verdict, null).sentence,
    null,
    "부담이라고 하신 적은 없는",
  );
  // A red beside the one they drank is compared and is no caution.
  assert(
    ["star", "neutral"].includes(
      badgeForBottle(fit(SOFT_RED), preferences).badge,
    ),
  );
});

Deno.test("answers that say nothing a bottle can be held against decide nothing", () => {
  // The middle step of 스파이시 asks for nothing a tag can show.
  const preferences = preferencesFromRecords([
    recordOf(GLENFIDDICH, ["level:spice:3:liked"]),
  ]);
  const mine = preferences.get("whisky")!;
  assertEquals([mine.tastes, mine.aromas, mine.peat_spice], [[], [], []]);
  // The bottle is still given a face: nothing stands out either way.
  const verdict = badgeForBottle(fit(BALVENIE), preferences);
  assertEquals([verdict.badge, verdict.unjudged, verdict.reasons], [
    "neutral",
    undefined,
    [],
  ]);
  assertEquals(composeCopy(verdict, "민지").headline, "무난한 PICK");
});

Deno.test("the copy names the bottle's place in its own kind and whose taste it is", () => {
  const preferences = preferencesFromRecords([BALVENIE_LIKED]);
  const match = composeCopy(
    badgeForBottle(fit(GLENFIDDICH), preferences),
    "민지",
  );
  assertEquals(match.headline, "딱 맞는 PICK");
  assert(match.tags.includes("#적당한_무게감"), match.tags.join(" "));
  assert(match.tags.length <= 6);
  assertSentence(match.sentence, "민지", "좋아하신 특징");
  // One liked sensation met is never a match on its own.
  const single = preferencesFromRecords([
    recordOf(GLENFIDDICH, ["level:sweetness:4:liked"]),
  ]);
  const plain = composeCopy(badgeForBottle(fit(BALVENIE), single), null);
  assertEquals(plain.headline, "무난한 PICK");
  assertSentence(plain.sentence, null, "위스키와");
});

Deno.test("product facts name the producer, grape, region and process with the dictionary's explanation", async () => {
  const [balvenie] = await readProducts();
  const facts = productFacts({
    ...balvenie.product,
    producer: "Balvenie",
    producerKey: "balvenie",
    grapeVarietyKeys: ["pinot_noir"],
    processes: ["cultured_fermentation", "unknown_key"],
    regionKey: "fr",
  });
  assertEquals(facts.map((f) => [f.kind, f.label]), [
    ["producer", "발베니"],
    ["grape", "피노 누아"],
    ["region", "프랑스"],
    ["process", "배양 효모 발효"],
  ]);
  assert(facts[0].description?.includes("바닥에 보리를 펼쳐"));
  assert(facts[1].description?.startsWith("서늘한 기후에서"));
  // An explained fact carries the dictionary key the reader saves it by.
  assertEquals(facts.map((f) => [f.key, f.description !== null]), [
    ["producer:balvenie", true],
    ["grape:pinot_noir", true],
    ["region:fr", true],
    ["process:cultured_fermentation", true],
  ]);
  assertEquals(productFacts(balvenie.product), []);
  // A producer the dictionary does not know keeps its catalog name without an explanation.
  assertEquals(
    productFacts({
      ...balvenie.product,
      producer: "아무개",
      producerKey: "nobody",
    }),
    [{ kind: "producer", label: "아무개", description: null, key: null }],
  );
});

Deno.test("a place is told as the bottle's own drink tells it", async () => {
  const [balvenie] = await readProducts();
  const at = (styleKey: string, regionKey: string) =>
    productFacts({ ...balvenie.product, styleKey, regionKey })
      .find((f) => f.kind === "region")!;
  // The wine file tells Bordeaux; the whisky file holds no Bordeaux, so a
  // whisky from there is told only by where it is, not by the wine words.
  const wine = at("red_wine", "fr_bordeaux");
  const whisky = at("single_malt_whisky", "fr_bordeaux");
  assert(wine.description && wine.key === "region:fr_bordeaux");
  assertEquals(whisky.key, null);
  assert(whisky.description !== wine.description);
  // Victoria is in both files: each drink reads its own words.
  const victoria = (styleKey: string) =>
    at(styleKey, "au_victoria").description;
  assert(victoria("single_malt_whisky") !== victoria("red_wine"));
  assert(victoria("single_malt_whisky")?.includes("멜버른"));
});

Deno.test("the gauges are the stored levels, as a shelf tag gives them; a whisky shows the sweetness felt", () => {
  const row = (bottle: Bottle): TasteFitProductRow => ({
    id: bottle.name,
    bottle: fit(bottle),
    category_key: bottle.category_key,
    levels: bottle.levels,
    product: productOf(bottle),
  });
  const jammy = wine("잼 같은 레드", "red_wine", {
    sweetness: 1,
    acidity: 2,
    astringency: 2,
    body: 4,
  }, ["dried_fruit", "vanilla"]);
  const sweetRed = wine("단 레드", "red_wine", {
    sweetness: 4,
    acidity: 2,
    astringency: 2,
    body: 4,
  }, ["dried_fruit"]);
  // A dry red reads 1 however ripe it smells: the number on the shelf tag.
  assertEquals(shownLevels(row(DRY_RED)).sweetness, 1);
  assertEquals(shownLevels(row(jammy)).sweetness, 1);
  assertEquals(shownLevels(row(sweetRed)).sweetness, 4);
  assertEquals(shownLevels(row(DRY_RED)).astringency, 4);
  assertEquals(shownLevels(row(TAKJU)).sweetness, 4);
  // A whisky keeps no sugar; its 단맛 is the sweetness its tasting note reads.
  assertEquals(shownLevels(row(BALVENIE)).sweetness, 4);
});

Deno.test("a bottle without levels or aroma tags cannot be judged", () => {
  const verdict = badgeForBottle(
    fit({ ...UNTAGGED, name: "빈 병", levels: {} }),
    preferencesFromRecords([BALVENIE_LIKED]),
  );
  assertEquals(verdict.badge, "no_info");
  assertEquals(verdict.unjudged, "no_data");
  assertEquals(
    composeCopy(verdict, "민지").headline,
    "아직 이 술의 정보가 없어요",
  );
});

/* ----------------------------------------- cards written from the gauges */

/** 해창 with another 단맛 number. A whisky's sweetness is not used: its sources read it differently. */
const sweetAt = (level: number): Bottle => ({
  ...TAKJU,
  name: `단맛 ${level}`,
  levels: { ...TAKJU.levels, sweetness: level },
});
const badgesBySweetness = (ledger: ReturnType<typeof preferencesFromRecords>) =>
  [1, 2, 3, 4, 5].map((level) =>
    badgeForBottle(fit(sweetAt(level)), ledger).badge
  );

Deno.test("a liked gauge step is a range of one step either side, counted from the bottle's own number", () => {
  // The catalog reads this takju's 단맛 as 4, and the reader liked it.
  const liked = preferencesFromRecords([
    recordOf(TAKJU, ["revisit:wantAgain", "level:sweetness:4:liked"]),
  ]);
  const [line] = liked.get("takju")!.tastes;
  assertEquals(
    [line.axis, line.side, line.reach, line.level],
    ["sweetness", "like", "near", 4],
  );
  // 3, 4 and 5 are inside the range; two steps away is another kind of bottle.
  // (Inside it, the bottle's other tastes, liked as the reader had them,
  // decide between 무난 and 딱 맞음.)
  const badges = badgesBySweetness(liked);
  assertEquals(badges.slice(0, 2), ["unfamiliar", "unfamiliar"]);
  assert(
    badges.slice(2).every((badge) => badge === "neutral" || badge === "star"),
    badges.join(" "),
  );
  assertEquals(badgeForBottle(fit(sweetAt(2)), liked).reasons, [{
    axis: "sweetness",
    level: "low",
  }]);
  // The step the reader set does not move the line off the bottle's number:
  // other bottles are read on the catalog's scale.
  const lowStep = preferencesFromRecords([
    recordOf(TAKJU, ["revisit:wantAgain", "level:sweetness:2:liked"]),
  ]);
  assertEquals(lowStep.get("takju")!.tastes[0].level, 4);
  // A bottle the catalog has no number for: the step felt stands in.
  const unread = preferencesFromRecords([
    recordOf({ ...TAKJU, levels: { body: 5 } }, [
      "revisit:wantAgain",
      "level:sweetness:2:liked",
    ]),
  ]);
  assertEquals(unread.get("takju")!.tastes[0].level, 2);
  const unreadBadges = badgesBySweetness(unread);
  assert(
    unreadBadges.slice(0, 3).every((badge) =>
      badge === "neutral" || badge === "star"
    ),
    unreadBadges.join(" "),
  );
  assertEquals(unreadBadges.slice(3), ["unfamiliar", "unfamiliar"]);
});

Deno.test("a step marked 아쉬웠어요 closes the side it names: 4–5 that number and up, 1–2 that number and down, the middle that number alone", () => {
  const minded = (step: number) =>
    preferencesFromRecords([
      recordOf(sweetAt(3), [`level:sweetness:${step}:disliked`]),
    ]);
  const reachOf = (ledger: ReturnType<typeof preferencesFromRecords>) => {
    const [line] = ledger.get("takju")!.tastes;
    return [line.side, line.reach, line.level];
  };
  for (
    const [step, reach, badges] of [
      [5, "up", ["neutral", "neutral", "caution", "caution", "caution"]],
      [4, "up", ["neutral", "neutral", "caution", "caution", "caution"]],
      [2, "down", ["caution", "caution", "caution", "neutral", "neutral"]],
      [1, "down", ["caution", "caution", "caution", "neutral", "neutral"]],
      [3, "near", ["neutral", "neutral", "caution", "neutral", "neutral"]],
    ] as const
  ) {
    const ledger = minded(step);
    assertEquals(reachOf(ledger), ["burden", reach, 3], `step ${step}`);
    assertEquals(badgesBySweetness(ledger), [...badges], `step ${step}`);
  }
});

Deno.test("only a gauge the catalog has a number for makes a line; 감칠맛 has none", () => {
  const sake: Bottle = {
    name: "준마이",
    style_key: "junmai",
    category_key: "sake",
    abv_percent: 15,
    levels: { sweetness: 3, acidity: 2 },
    aroma_tags: ["rice"],
    production_process_keys: [],
  };
  const junmai = preferencesFromRecords([
    recordOf(sake, [
      "level:acidity:4:liked",
      "level:umami:4:liked",
      "level:finish_character:5:liked",
    ]),
  ]);
  assertEquals(
    [...junmai.values()].flatMap((group) =>
      group.tastes.map((line) => [line.axis, line.side, line.level])
    ),
    [["acidity", "like", 2]],
  );
  // 감칠맛, 스파이시, 피트 and 끝맛의 인상 are never given a number.
  const malt = preferencesFromRecords([
    recordOf(MACALLAN, [
      "level:spice:4:liked",
      "level:peat:1:liked",
      "level:finish_character:2:disliked",
    ]),
  ]).get("whisky")!;
  assertEquals(malt.tastes, []);
  assertEquals(
    malt.peat_spice.map((line) => [line.tag, line.wants, line.side]),
    [
      ["spice", "present", "like"],
      ["peat", "absent", "like"],
    ],
  );
});

Deno.test("피트 and 스파이시 are held against whether a bottle carries the aroma, and a bottle nobody tagged is not judged on them", () => {
  const tagsOf = (bottle: Bottle, keys: string[]) =>
    preferencesFromRecords([recordOf(bottle, keys)]).get("whisky")!.peat_spice
      .map((
        line,
      ) => [line.tag, line.wants, line.side]);
  // A liked 4–5 wants it there, a liked 1–2 wants it away, a 4–5 marked
  // 아쉬웠어요 wants it away as a burden; the middle and too little ask nothing.
  assertEquals(tagsOf(LAPHROAIG, ["level:peat:5:liked"]), [
    ["peat", "present", "like"],
  ]);
  assertEquals(tagsOf(BALVENIE, ["level:peat:1:liked"]), [
    ["peat", "absent", "like"],
  ]);
  assertEquals(tagsOf(LAPHROAIG, ["level:peat:4:disliked"]), [
    ["peat", "absent", "burden"],
  ]);
  assertEquals(tagsOf(LAPHROAIG, ["level:peat:3:liked"]), []);
  assertEquals(tagsOf(LAPHROAIG, ["level:peat:2:disliked"]), []);

  const reasons = (
    bottle: Bottle,
    ledger: ReturnType<typeof preferencesFromRecords>,
  ) => {
    const verdict = badgeForBottle(fit(bottle), ledger);
    return [verdict.badge, verdict.unjudged ?? null, verdict.reasons];
  };
  const smoke = { family: "effect_smoke" as const };
  // 피트가 좋았다: the peated bottles match, by their tags or their making.
  const wanted = preferencesFromRecords([
    recordOf(LAPHROAIG, ["revisit:unsure", "level:peat:5:liked"]),
  ]);
  assertEquals(reasons(LAPHROAIG, wanted), ["neutral", null, [smoke]]);
  assertEquals(reasons(ARDBEG, wanted), ["neutral", null, [smoke]]);
  // A bottle without it is not counted against: its tags may only be short.
  assertEquals(reasons(BALVENIE, wanted), ["neutral", null, []]);
  assertEquals(reasons(UNTAGGED, wanted), ["neutral", null, []]);

  // 피트 없는 쪽이 좋았다: a bottle without it matches by its absence, a
  // peated one is another kind of bottle, never a burden.
  const unwanted = preferencesFromRecords([
    recordOf(BALVENIE, ["revisit:unsure", "level:peat:1:liked"]),
  ]);
  assertEquals(reasons(BALVENIE, unwanted), ["neutral", null, [{
    family: "effect_smoke",
    absent: true,
  }]]);
  assertEquals(
    composeCopy(badgeForBottle(fit(BALVENIE), unwanted), null).tags[0],
    "#연기향_없는_깔끔함",
  );
  assertEquals(reasons(LAPHROAIG, unwanted), ["unfamiliar", null, [smoke]]);
  assertEquals(reasons(ARDBEG, unwanted), ["unfamiliar", null, [smoke]]);
  // No tags is not "no peat": nothing is said of the bottle nobody tagged.
  assertEquals(reasons(UNTAGGED, unwanted), ["neutral", null, []]);

  // 피트가 과해서 아쉬웠다: a peated bottle is a caution.
  const burden = preferencesFromRecords([
    recordOf(LAPHROAIG, ["revisit:unsure", "level:peat:4:disliked"]),
  ]);
  assertEquals(reasons(LAPHROAIG, burden), ["caution", null, [smoke]]);
  assertEquals(reasons(ARDBEG, burden), ["caution", null, [smoke]]);
  assertEquals(reasons(BALVENIE, burden), ["neutral", null, []]);
  assertEquals(reasons(UNTAGGED, burden), ["neutral", null, []]);

  // 스파이시 reads the same way on the 향신료 tags.
  const spice = { family: "effect_spice" as const };
  const spicy = preferencesFromRecords([
    recordOf(MACALLAN, ["revisit:unsure", "level:spice:4:liked"]),
  ]);
  assertEquals(reasons(MACALLAN, spicy), ["neutral", null, [spice]]);
  assertEquals(reasons(BALVENIE, spicy), ["neutral", null, []]);
  const mild = preferencesFromRecords([
    recordOf(BALVENIE, ["revisit:unsure", "level:spice:1:liked"]),
  ]);
  assertEquals(reasons(BALVENIE, mild), ["neutral", null, [{
    family: "effect_spice",
    absent: true,
  }]]);
  assertEquals(
    composeCopy(badgeForBottle(fit(BALVENIE), mild), null).tags[0],
    "#향신료향_없는_순함",
  );
  assertEquals(reasons(MACALLAN, mild), ["unfamiliar", null, [spice]]);
  const hot = preferencesFromRecords([
    recordOf(MACALLAN, ["revisit:unsure", "level:spice:5:disliked"]),
  ]);
  assertEquals(reasons(MACALLAN, hot), ["caution", null, [spice]]);
  assertEquals(reasons(BALVENIE, hot), ["neutral", null, []]);
});

/** A sherried whisky carrying 향신료 among its tags, as most whiskies do. */
const SPICED = whisky(
  "글렌피딕 15년",
  40,
  { sweetness: 3, acidity: 2, bitterness: 2, body: 3, finish_length: 4 },
  ["honey", "vanilla", "dried_fruit", "spice"],
  ["ex_bourbon_cask", "ex_sherry_cask"],
);
const SPICED_NEAR = {
  ...MACALLAN,
  levels: {
    sweetness: 3,
    acidity: 2,
    bitterness: 2,
    body: 3,
    finish_length: 4,
  },
  aroma_tags: ["vanilla", "dried_fruit", "spice"],
};

Deno.test("the only bottle recorded, wanted again, is 딱 맞음 until other records say otherwise, and a little 스파이시 liked is no wall", () => {
  const liked = (spice: number, gauge = "spice") =>
    preferencesFromRecords([recordOf(SPICED, [
      "revisit:wantAgain",
      "aroma:nose:vanilla:liked",
      "level:body:3:liked",
      "level:finish_length:4:liked",
      `level:${gauge}:${spice}:liked`,
    ])]);
  const two = liked(2);
  // A liked 2 asks for the aroma away at half the weight of a liked 1.
  assertEquals(
    two.get("whisky")!.peat_spice.map((line) => line.weight),
    liked(1).get("whisky")!.peat_spice.map((line) => line.weight / 2),
  );
  // The reader's only whisky, wanted again: 딱 맞음, 향신료 and all.
  const own = badgeForBottle(fit(SPICED), two);
  assertEquals(own.badge, "star");
  // A bottle near it in every answer is 딱 맞음 too: a 향신료 tag says the
  // aroma is there, not that there is more of it than a little.
  const near = badgeForBottle(fit(SPICED_NEAR), two);
  assertEquals(near.badge, "star");
  // A liked 1 asks for none of it, and the same bottle is not 딱 맞음.
  assert(badgeForBottle(fit(SPICED_NEAR), liked(1)).badge !== "star");
  // A little 피트 liked is still apart from a peated malt.
  assert(badgeForBottle(fit(LAPHROAIG), liked(2, "peat")).badge !== "star");
  const plain = badgeForBottle(fit(BALVENIE), two);
  assertEquals(plain.badge, "star");
  // With other whiskies recorded it is judged like any other bottle: a
  // later record that minded what it has can turn it.
  const more = preferencesFromRecords([
    recordOf(SPICED, ["revisit:wantAgain", "aroma:nose:vanilla:liked"]),
    recordOf(MACALLAN, [
      "revisit:doNotWantAgain",
      "aroma:nose:vanilla:disliked",
      "level:body:3:disliked",
      "level:finish_length:4:disliked",
    ]),
  ]);
  assertEquals(badgeForBottle(fit(SPICED), more).badge, "neutral");
  // Among the 딱 맞음, the bottle wanted again first, then by how much
  // matches; every one before any 편안함.
  const ranks = [own, plain, near].map(rankOf);
  assertEquals([...ranks].sort((a, b) => a - b), ranks);
  assert(ranks.every((rank) => rank < 1000));
});

Deno.test("an aroma is held against every aroma the bottle carries, at whichever moment it was picked", () => {
  const tasted = { ...GLENFIDDICH, aroma_tags: ["vanilla", "smoke"] };
  const bottle = (
    name: string,
    nose: string[],
    later: Pick<Bottle, "palate_tags" | "finish_tags"> = {},
  ): Bottle => ({ ...GLENFIDDICH, name, aroma_tags: nose, ...later });
  const smoke = [{ family: "effect_smoke" as const }];

  // 스모키 향 liked: where the bottle carries it does not matter.
  const liked = preferencesFromRecords([
    recordOf(tasted, ["revisit:unsure", "aroma:nose:smoke:liked"]),
  ]);
  assertEquals(
    liked.get("whisky")!.aromas.map((line) => [line.family, line.side]),
    [["effect_smoke", "like"]],
  );
  for (
    const product of [
      bottle("코 smoke", ["smoke"]),
      bottle("코 pear, 입안 smoke", ["pear"], { palate_tags: ["smoke"] }),
      bottle("코 pear, 피니시 smoke", ["pear"], { finish_tags: ["smoke"] }),
    ]
  ) {
    assertEquals(
      badgeForBottle(fit(product), liked).reasons,
      smoke,
      product.name,
    );
  }
  assertEquals(
    badgeForBottle(
      fit(
        bottle("코 pear, 입안 vanilla", ["pear"], { palate_tags: ["vanilla"] }),
      ),
      liked,
    ).reasons,
    [],
  );

  // 스모키 향 that bothered.
  const minded = preferencesFromRecords([
    recordOf(tasted, ["revisit:unsure", "aroma:nose:smoke:disliked"]),
  ]);
  const badge = (product: Bottle) => badgeForBottle(fit(product), minded).badge;
  assertEquals(
    badge(bottle("코 vanilla, 피니시 smoke", ["vanilla"], {
      finish_tags: ["smoke"],
    })),
    "caution",
  );
  assertEquals(badge(bottle("코 smoke", ["smoke"])), "caution");
  assertEquals(badge(bottle("코 vanilla", ["vanilla"])), "neutral");
});

class FakeRepository implements TasteFitRepository {
  constructor(
    private readonly records: RecordForFit[],
    private readonly products: TasteFitProductRow[],
    private readonly name: string | null = "민지",
    private readonly active = true,
  ) {}
  loadReader(): Promise<TasteFitReader> {
    return Promise.resolve({ active: this.active, display_name: this.name });
  }
  loadRecords(): Promise<RecordForFit[]> {
    return Promise.resolve(this.records);
  }
  loadProducts(ids: readonly string[]): Promise<TasteFitProductRow[]> {
    return Promise.resolve(this.products.filter((p) => ids.includes(p.id)));
  }
}

const ID_A = "11111111-1111-4111-8111-111111111111";
const ID_B = "22222222-2222-4222-8222-222222222222";

/** A fixture bottle as the repository loads its catalog row. */
const rowOf = (id: string, bottle: Bottle): TasteFitProductRow => ({
  id,
  bottle: fit(bottle),
  category_key: bottle.category_key,
  levels: bottle.levels,
  product: productOf(bottle),
});

Deno.test("the service answers every requested id in order and says whether cards exist", async () => {
  const [balvenie] = await readProducts();
  const repository = new FakeRepository([BALVENIE_LIKED], [{
    ...balvenie,
    id: ID_A,
  }]);
  const response = await fitOfBottlesForUser(repository, "user", [ID_B, ID_A]);
  assertEquals(response.has_cards, true);
  assertEquals(response.no_cards_note, null);
  assertEquals(response.verdicts.map((p) => p.drink_id), [ID_B, ID_A]);
  assertEquals(response.verdicts[0].badge, "no_info");
  // A drink without a face is left out of a list; the rest are ranked by
  // their face, the best first.
  assertEquals(
    [
      response.verdicts[0].shown,
      response.verdicts[0].guessed,
      Math.floor(response.verdicts[0].rank / 1000),
    ],
    [false, false, 4],
  );
  const rank = { star: 0, neutral: 1, unfamiliar: 2, caution: 3 } as Record<
    string,
    number
  >;
  assert(
    ["star", "neutral", "unfamiliar", "caution"].includes(
      response.verdicts[1].badge,
    ),
  );
  assertEquals(
    [
      response.verdicts[1].shown,
      response.verdicts[1].guessed,
      Math.floor(response.verdicts[1].rank / 1000),
    ],
    [true, false, rank[response.verdicts[1].badge]],
  );
  // A whisky's gauges draw only what a record of a whisky is asked, in its
  // words; 피트 is the smoke its verdict reads (발베니 peats none of its malt).
  assertEquals(response.verdicts[1].gauges, [
    { axis: "sweetness", label: "단맛", level: 4, ends: ["드라이", "스위트"] },
    { axis: "body", label: "바디", level: 3, ends: ["라이트", "헤비"] },
    { axis: "peat", label: "피트", level: 1, ends: ["논피트", "강한 피트"] },
    {
      axis: "finish_length",
      label: "여운",
      level: 4,
      ends: ["쇼트", "롱 피니시"],
    },
  ]);
  assert(response.verdicts[1].sentence.includes("민지님"));
  assertEquals(response.verdicts[1].facts, []);
  const empty = await fitOfBottlesForUser(
    new FakeRepository([], [{ ...balvenie, id: ID_A }]),
    "user",
    [ID_A],
  );
  assertEquals(empty.has_cards, false);
  assertEquals(
    empty.no_cards_note,
    "첫 기록을 남기시면 나와 잘 맞는 술인지 바로 알려드릴게요.",
  );
  // Without a record there is nothing of any kind to compare with.
  assertEquals(empty.verdicts[0].badge, "no_info");
  assertEquals(empty.verdicts[0].shown, false);
  assertEquals(empty.verdicts[0].guessed, false);
});

Deno.test("the service marks a guess, keeps it out of the judged and ranks it by its face", async () => {
  const repository = new FakeRepository(
    [recordOf(TAKJU, ["level:sweetness:4:liked", "level:body:5:liked"])],
    [rowOf(ID_A, DRY_RED), rowOf(ID_B, TAKJU)],
  );
  const response = await fitOfBottlesForUser(repository, "user", [ID_A, ID_B]);
  const [guess, judged] = response.verdicts;
  assertEquals(
    [guess.badge, guess.guessed, guess.shown, Math.floor(guess.rank / 1000)],
    ["neutral", true, false, 1],
  );
  assertEquals(guess.headline, "무난할 것 같아요");
  assertEquals([judged.guessed, judged.shown], [false, true]);
});

Deno.test("the service counts a record answered on the gauges", async () => {
  const [balvenie] = await readProducts();
  const today = recordOf(BALVENIE, [
    "revisit:wantAgain",
    "level:sweetness:4:liked",
    "level:body:3:liked",
  ]);
  const response = await fitOfBottlesForUser(
    new FakeRepository([today], [{ ...balvenie, id: ID_A }]),
    "user",
    [ID_A],
  );
  assertEquals(response.has_cards, true);
  assert(["star", "neutral"].includes(response.verdicts[0].badge));
});

Deno.test("the endpoint requires a session and a valid id list", async () => {
  const repository = new FakeRepository([], []);
  const post = (body: unknown) =>
    new Request("https://edge.test/taste-fit", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(body),
    });
  const signedIn = () => Promise.resolve({ user_id: "user" });
  const anonymous = () => Promise.resolve(null);

  const unauthorized = await handleTasteFitRequest(
    post({ drink_ids: [ID_A] }),
    repository,
    anonymous,
  );
  assertEquals(unauthorized.status, 401);
  assertEquals(
    (await unauthorized.json()).error_code,
    "authorization_required",
  );

  const badIds = await handleTasteFitRequest(
    post({ drink_ids: ["not-a-uuid"] }),
    repository,
    signedIn,
  );
  assertEquals(badIds.status, 400);
  assertEquals((await badIds.json()).error_code, "drink_ids_invalid");

  // A whole list is judged in one call, up to the contract's limit.
  const many = await handleTasteFitRequest(
    post({ drink_ids: Array.from({ length: 400 }, () => ID_A) }),
    repository,
    signedIn,
  );
  assertEquals(many.status, 200);
  const tooMany = await handleTasteFitRequest(
    post({ drink_ids: Array.from({ length: 401 }, () => ID_A) }),
    repository,
    signedIn,
  );
  assertEquals(tooMany.status, 400);

  const inactive = await handleTasteFitRequest(
    post({ drink_ids: [ID_A] }),
    new FakeRepository([], [], "민지", false),
    signedIn,
  );
  assertEquals(inactive.status, 403);
  assertEquals((await inactive.json()).error_code, "active_account_required");

  const ok = await handleTasteFitRequest(
    post({ drink_ids: [ID_A] }),
    repository,
    signedIn,
  );
  assertEquals(ok.status, 200);
  const body = await ok.json();
  assertEquals(body.has_cards, false);
  assertEquals(body.verdicts.length, 1);
  const [product] = body.verdicts;
  assertEquals(Object.keys(product).sort(), [
    "badge",
    "drink_id",
    "facts",
    "gauges",
    "guessed",
    "headline",
    "rank",
    "sentence",
    "shown",
    "tags",
  ]);
  assertEquals(
    [
      product.drink_id,
      product.badge,
      product.tags,
      product.gauges,
      product.facts,
    ],
    [ID_A, "no_info", [], [], []],
  );
  assert(product.headline.includes("정보"), product.headline);
  assertSentence(product.sentence, null, "정보");
});

Deno.test("the store reads the reader's records from their answers and today's catalog, never from a card, and fails cleanly on a gateway page", async () => {
  const records = [
    {
      id: "record-new",
      created_at: "2026-11-16T00:00:00Z",
      questionnaire_version: "sensory-questionnaire-v2",
      alcohol_item_id: ID_A,
      answers: [
        {
          question_key: "sensory_revisit",
          selected_option_keys: ["revisit:wantAgain"],
        },
        {
          question_key: "sensory_palate_level",
          selected_option_keys: ["level:body:4:liked"],
        },
        {
          question_key: "sensory_nose_aroma",
          selected_option_keys: ["aroma:nose:oak:liked"],
        },
      ],
    },
    // Answered under a questionnaire without a reader: it says nothing.
    {
      id: "record-old",
      created_at: "2026-09-01T00:00:00Z",
      questionnaire_version: "sensory-questionnaire-v0",
      alcohol_item_id: ID_B,
      answers: [],
    },
  ];
  const urls: URL[] = [];
  const store = new SupabaseTasteFitRepository(
    "https://db.test",
    "service",
    (input) => {
      const url = new URL(String(input));
      urls.push(url);
      const table = url.pathname.split("/").at(-1);
      const rows = table === "drink_records"
        ? records
        : table === "alcohol_items"
        ? [{
          id: ID_A,
          name_ko: "시험 레드",
          name_en: null,
          abv_percent: 14,
          region_key: null,
          style_key: "red_wine",
          ingredient_keys: [],
          production_process_keys: [],
          grape_variety_keys: [],
          category: { category_key: "wine" },
        }]
        : [{ alcohol_item_id: ID_A, body: 4 }];
      return Promise.resolve(new Response(JSON.stringify(rows)));
    },
  );
  const read = await store.loadRecords("user");
  assertEquals(read.length, 1);
  const [{ answers, bottle }] = read;
  assertEquals(answers.revisit, "want_again");
  assertEquals(answers.gauges.map((g) => [g.axis, g.level, g.reaction]), [[
    "body",
    4,
    "liked",
  ]]);
  // The bottle is today's catalog row, and no card is read for what it says.
  assertEquals(bottle.levels.body?.level, 4);
  const [recordsUrl] = urls;
  assertEquals(recordsUrl.searchParams.get("order"), "created_at.asc,id.asc");
  assert(!recordsUrl.search.includes("semantic_snapshot"));
  // Only the bottle of the readable record is asked for.
  assertEquals(
    urls.filter((url) => url.pathname.endsWith("alcohol_items")).map((url) =>
      url.searchParams.get("id")
    ),
    [`in.(${ID_A})`],
  );

  const down = new SupabaseTasteFitRepository(
    "https://db.test",
    "service",
    () =>
      Promise.resolve(
        new Response("<html>Service Unavailable</html>", { status: 503 }),
      ),
  );
  let failure: unknown = null;
  try {
    await down.loadReader("user");
  } catch (error) {
    failure = error;
  }
  const { name, code, transient } = failure as {
    name?: string;
    code?: string;
    transient?: boolean;
  };
  assertEquals([name, code, transient], [
    "DatabaseError",
    "http_503",
    true,
  ]);
});

Deno.test("saving a drink keeps the verdict judged then, never one the app sends", async () => {
  const [balvenie] = await readProducts();
  const kept: [string, string, string | null][] = [];
  const saved = {
    save(user: string, drink: string, badge: TasteFitBadge | null) {
      kept.push([user, drink, badge]);
      return Promise.resolve();
    },
  };
  const post = (body: unknown) =>
    new Request("https://edge.test/save-drink", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(body),
    });
  const signedIn = () => Promise.resolve({ user_id: "user" });
  const withCards = new FakeRepository([BALVENIE_LIKED], [{
    ...balvenie,
    id: ID_A,
  }]);

  const ok = await handleSaveDrinkRequest(
    post({ drink_id: ID_A, fit_badge: "star" }),
    { fit: withCards, saved },
    signedIn,
  );
  assertEquals(ok.status, 204);
  const judged = await fitOfBottlesForUser(withCards, "user", [ID_A]);
  assertEquals(kept, [["user", ID_A, judged.verdicts[0].badge]]);

  // A member without a card has no verdict to keep.
  kept.length = 0;
  await handleSaveDrinkRequest(
    post({ drink_id: ID_A }),
    { fit: new FakeRepository([], [{ ...balvenie, id: ID_A }]), saved },
    signedIn,
  );
  assertEquals(kept, [["user", ID_A, null]]);

  // Nor is a guess one: only a verdict is checked against a later record.
  kept.length = 0;
  await handleSaveDrinkRequest(
    post({ drink_id: ID_B }),
    {
      fit: new FakeRepository(
        [recordOf(TAKJU, ["level:sweetness:4:liked", "level:body:5:liked"])],
        [rowOf(ID_B, DRY_RED)],
      ),
      saved,
    },
    signedIn,
  );
  assertEquals(kept, [["user", ID_B, null]]);

  const anonymous = await handleSaveDrinkRequest(
    post({ drink_id: ID_A }),
    { fit: withCards, saved },
    () => Promise.resolve(null),
  );
  assertEquals(anonymous.status, 401);
  const badId = await handleSaveDrinkRequest(
    post({ drink_id: "nope" }),
    { fit: withCards, saved },
    signedIn,
  );
  assertEquals(
    [badId.status, (await badId.json()).error_code],
    [404, "drink_not_found"],
  );
  const inactive = await handleSaveDrinkRequest(
    post({ drink_id: ID_A }),
    { fit: new FakeRepository([], [], "민지", false), saved },
    signedIn,
  );
  assertEquals(inactive.status, 403);
});

Deno.test("the saved drinks repository saves with the service role and words a refusal", async () => {
  const calls: [string, unknown][] = [];
  let answer: Response = new Response(null, { status: 204 });
  const repository = new SupabaseSavedDrinksRepository(
    "https://project.test",
    "service-key",
    ((input: string | URL | Request, init?: RequestInit) => {
      calls.push([String(input), JSON.parse(String(init?.body))]);
      return Promise.resolve(answer);
    }) as typeof fetch,
  );
  await repository.save("user", ID_A, "star");
  assertEquals(calls, [[
    "https://project.test/rest/v1/rpc/soolgyul_save_drink_for",
    { p_user_id: "user", p_drink_id: ID_A, p_fit_badge: "star" },
  ]]);
  answer = new Response(
    JSON.stringify({ code: "P0002", message: "drink_not_found" }),
    { status: 404 },
  );
  const refused = await repository.save("user", ID_A, null).then(
    () => null,
    (error) => error,
  );
  assertEquals(
    [refused?.status, refused?.code],
    [404, "drink_not_found"],
  );
});

/** The contract's Drink for [id], named after it. */
function drinkNamed(id: string): Drink {
  return {
    id,
    name: id,
    name_en: null,
    category: "whisky",
    category_key: "whisky",
    style_key: null,
    style_label: null,
    abv: null,
    country_code: null,
    region: null,
    photo_url: null,
  };
}

/** A catalog that answers every list with [ids] and keeps what it was asked. */
class FakeRowsCatalog implements FitRowsCatalog {
  readonly asked: unknown[][] = [];
  constructor(private readonly ids: string[]) {}
  search(
    query: string,
    offset: number,
    kind: string | null,
  ): Promise<SearchPage> {
    this.asked.push(["search", query, offset, kind]);
    return Promise.resolve({
      drinks: this.ids.map(drinkNamed),
      note: "비슷한 술이에요.",
      has_more: true,
    });
  }
  suggested(userId: string, kind: string | null): Promise<Drink[]> {
    this.asked.push(["suggested", userId, kind]);
    return Promise.resolve(this.ids.map(drinkNamed));
  }
  saved(userId: string, offset: number, kind: string | null) {
    this.asked.push(["saved", userId, offset, kind]);
    return Promise.resolve({ total: 7, drinks: this.ids.map(drinkNamed) });
  }
  lineup(key: string) {
    this.asked.push(["lineup", key]);
    return Promise.resolve(
      key === "whisky"
        ? {
          key,
          kind: "whisky",
          note: "가격대별 인기 술",
          drinks: this.ids.map(drinkNamed),
          bands: this.ids.map((_, at) => at === 0 ? "10to30" : "lt10"),
        }
        : null,
    );
  }
}

Deno.test("a lineup comes with every bottle judged or guessed: the judged best fit first, a bottle of another kind as a guess", async () => {
  const products = await readProducts();
  const whisky = products.find((p) => p.name_ko === "발베니 더블우드 12년")!;
  const wine = products.find((p) => p.name_ko === "몬테스 알파 시라")!;
  const repository = new FakeRepository([BALVENIE_LIKED], [
    { ...whisky, id: ID_A },
    { ...wine, id: ID_B },
  ]);
  const catalog = new FakeRowsCatalog([ID_B, ID_A]);
  const call = (body: unknown) =>
    handleTasteFitRequest(
      new Request("https://edge.test/functions/v1/taste-fit/lineup", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(body),
      }),
      repository,
      () => Promise.resolve({ user_id: "user" }),
      catalog,
    );

  const answered = await call({ key: "whisky" });
  assertEquals(answered.status, 200);
  const list = await answered.json();
  assertEquals([list.key, list.kind, list.note, list.has_cards], [
    "whisky",
    "whisky",
    "가격대별 인기 술",
    true,
  ]);
  // The bands the list has, cheapest first, and 상관없어요 last, which is
  // what is answered when none is asked.
  assertEquals(list.bands, [
    { key: "lt10", label: "1~10만원" },
    { key: "10to30", label: "10~30만원" },
    { key: "any", label: "상관없어요" },
  ]);
  assertEquals(list.band, "any");
  assertEquals(list.rows.map((row: FitListRow) => row.drink.id), [ID_A]);
  // A wine against a whisky record alone is a guess, never left unjudged.
  assertEquals(list.guess_rows.map((row: FitListRow) => row.drink.id), [ID_B]);
  assertEquals(list.guess_rows[0].verdict.guessed, true);
  assertEquals("unjudged_rows" in list, false);

  // One band: only its bottles.
  const banded = await (await call({ key: "whisky", band: "10to30" })).json();
  assertEquals(banded.band, "10to30");
  assertEquals(
    [...banded.rows, ...banded.guess_rows].map((row: FitListRow) =>
      row.drink.id
    ),
    [ID_B],
  );
  // A band the list does not have is every band.
  const other = await (await call({ key: "whisky", band: "100plus" })).json();
  assertEquals(
    [other.band, other.rows.length + other.guess_rows.length],
    ["any", 2],
  );

  const unknown = await call({ key: "no_such_list" });
  assertEquals([unknown.status, (await unknown.json()).error_code], [
    404,
    "lineup_not_found",
  ]);
  for (const body of [{}, { key: "" }, { key: 3 }, { key: "x".repeat(41) }]) {
    const refused = await call(body);
    assertEquals([refused.status, (await refused.json()).error_code], [
      400,
      "lineup_key_invalid",
    ]);
  }
  const badBand = await call({ key: "whisky", band: 3 });
  assertEquals([badBand.status, (await badBand.json()).error_code], [
    400,
    "lineup_band_invalid",
  ]);
});

Deno.test("the search, the suggestions and the saved list come with each drink's verdict, in the list's own order", async () => {
  const [balvenie] = await readProducts();
  const repository = new FakeRepository([BALVENIE_LIKED], [{
    ...balvenie,
    id: ID_A,
  }]);
  const catalog = new FakeRowsCatalog([ID_B, ID_A]);
  const signedIn = () => Promise.resolve({ user_id: "user" });
  const call = (path: string, init: RequestInit = { method: "POST" }) =>
    handleTasteFitRequest(
      new Request(`https://edge.test/functions/v1/taste-fit${path}`, {
        headers: { "Content-Type": "application/json" },
        ...init,
      }),
      repository,
      signedIn,
      catalog,
    );

  const searched = await call("/search", {
    method: "POST",
    body: JSON.stringify({ query: " 발베니 ", offset: 20 }),
  });
  assertEquals(searched.status, 200);
  const page = await searched.json();
  assertEquals(page.rows.map((row: FitListRow) => row.drink.id), [ID_B, ID_A]);
  assertEquals(page.rows[0].verdict.badge, "no_info");
  assertEquals([page.note, page.has_more, page.has_cards], [
    "비슷한 술이에요.",
    true,
    true,
  ]);

  const suggested = await (await call("/suggested", {
    method: "POST",
    body: "{}",
  })).json();
  assertEquals(suggested.rows.length, 2);

  const saved = await (await call("/saved?offset=30&kind=whisky", {
    method: "GET",
  })).json();
  assertEquals(saved.total, 7);
  assertEquals(catalog.asked, [
    ["search", "발베니", 20, null],
    ["suggested", "user", null],
    ["saved", "user", 30, "whisky"],
  ]);

  // Nothing typed searches nothing.
  const empty = await (await call("/search", {
    method: "POST",
    body: JSON.stringify({ query: "  " }),
  })).json();
  assertEquals(empty.rows, []);
  assertEquals(catalog.asked.length, 3);

  for (
    const [path, init, code] of [
      ["/saved?kind=beer", { method: "GET" }, "kind_invalid"],
      [
        "/search",
        { method: "POST", body: JSON.stringify({ query: "x".repeat(201) }) },
        "query_invalid",
      ],
    ] as [string, RequestInit, string][]
  ) {
    const refused = await call(path, init);
    assertEquals([refused.status, (await refused.json()).error_code], [
      400,
      code,
    ]);
  }
  assertEquals((await call("/saved", { method: "POST" })).status, 405);
});

Deno.test("a 주종 chip keeps the search and the 자주 찾는 술 to that 주종", async () => {
  const catalog = new FakeRowsCatalog([ID_A]);
  const call = (path: string, init: RequestInit) =>
    handleTasteFitRequest(
      new Request(`https://edge.test/functions/v1/taste-fit${path}`, {
        headers: { "Content-Type": "application/json" },
        ...init,
      }),
      new FakeRepository([BALVENIE_LIKED], []),
      () => Promise.resolve({ user_id: "user" }),
      catalog,
    );

  for (
    const init of [
      { body: JSON.stringify({ query: "발베니", kind: "whisky" }) },
      { body: JSON.stringify({ kind: "sake" }) },
      // An app before the chips: no 주종, and a body the list never read.
      { body: "{}" },
      { body: "" },
    ]
  ) {
    const path = init.body.includes("query") ? "/search" : "/suggested";
    const answered = await call(path, { method: "POST", ...init });
    assertEquals(answered.status, 200);
    await answered.body?.cancel();
  }
  assertEquals(catalog.asked, [
    ["search", "발베니", 0, "whisky"],
    ["suggested", "user", "sake"],
    ["suggested", "user", null],
    ["suggested", "user", null],
  ]);

  for (
    const [path, body] of [
      ["/search", { query: "발베니", kind: "beer" }],
      ["/suggested", { kind: "beer" }],
      ["/suggested", { kind: 3 }],
    ] as [string, unknown][]
  ) {
    const refused = await call(path, {
      method: "POST",
      body: JSON.stringify(body),
    });
    assertEquals([refused.status, (await refused.json()).error_code], [
      400,
      "kind_invalid",
    ]);
  }
});

/** A whisky recorded under the first questionnaire, as such records were stored. */
const V1_WHISKY_KEYS = [
  "revisit:wantAgain",
  "notice:aroma:vanilla",
  "notice:aroma:oak",
  "reaction:aroma:vanilla:liked",
  "reaction:aroma:oak:liked",
  "reaction:aroma:smoke:disliked",
  "reaction:taste:sweetness:liked",
  "reason:taste:sweetness:liked:gentle",
  "reaction:taste:bitterness:liked",
  "reaction:taste:acidity:fine",
  "notice:mouthfeel:light",
  "reaction:mouthfeel:light:liked",
  "reaction:mouthfeel:warmth:fine",
  "reaction:mouthfeel:smooth:liked",
  "finish:pleasantLength",
  "finish:aromaEcho",
];

function v1RecordOf(
  bottle: Bottle,
  keys: string[],
  product = productOf(bottle),
) {
  const { answers, bottle: read } = readRecord(
    buildV1SensoryRecord(
      "v1",
      [{
        question_key: "sensory",
        selected_option_keys: keys,
        free_text: null,
      }],
      product,
    ),
  );
  return { answers, bottle: read };
}

Deno.test("a record of the first questionnaire is read: the aromas and revisit as said, a taste at the step its word names", () => {
  const { answers } = v1RecordOf(BALVENIE, V1_WHISKY_KEYS);
  assertEquals(answers.revisit, "want_again");
  assertEquals(answers.aromas.map((a) => [a.aroma, a.reaction]), [
    ["oak", "liked"],
    ["smoke", "burden"],
    ["vanilla", "liked"],
  ]);
  // 은은하게 좋았던 단맛 is step 2, 가벼웠어요 is body 2, 기분 좋게 이어진 끝 is
  // length 4; 쓴맛, 열감, 매끄러움 and 적당했어요 have no gauge and say nothing.
  assertEquals(
    answers.gauges.map((g) => [g.axis, g.level, g.reaction, g.stepless]),
    [
      ["sweetness", 2, "liked", undefined],
      ["body", 2, "liked", undefined],
      ["finish_length", 4, "liked", undefined],
    ],
  );
  // A kind it is judged against now has preferences, as with a new record.
  const preferences = preferencesFromRecords([
    v1RecordOf(BALVENIE, V1_WHISKY_KEYS),
  ]);
  assertEquals([...preferences.keys()].length, 1);
  const verdict = badgeForBottle(fit(GLENFIDDICH), preferences);
  assert(verdict.badge !== "no_info", verdict.badge);
});

Deno.test("a first-questionnaire answer without a step counts only where the bottle has its own number", () => {
  const keys = ["revisit:wantAgain", "reaction:taste:sweetness:liked"];
  const [line] = v1RecordOf(BALVENIE, keys).answers.gauges;
  assertEquals([line.axis, line.stepless], ["sweetness", true]);
  // The bottle's own sweetness places it.
  const own = preferencesFromRecords([v1RecordOf(BALVENIE, keys)]);
  const ownSweet = [...own.values()][0].tastes.filter((t) =>
    t.axis === "sweetness" && t.weight === 1
  );
  assertEquals(ownSweet.map((t) => t.level), [4]);
  // Only the kind's number: the answer says nothing, and no step is made up.
  const kindOnly = {
    ...productOf(BALVENIE),
    levelSources: Object.fromEntries(
      Object.keys(BALVENIE.levels).map((dimension) => [dimension, 4]),
    ),
  };
  const guessed = preferencesFromRecords([
    v1RecordOf(BALVENIE, keys, kindOnly),
  ]);
  assertEquals(
    [...guessed.values()][0].tastes.filter((t) => t.weight === 1),
    [],
  );
});

Deno.test("every questionnaire records were saved under keeps a reader", () => {
  // A questionnaire that changes adds its version here and its reader in
  // RECORD_BUILDERS; a reader removed leaves records counting for nothing.
  const saved = [
    "sensory-questionnaire-v1",
    "sensory-questionnaire-v2",
    SENSORY_QUESTIONNAIRE_VERSION,
  ];
  for (const version of saved) {
    assert(Object.hasOwn(RECORD_BUILDERS, version), version);
  }
});

const VISITOR_RESULT = "33333333-3333-4333-8333-333333333333";
const VISITOR_SESSION = "visitor-session-1";
const TICKET_SECRET = "s".repeat(40);
const [ID_C, ID_D, ID_E, ID_F] = [
  "44444444-4444-4444-8444-444444444444",
  "55555555-5555-4555-8555-555555555555",
  "66666666-6666-4666-8666-666666666666",
  "77777777-7777-4777-8777-777777777777",
];

/** The card's conversion ticket, signed [daysAgo] days back for a week. */
async function visitorTicket(
  resultId = VISITOR_RESULT,
  daysAgo = 0,
): Promise<string> {
  const signedAt = new Date(Date.now() - daysAgo * 24 * 60 * 60 * 1000);
  const signer = new HmacConversionTokenSigner(
    TICKET_SECRET,
    "k1",
    7 * 24 * 60 * 60,
    () => signedAt,
  );
  const issued = await signer.issue({
    result_id: resultId,
    snapshot_ref: "snapshot",
    anonymous_session_digest: await anonymousSessionDigest(VISITOR_SESSION),
  });
  return issued.token;
}

/** A store with the visitor's one card and the whisky lists of two bands. */
class FakeVisitorStore implements VisitorRankingStore {
  constructor(
    private readonly card: { kind: string; record: RecordForFit } | null,
    private readonly listed: BandDrink[],
  ) {}
  cardRecord(resultId: string) {
    return Promise.resolve(resultId === VISITOR_RESULT ? this.card : null);
  }
  bandDrinks(kind: string) {
    return Promise.resolve(
      this.listed.filter((row) => row.drink.category_key === kind),
    );
  }
}

const WHISKY_LISTS: BandDrink[] = [
  { band: "lt10", drink: drinkNamed(ID_D) },
  { band: "lt10", drink: drinkNamed(ID_C) },
  { band: "10to30", drink: drinkNamed(ID_E) },
  { band: "10to30", drink: drinkNamed(ID_F) },
];

function visitorCall(
  body: unknown,
  store = new FakeVisitorStore(
    { kind: "whisky", record: BALVENIE_LIKED },
    WHISKY_LISTS,
  ),
  products = [
    rowOf(ID_C, GLENFIDDICH),
    rowOf(ID_D, LAPHROAIG),
    rowOf(ID_E, MACALLAN),
    rowOf(ID_F, ARDBEG),
  ],
) {
  return handleTasteFitRequest(
    new Request("https://edge.test/functions/v1/taste-fit/visitor", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(body),
    }),
    new FakeRepository([], products),
    // A visitor is never asked to sign in.
    () => Promise.reject(new Error("no sign-in on the visitor's route")),
    undefined,
    undefined,
    {
      store,
      signer: new HmacConversionTokenSigner(TICKET_SECRET, "k1", 60),
    },
  );
}

Deno.test("visitor search verifies tickets, refuses other kinds and returns the first judged bottle on a retry", async () => {
  const ticket = await visitorTicket();
  let saved: FitListRow | undefined;
  let updates = 0;
  const ask = (id: string, token = ticket) =>
    handleTasteFitRequest(
      new Request("https://edge.test/functions/v1/taste-fit/visitor-search", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          result_id: VISITOR_RESULT,
          anonymous_session_id: VISITOR_SESSION,
          conversion_token: token,
          with_search: true,
          action: "judge",
          drink_id: id,
        }),
      }),
      new FakeRepository([], [rowOf(ID_C, GLENFIDDICH)]),
      () => Promise.reject(new Error("no sign-in")),
      undefined,
      undefined,
      {
        signer: new HmacConversionTokenSigner(TICKET_SECRET, "k1", 60),
        store: new FakeVisitorStore(
          { kind: "whisky", record: BALVENIE_LIKED },
          [],
        ),
        search: {
          drink: (id) =>
            Promise.resolve({
              ...drinkNamed(id),
              category_key: id === ID_D ? "wine" : "whisky",
            }),
          update: (_result, _action, _group, row) => {
            updates++;
            saved ??= row;
            return Promise.resolve({
              with_search: true,
              rows: saved ? [saved] : [],
            });
          },
        },
      },
    );
  assert((await ask(ID_C, await visitorTicket(ID_A))).status >= 400);
  assertEquals((await ask("x")).status, 400);
  assertEquals(updates, 0);
  assertEquals((await ask(ID_D)).status, 400);
  assertEquals(saved, undefined);
  const first = await ask(ID_C);
  assertEquals(first.status, 200);
  const state = await first.json();
  assertEquals(state.rows[0].verdict.drink_id, ID_C);
  assertEquals(await (await ask(ID_E)).json(), state);
});

Deno.test("a web visitor is offered the bands their drink's lists have, and picks one to see its bottles ranked by fit", async () => {
  const ticket = await visitorTicket();
  const asked = (band?: string | null) =>
    visitorCall({
      result_id: VISITOR_RESULT,
      anonymous_session_id: VISITOR_SESSION,
      conversion_token: ticket,
      ...(band === undefined ? {} : { band }),
    });

  const offered = await asked();
  assertEquals(offered.status, 200);
  // Only the bands with a list, cheapest first, and 상관없어요 last; the
  // ranking opens on 1~10만원.
  assertEquals(await offered.json(), {
    kind: "whisky",
    bands: [
      { key: "lt10", label: "1~10만원" },
      { key: "10to30", label: "10~30만원" },
      { key: "any", label: "상관없어요" },
    ],
    opening_band: "lt10",
    band: null,
    rows: [],
  });

  const cheap = await (await asked("lt10")).json();
  assertEquals(cheap.band, "lt10");
  // The sweet, unpeated malt like the liked 발베니 first, though the list
  // names the peated one first; the peated one, no 딱 맞음, still takes a
  // place, so the web has every place to show.
  assertEquals(cheap.rows.map((row: FitListRow) => row.drink.id), [
    ID_C,
    ID_D,
  ]);
  assertEquals(cheap.rows[0].verdict.badge, "star");
  assertNotEquals(cheap.rows[1].verdict.badge, "star");
  assertEquals(cheap.rows[0].verdict.sentence.includes("민지"), false);

  // 상관없어요 takes both lists, best first.
  const any = await (await asked("any")).json();
  assertEquals(any.rows.length, 4);
  const ranks = any.rows.map((row: FitListRow) => row.verdict.rank);
  assertEquals(ranks, [...ranks].sort((a: number, b: number) => a - b));

  const noList = await asked("30to100");
  assertEquals([noList.status, (await noList.json()).error_code], [
    400,
    "band_invalid",
  ]);
});

Deno.test("a visitor may ask for another 주종 than the card's: its own bands, and its bottles guessed from the one record", async () => {
  const ticket = await visitorTicket();
  const RED = { ...drinkNamed(ID_C), category_key: "wine" } as Drink;
  const asked = async (more: Record<string, unknown>) =>
    await (await visitorCall(
      {
        result_id: VISITOR_RESULT,
        anonymous_session_id: VISITOR_SESSION,
        conversion_token: ticket,
        ...more,
      },
      new FakeVisitorStore(
        { kind: "whisky", record: BALVENIE_LIKED },
        [...WHISKY_LISTS, { band: "30to100", drink: RED }],
      ),
      [rowOf(ID_C, DRY_RED)],
    )).json();

  const wine = await asked({ kind: "wine" });
  assertEquals(wine.kind, "wine");
  assertEquals(wine.bands.map((band: { key: string }) => band.key), [
    "30to100",
    "any",
  ]);
  const listed = await asked({ kind: "wine", band: "any" });
  assertEquals(
    listed.rows.every((row: FitListRow) => row.drink.id === ID_C),
    true,
  );
  assertEquals((await asked({ kind: null })).kind, "whisky");
});

Deno.test("under one badge the visitor's ranking puts a bottle judged from the record before one it can only guess at", async () => {
  const wineNamed = (id: string, red = false): Drink => ({
    ...drinkNamed(id),
    category: red ? "red_wine" : "white_wine",
    category_key: "wine",
  });
  // A visitor who recorded a white: the list names a red first, one as
  // sharp among reds as the white was among whites, and as a guess it comes
  // closer by its count than the other white does as judged.
  const sharpRed = {
    ...DRY_RED,
    name: "산뜻한 레드",
    levels: { ...DRY_RED.levels, acidity: 4 },
  };
  const answer = await visitorCall(
    {
      result_id: VISITOR_RESULT,
      anonymous_session_id: VISITOR_SESSION,
      conversion_token: await visitorTicket(),
      band: "lt10",
    },
    new FakeVisitorStore(
      { kind: "wine", record: plainRecordOf(DRY_WHITE) },
      [ID_C, ID_D, ID_E, ID_F].map((id) => ({
        band: "lt10",
        drink: wineNamed(id, id === ID_C),
      })),
    ),
    [
      rowOf(ID_C, sharpRed),
      rowOf(ID_D, OAKED_WHITE),
      rowOf(ID_E, SWEET_WHITE),
      rowOf(ID_F, DRY_WHITE),
    ],
  );
  const rows: FitListRow[] = (await answer.json()).rows;
  // The white wanted again, the white judged 무난, the red guessed 무난, and
  // last the white that lies far.
  assertEquals(rows.map((row) => row.drink.id), [ID_F, ID_D, ID_C, ID_E]);
  assertEquals(
    rows.map((row) => [row.verdict.badge, row.verdict.guessed]),
    [["star", false], ["neutral", false], ["neutral", true], [
      "unfamiliar",
      false,
    ]],
  );
  assert(rows[2].verdict.rank < rows[1].verdict.rank);
});

Deno.test("the visitor's ranking needs the ticket of that card and session, within its week", async () => {
  const body = async (overrides: Record<string, unknown>) => ({
    result_id: VISITOR_RESULT,
    anonymous_session_id: VISITOR_SESSION,
    conversion_token: await visitorTicket(),
    ...overrides,
  });
  const refused = async (overrides: Record<string, unknown>) => {
    const answer = await visitorCall(await body(overrides));
    return [answer.status, (await answer.json()).error_code];
  };
  assertEquals(await refused({ anonymous_session_id: "someone-else" }), [
    403,
    "conversion_token_claim_mismatch",
  ]);
  assertEquals(
    await refused({ conversion_token: await visitorTicket(ID_A) }),
    [403, "conversion_token_claim_mismatch"],
  );
  assertEquals(
    await refused({ conversion_token: await visitorTicket(VISITOR_RESULT, 8) }),
    [410, "anonymous_result_expired"],
  );
  assertEquals(await refused({ conversion_token: "a.b.c" }), [
    400,
    "conversion_token_malformed",
  ]);
  for (
    const overrides of [
      { result_id: "not-a-uuid" },
      { anonymous_session_id: "" },
      { conversion_token: undefined },
      { band: 3 },
      { kind: "beer" },
      { kind: "toString" },
    ]
  ) {
    assertEquals(await refused(overrides), [
      400,
      "visitor_ranking_request_invalid",
    ]);
  }
});

Deno.test("a visitor's card with no record that reads is not found, and a drink without lists has no bands", async () => {
  const ticket = await visitorTicket();
  const request = {
    result_id: VISITOR_RESULT,
    anonymous_session_id: VISITOR_SESSION,
    conversion_token: ticket,
  };
  const gone = await visitorCall(request, new FakeVisitorStore(null, []));
  assertEquals([gone.status, (await gone.json()).error_code], [
    404,
    "result_not_found",
  ]);
  const takju = await visitorCall(
    request,
    new FakeVisitorStore(
      { kind: "korean_traditional", record: BALVENIE_LIKED },
      WHISKY_LISTS,
    ),
  );
  assertEquals((await takju.json()).bands, []);
});

Deno.test("a wine of a kind no group names is a side of 와인: guessed from the other wines, and judged once the reader records one", () => {
  const GLUHWEIN = wine("글루바인", "flavored_wine", {
    sweetness: 4,
    acidity: 2,
    astringency: 2,
    body: 3,
  }, ["spice", "berry"]);
  const NO_KIND: Bottle = {
    ...DRY_RED,
    name: "종류가 비어 있는 와인",
    style_key: null as unknown as string,
  };
  const red = [plainRecordOf(DRY_RED)];
  for (const bottle of [GLUHWEIN, NO_KIND]) {
    const verdict = verdictOf(bottle, red);
    assertEquals(
      [verdict.unjudged, verdict.guess?.side, verdict.guess?.from],
      [undefined, "plain", ["와인"]],
      bottle.name,
    );
  }
  // Held against the red on what crosses. The shipped count names no
  // flavoured wines, so here it is read among all wine: sweet where the red
  // was dry (the next test reads it among its own kind).
  assertEquals(saidOf(verdictOf(GLUHWEIN, red)), [
    "무난할 것 같아요",
    "와인 중에서도 단맛이 또렷한 편이에요. " +
    "평소 좋아하시는 단맛이 적은 와인과는 조금 다른 특징을 갖고 있어요.",
  ]);
  // A record of one judges the next, and is a record of a wine for a red.
  const mulled = [plainRecordOf(GLUHWEIN)];
  const next = verdictOf({ ...GLUHWEIN, name: "다른 글루바인" }, mulled);
  assertEquals([next.unjudged, next.guess], [undefined, undefined]);
  assertEquals(verdictOf(DRY_RED, mulled).guess?.from, ["와인"]);
  // A reader with no record is still told so.
  assertEquals(verdictOf(GLUHWEIN, []).unjudged, "no_record");
});

Deno.test("a flavoured wine is held by where it stands among flavoured wines: the usual one is not strange for being sweet for a wine", () => {
  // The night's count as it stood on 2026-12-21: two reds in three on the
  // driest step, and the 49 flavoured wines named under the wine category,
  // too few for a count of their own.
  const count = structuredClone(shippedSpreads) as unknown as {
    kinds: Record<string, {
      levels: Record<string, number[]>;
      named: { kinds: Record<string, unknown> };
    }>;
  };
  count.kinds.red_wine.levels.sweetness = [16500, 7500, 1000, 50, 20];
  const dryRed = [plainRecordOf(DRY_RED)];
  const sangria = (sweetness: number) =>
    wine(`상그리아 단맛 ${sweetness}`, "flavored_wine", {
      sweetness,
      acidity: 3,
      astringency: 1,
      body: 2,
    }, ["lemon_lime"]);
  const sideOf = (bottle: Bottle) => verdictOf(bottle, dryRed).guess?.side;
  try {
    // Read among all wine, the commonest flavoured wine stands where three
    // wines in a hundred do, and is strange to a reader of a dry red for
    // being of its kind.
    assert(useKindSpreads(count));
    assertEquals(sideOf(sangria(4)), "different");
    // Read among flavoured wines it is the usual bottle, and only the
    // sweetest of them stands far from where the red stood among reds.
    count.kinds.wine.named.kinds.flavored_wine = {
      bottles: 49,
      levels: {
        sweetness: [3, 3, 19, 22, 2],
        acidity: [2, 15, 17, 15, 0],
        body: [5, 29, 5, 9, 0],
      },
      aromas: {},
    };
    assert(useKindSpreads(count));
    assertEquals(sideOf(sangria(4)), "plain");
    assertEquals(sideOf(sangria(5)), "different");
    assertEquals(saidOf(verdictOf(sangria(5), dryRed)), [
      "낯설 것 같아요",
      "와인 중에서도 단맛이 또렷한 편이에요. " +
      "평소 좋아하시는 단맛이 적은 와인과는 다르지만, " +
      "좋아하시는 적당한 산미는 갖추고 있어요.",
    ]);
  } finally {
    useKindSpreads(null);
  }
});

/** The strength a guess holds the bottle on, alike or unlike, and whether the reader said it. */
const strengthHeld = (bottle: Bottle, records: RecordForFit[]) => {
  const { held } = lentTo(bottle, records);
  const of = (ties: typeof held.alike, side: string) =>
    ties.flatMap((tie) =>
      tie.reason && "axis" in tie.reason && tie.reason.axis === "alcohol"
        ? [[side, tie.unsaid === true] as const]
        : []
    );
  return [...of(held.alike, "alike"), ...of(held.unlike, "unlike")];
};

Deno.test("between two distilled drinks the strength crosses by its own number, as a thing the reader never said", () => {
  const strong = [plainRecordOf(soju("화요 41", 41))];
  // Within a few points of the soju the reader took well, a whisky is alike
  // in strength; far above it, unlike; between the two, neither.
  assertEquals(strengthHeld(maltAt(43), strong), [["alike", true]]);
  assertEquals(strengthHeld(maltAt(46), strong), []);
  assertEquals(strengthHeld(maltAt(53), strong), [["unlike", true]]);
  // The other way round a soju is held against the whisky the same way.
  const malt = [plainRecordOf(maltAt(43))];
  assertEquals(strengthHeld(soju("소주 40도", 40), malt), [["alike", true]]);
  assertEquals(strengthHeld(soju("소주 17도", 17), malt), [["unlike", true]]);
  // What is unlike keeps a bottle from 잘 맞을 것 같아요 and does not make
  // it 낯설 것 같아요: the reader never said the strength was what they
  // liked.
  assertEquals(verdictOf(maltAt(53), strong).guess?.side, "plain");
  // Every whisky is far stronger than a 17% soju: the weakest whiskies are
  // of their kind and no more, and a strong one still differs.
  const mild = [plainRecordOf(soju("순한 소주", 17))];
  assertEquals(strengthHeld(maltAt(40), mild), []);
  assertEquals(strengthHeld(maltAt(60), mild), [["unlike", true]]);
  // A reader who marked the soju's 바디 said how its strength sat with
  // them, and the strength of that bottle says nothing more.
  const heavy = [
    recordOf(soju("화요 41", 41), [
      "revisit:wantAgain",
      "level:sweetness:3:liked",
      "level:body:4:disliked",
    ]),
  ];
  assertEquals(strengthHeld(maltAt(43), heavy), []);
  // A brewed drink is held on no strength, from a spirit or to one.
  assertEquals(strengthHeld(TAKJU, strong), []);
  assertEquals(strengthHeld(maltAt(43), [plainRecordOf(DRY_RED)]), []);
});

Deno.test("a spirit far stronger than half its kind and than anything the reader recorded is 낯설 것 같아요", () => {
  const red = [plainRecordOf(DRY_RED)];
  // A cask-strength malt and a soju of over fifty, for a reader of a wine.
  for (const bottle of [maltAt(57), soju("소주 53도", 53)]) {
    const verdict = verdictOf(bottle, red);
    assertEquals(
      [verdict.badge, verdict.guess?.side],
      ["unfamiliar", "different"],
      bottle.name,
    );
    // No sentence names a strength yet: the side's stand-in line.
    assertEquals(
      saidOf(verdict),
      ["낯설 것 같아요", "평소 좋아하시는 스타일과는 다른 특징을 갖고 있어요."],
      bottle.name,
    );
  }
  // A spirit of its kind's usual strength is not strange for being a spirit.
  for (const bottle of [maltAt(43), maltAt(46), soju("소주 25도", 25)]) {
    assertEquals(verdictOf(bottle, red).guess?.side, "plain", bottle.name);
  }
  // A reader of a soju at 41% has not met 57% either.
  const strong = [plainRecordOf(soju("화요 41", 41))];
  assertEquals(lentTo(maltAt(57), strong).unmetStrength, true);
  assertEquals(verdictOf(maltAt(57), strong).guess?.side, "different");
  // One who recorded a spirit nearly as strong has, whether or not they
  // would have that bottle again.
  for (const revisit of ["revisit:wantAgain", "revisit:doNotWantAgain"]) {
    const bottle = soju("센 소주", 53);
    const met = [recordOf(bottle, [revisit, ...gaugesLiked(bottle)])];
    assertEquals(lentTo(maltAt(57), met).unmetStrength, false, revisit);
  }
});
