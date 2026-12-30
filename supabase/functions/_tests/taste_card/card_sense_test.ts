// A card does not say two things that cannot both be so: its tags, its one
// line, its two reason sections and 다음 방향 are checked against each other.
import "../dictionary_help_fixture.ts";
import "../producer_styles_fixture.ts";
import { grapeByKey } from "../../_shared/record_reading/dictionary/dictionary.ts";
import { grapesOfWine } from "../../_shared/record_reading/dictionary/wine_label.ts";
import { kindOfStyle } from "../../_shared/record_reading/facts/kind_of_style.ts";
import { wordTerm } from "../../_shared/taste_card/writing/help_balloons.ts";
import { findEvidence } from "../../_shared/taste_card/evidence/evidence.ts";
import { readRecord } from "../../_shared/record_reading/read_record.ts";
import type { SensoryProduct } from "../../_shared/record_reading/record/sensory_record.ts";
import { josa } from "../../_shared/korean.ts";
import { writeCard } from "../../_shared/taste_card/writing/card_text.ts";
import { thing } from "../../_shared/taste_card/writing/reason_glass.ts";
import { actAfter } from "../../_shared/taste_card/writing/reason_taste.ts";
import { titleName } from "../../_shared/taste_card/writing/reason_words.ts";
import type { GaugeAxis } from "../../_shared/record_reading/facts/facts.ts";
import { namedByPlace } from "../../_shared/taste_card/writing/reason_causes.ts";
import { assert, same as equal } from "../helpers/assert.ts";
import { recordFrom } from "../helpers/card_fixture_record.ts";

function bottle(
  category: SensoryProduct["category"],
  styleKey: string,
  more: Partial<SensoryProduct> = {},
): SensoryProduct {
  return {
    name: "시험",
    category,
    styleKey,
    abv: null,
    levels: {},
    descriptors: [],
    ...more,
  };
}

const RED = bottle("wine", "red_wine");
const MALT = bottle("whisky", "single_malt_whisky");
const BURGUNDY = bottle("wine", "red_wine", {
  abv: 13,
  regionKey: "fr_bourgogne",
  grapeVarietyKeys: ["pinot_noir"],
});
const BAROLO = bottle("wine", "red_wine", {
  abv: 14,
  regionKey: "it_barolo",
  grapeVarietyKeys: ["nebbiolo"],
});

const card = (keys: string[], product: SensoryProduct) =>
  writeCard(recordFrom("sense", keys, product));
const plain = (text: string) => text.replaceAll("**", "");
const textOf = (sections: { text: string }[]) =>
  plain(sections.map((s) => s.text).join("\n"));

Deno.test("card sense: what was missed is not named by a word that praises it, nor said to weigh", () => {
  const none = card(["level:sweetness:1:disliked"], RED);
  equal([none.summary, none.tags], [
    "단맛이 거의 없어 조금 아쉬웠어요.",
    [{ label: "단맛없음", kind: "burden" }],
  ]);
  const middle = card(
    ["level:body:5:liked", "level:finish_length:3:disliked"],
    RED,
  );
  equal(
    middle.summary,
    "묵직한 바디감은 잘 맞았지만, 애매한 여운은 조금 아쉬웠어요.",
  );
  assert(
    middle.tags.some((t) => t.label === "애매한여운"),
    JSON.stringify(middle.tags),
  );
  // What weighed and what was missed take their own endings.
  const both = card(
    [
      "level:acidity:4:liked",
      "level:body:5:disliked",
      "level:finish_length:1:disliked",
    ],
    RED,
  );
  equal(
    both.summary,
    "높은 산미는 잘 맞았지만, 묵직한 바디감은 부담스러웠고, 짧은 여운은 조금 아쉬웠어요.",
  );
});

Deno.test("card sense: a minded aroma is read back as minded, and its reason only says where it comes from (2026-12-01)", () => {
  const minded = card(
    ["level:body:4:liked", "aroma:nose:pear:disliked"],
    BURGUNDY,
  );
  // The answer says it was minded, not that it was faint.
  assert(
    minded.summary.endsWith("배 향은 조금 아쉬웠어요.") &&
      !minded.summary.includes("옅은"),
    minded.summary,
  );
  assert(
    minded.tags.some((t) => t.label === "배향"),
    JSON.stringify(minded.tags),
  );
  // Any aroma: no step was answered, so nothing says it weighed.
  const oak = card(
    ["aroma:nose:oak:disliked"],
    bottle("wine", "red_wine", {
      abv: 13.5,
      regionKey: "fr_saint_julien",
      grapeVarietyKeys: ["cabernet_sauvignon", "merlot"],
    }),
  );
  equal(oak.summary, "오크 향은 조금 아쉬웠어요.");
  // One sentence: where it comes from, nothing of how it sat in the glass.
  for (const line of textOf(minded.burden).split("\n\n")) {
    equal(line.split(". ").length, 1, line);
  }
});

Deno.test("card sense: a reason is not told by what the reader put on the other side", () => {
  // The sweetness that was liked is not what made the weight that was minded.
  const heavy = card(
    ["level:sweetness:5:liked", "level:body:5:disliked"],
    RED,
  );
  assert(!textOf(heavy.burden).includes("단맛"), textOf(heavy.burden));
  // Nor is the weight that was minded what made the sweetness that was liked.
  assert(!textOf(heavy.positive).includes("바디감"), textOf(heavy.positive));
  // An aroma that was minded is not what made the sweetness that was liked.
  const melon = card(
    ["level:sweetness:5:liked", "aroma:nose:melon:disliked"],
    bottle("sake", "junmai_ginjo"),
  );
  assert(!textOf(melon.positive).includes("멜론"), textOf(melon.positive));
});

Deno.test("card sense: what held in the glass is one plain clause", () => {
  const sweet = card(
    ["level:sweetness:5:liked", "level:body:5:liked"],
    RED,
  );
  const text = textOf(sweet.positive);
  assert(!/함께 있어|덕분에|탓에/.test(text), text);
  assert(
    /입안을 묵직하게 감싸는 질감이 단맛을 한층 크게 느끼게 해서,/.test(text),
    text,
  );
  // A kind's own tendency is named as what it is, never as bubbles.
  equal(thing("kind:single_malt_whisky:sweetness:low")?.[1], "단맛");
  equal(thing("kind:sparkling_wine")?.[0], "탄산");
  const soft = card(["level:finish_length:1:liked"], MALT);
  assert(!textOf(soft.positive).includes("탄산"), textOf(soft.positive));
});

Deno.test("card sense: a particle after a label in brackets follows the word before the bracket", () => {
  equal(josa("**새 오크통**(Virgin Oak){을}"), "**새 오크통**(Virgin Oak)을");
  equal(
    josa("**셰리 캐스크**(Sherry Cask){을}"),
    "**셰리 캐스크**(Sherry Cask)를",
  );
  equal(josa("프룬(건자두) 향{이}"), "프룬(건자두) 향이");
});

Deno.test("card sense: a section's subtitle lists its answers in two words each", () => {
  // A low tannin read for the bottle has a line of its own.
  const liked = card(
    ["level:tannin:2:liked", "aroma:nose:cherry:liked"],
    { ...RED, levels: { astringency: 2 } },
  );
  // In the order of the lines under it.
  equal(liked.positive.map((p) => p.answer), ["체리 향, 낮은 타닌"]);
  const minded = card(
    ["level:body:5:disliked", "level:tannin:5:disliked"],
    { ...RED, levels: { body: 5, astringency: 5 } },
  );
  equal(minded.burden.map((p) => p.answer), ["묵직한 바디감, 높은 타닌"]);
});

Deno.test("card sense: the subtitle alone calls the first two steps by one name; a tag and a sentence tell them apart", () => {
  const SPARKLING = bottle("wine", "sparkling_wine");
  const TAKJU = bottle("korean_traditional", "takju");
  // The subtitle's name, whether or not the bottle gives the answer a line.
  const named = (key: string, product: SensoryProduct) => {
    const c = card([key], product);
    const [, axis, level, felt] = key.split(":");
    return [
      titleName(
        axis as GaugeAxis,
        Number(level),
        product.category,
        felt === "disliked",
      ),
      c.tags[0]?.label,
      c.summary,
    ];
  };
  equal(named("level:sweetness:1:liked", RED), [
    "옅은 단맛",
    "단맛없음",
    "단맛 없는 깔끔함이 기분 좋게 잘 맞았어요.",
  ]);
  equal(named("level:sweetness:2:liked", RED), [
    "옅은 단맛",
    "적은단맛",
    "적은 단맛이 기분 좋게 잘 맞았어요.",
  ]);
  equal(named("level:sweetness:1:disliked", RED), [
    "옅은 단맛",
    "단맛없음",
    "단맛이 거의 없어 조금 아쉬웠어요.",
  ]);
  for (const step of [1, 2]) {
    equal(named(`level:tannin:${step}:liked`, RED)[0], "낮은 타닌");
    equal(named(`level:spice:${step}:liked`, MALT)[0], "약한 알싸함");
    // 젠틀 is a little of it: a sparkling wine has bubbles.
    equal(named(`level:sparkling:${step}:liked`, SPARKLING)[0], "약한 탄산");
    equal(
      named(`level:finish_character:${step}:disliked`, RED)[0],
      "옅은 끝맛",
    );
  }
  // 무탄산 and 논피트 say there is none.
  equal(named("level:sparkling:1:liked", TAKJU)[0], "탄산 없음");
  equal(named("level:sparkling:1:disliked", TAKJU)[0], "탄산 없음");
  equal(named("level:sparkling:2:liked", TAKJU)[0], "약한 탄산");
  equal(named("level:peat:1:liked", MALT)[0], "피트 향 없음");
  equal(named("level:peat:2:liked", MALT)[0], "옅은 피트 향");
  // The sentence under the subtitle says what was answered.
  const dry = card(["level:sweetness:1:liked"], BURGUNDY);
  assert(
    plain(dry.positive[0].text).includes("단맛이 거의 없는 건"),
    dry.positive[0].text,
  );
});

Deno.test("card sense: the wording the review returned (2026-11-24)", () => {
  // A strength is high for its kind, in two words.
  equal(thing("abv:14.5")?.[0], "비교적 높은 도수");
  // 온기 alone at the head of a sentence reads cut off.
  equal(
    actAfter("", "도수에서 나와서", "그 온기가 향과 맛을 실어 줘요", []),
    "따뜻한 온기가 향과 맛을 실어 줘요",
  );
  // 깔끔 is not said twice in the one line.
  const clean = card(
    ["level:sweetness:1:liked", "level:finish_character:1:liked"],
    RED,
  );
  assert(
    clean.summary.includes("단맛 없는 담백함") &&
      clean.summary.includes("깔끔한 끝맛"),
    clean.summary,
  );
  equal(
    card(["level:sweetness:1:liked"], RED).summary,
    "단맛 없는 깔끔함이 기분 좋게 잘 맞았어요.",
  );
});

Deno.test("card sense: what the full audit found (2026-11-24)", () => {
  // A low tannin the reader minded is not thanked for the aroma they liked.
  const thanked = card(
    ["level:tannin:1:disliked", "aroma:nose:pomegranate:liked"],
    RED,
  );
  assert(
    !textOf(thanked.positive).includes("타닌이 낮은 덕분에"),
    textOf(thanked.positive),
  );
  // A style named by its place is that place's wine as a drink, not the place.
  const style = (key: string, ko: string) =>
    ({ factor: "region_style", key, ko }) as Parameters<typeof namedByPlace>[0];
  equal(namedByPlace(style("southern_france_red", "남프랑스")), true);
  equal(namedByPlace(style("bordeaux_left_bank_red", "보르도 좌안")), true);
});

Deno.test("card sense: the wording the second review returned (2026-11-24)", () => {
  // … 가볍게 넘어가, … 술술 넘어가요 says 넘어가 twice.
  equal(
    actAfter(
      "",
      "가볍게 넘어가서",
      "입안에 머무는 느낌 없이 술술 넘어가요",
      [],
    ),
    "입안에 머무는 느낌 없이 목넘김이 매끄러워요",
  );
  equal(
    actAfter(
      "",
      "질감이 가벼워서",
      "입안에 머무는 느낌 없이 술술 넘어가요",
      [],
    ),
    "입안에 머무는 느낌 없이 술술 넘어가요",
  );
});

Deno.test("card sense: an aroma is said to come only from where the dictionary says it does (2026-11-25)", () => {
  const liked = (aroma: string, product: SensoryProduct) =>
    textOf(card([`aroma:nose:${aroma}:liked`], product).positive);
  // An age band lists what shows more at that age, not where it comes from:
  // the aroma is told by what it usually comes from in a single malt.
  const twelve = bottle("whisky", "single_malt_whisky", {
    name: "시험 12년",
    ageStatementYears: 12,
  });
  equal(
    liked("apple", twelve),
    "• 싱글 몰트 위스키의 사과 향은 보리 맥아를 효모와 함께 발효할 때 자연스럽게 만들어지는 향인 경우가 많아요.",
  );
  // 곡물 on a row is not the 보리 a reader picked: a wider word names no
  // narrower one. A row's own word is what was picked: 맥아 on a blend,
  // which names no 쌀.
  const soju = bottle("korean_traditional", "distilled_soju");
  assert(!liked("barley", soju).includes("향은"), liked("barley", soju));
  const blend = bottle("whisky", "blended_whisky");
  assert(!liked("rice", blend).includes("향은"), liked("rice", blend));
  assert(
    liked("malt", blend).includes(
      "블렌디드 위스키의 주원료인 곡물에서 우러나는 향",
    ),
    liked("malt", blend),
  );
  // A grape has no soil of its own.
  const riesling = bottle("wine", "white_wine", {
    abv: 12,
    grapeVarietyKeys: ["riesling"],
  });
  assert(
    !liked("mineral", riesling).includes("토양"),
    liked("mineral", riesling),
  );
});

Deno.test("card sense: an aroma's origin is said in the row's own words where the row has them (2026-11-26)", () => {
  const liked = (aroma: string, product: SensoryProduct) =>
    textOf(card([`aroma:nose:${aroma}:liked`], product).positive);
  const chablis = bottle("wine", "white_wine", {
    abv: 12.5,
    regionKey: "fr_chablis",
    grapeVarietyKeys: ["chardonnay"],
  });
  const burgundy = bottle("wine", "white_wine", {
    abv: 13,
    regionKey: "fr_bourgogne",
    grapeVarietyKeys: ["chardonnay"],
  });
  const barossa = bottle("wine", "red_wine", {
    abv: 14.5,
    regionKey: "au_barossa_valley",
    grapeVarietyKeys: ["syrah"],
  });
  const said = (aroma: string, product: SensoryProduct, from: string) =>
    assert(
      liked(aroma, product).startsWith(`• ${from} 향이에요.`),
      liked(aroma, product),
    );
  // A cask is said as what it is.
  said(
    "raisin",
    { ...MALT, processes: ["ex_sherry_cask"] },
    "건포도 향은 셰리 와인을 담아 두었던 오크통에서 숙성하는 동안 밴",
  );
  // A house, by the casks it mostly ages in.
  said(
    "honey",
    { ...MALT, producer: "글렌알라키", producerKey: "glenallachie" },
    "꿀 향은 글렌알라키 증류소가 숙성에 쓰는 진한 와인을 담았던 셰리 캐스크에서 깊게 배어 나온",
  );
  // A grape, by the step its row names.
  said(
    "butter",
    chablis,
    "버터 향은 샤르도네 와인이 유산균 발효를 거치면서 우유나 버터처럼 고소해진",
  );
  // No trade word a drinker would have to look up (the user's word,
  // 2026-11-26: 귀부균 is not said).
  said(
    "honey",
    bottle("wine", "white_wine", { abv: 13.5, processes: ["noble_rot"] }),
    "꿀 향은 껍질에 핀 이로운 곰팡이가 수분을 빼앗아 당분과 과즙이 꿀처럼 짙어진 포도로 빚어서 생기는",
  );
  // A grape's fruit, by the climate its row names the aroma in: a cool place
  // says so, a moderate one does not, and an aroma the row names in both
  // climates (시라's 블랙베리) is not said to come from either. A grape of
  // little aroma of its own is not named as where it comes from (샤르도네
  // 품종에서 자주 나타나는 names no reason): nothing is told.
  said(
    "lemon",
    chablis,
    "레몬 향은 서늘한 곳에서 천천히 익으며 풋풋하고 상큼한 기운을 간직한 샤르도네 품종에서 오는",
  );
  equal(liked("lemon", burgundy), "");
  said(
    "blackberry",
    barossa,
    "블랙베리 향은 껍질과 과육에 향긋한 기운이 풍부한 시라·쉬라즈 품종을 발효할 때 피어나는",
  );
  // The phrase stands before 향이에요, so it does not end on a 향 of its
  // own (효모가 과일 향을 만들어 내는 향이에요 read twice over).
  said(
    "melon",
    bottle("sake", "junmai_ginjo"),
    "멜론 향은 쌀 겉부분을 깎아 내고 낮은 온도에서 천천히 발효하는 준마이 긴조에서 효모가 빚어낸 화사한",
  );
  // The row's own words are said even where they name the aroma again, for
  // they explain it (the user's word, 2026-11-26); a short form that only
  // says the thing twice (오크통에서 우러난 오크 향) is not.
  said(
    "peat",
    { ...MALT, processes: ["peated_malt"] },
    "피트 향은 싹 틔운 보리를 말릴 때 피트를 태운 연기를 쐬어서 생기는",
  );
  said(
    "oak",
    { ...MALT, processes: ["new_oak_cask"] },
    "오크 향은 한 번도 술을 담지 않은 새 오크통에서 숙성하며 생나무의 그윽한 기운이 배어든",
  );
  equal(liked("oak", BAROLO), "");
  // What a drink is made of and how is said of the aroma of that name too.
  said(
    "fermentation",
    bottle("korean_traditional", "takju"),
    "발효 향은 탁주를 빚을 때 쌀과 누룩이 함께 발효되며 구수하고 시큼하게 피어나는",
  );
});

Deno.test("card sense: a row tells each aroma by its own reason, or tells nothing of it (the returned review, 2026-11-27)", () => {
  const liked = (aroma: string, product: SensoryProduct) =>
    textOf(card([`aroma:nose:${aroma}:liked`], product).positive);
  const said = (aroma: string, product: SensoryProduct, from: string) =>
    assert(
      /^• .* 향(이에요|인 경우가 많아요)\./.test(liked(aroma, product)) &&
        liked(aroma, product).startsWith(`• ${from} 향`),
      liked(aroma, product),
    );
  const untold = (aroma: string, product: SensoryProduct) =>
    assert(
      !/향이에요|향인 경우가 많아요/.test(liked(aroma, product)),
      liked(aroma, product),
    );
  // One origin, two reasons: the charred oak's sweetness does not explain
  // its spice.
  const bourbon = bottle("whisky", "bourbon");
  said(
    "vanilla",
    bourbon,
    "바닐라 향은 안쪽을 불에 구운 새 오크통에서 버번 위스키가 숙성되는 동안 달콤하게 그을린 나무 내음이 밴",
  );
  said(
    "cinnamon",
    bourbon,
    "계피 향은 버번 위스키가 안쪽을 불에 구운 새 오크통에서 계피나 정향처럼 알싸한 내음이 밴",
  );
  // The reason is the picked aroma's where the row has one for it: peat
  // smoke tells 라가불린's 요오드 and nothing of a 미네랄. (The row of a 귀부
  // wine tells nothing of a 시트러스 either, which no reader can pick now.)
  const lagavulin = { ...MALT, producer: "라가불린", producerKey: "lagavulin" };
  said(
    "peat",
    lagavulin,
    "피트 향은 이탄(피트) 연기로 말린 보리로 증류한 라가불린 증류소 위스키에 배어든",
  );
  untold("mineral", lagavulin);
  const beerenauslese = bottle("wine", "white_wine", {
    name: "시험 Beerenauslese",
  });
  said(
    "cinnamon",
    beerenauslese,
    "계피 향은 포도 껍질에 핀 이로운 곰팡이가 수분을 빼앗아 껍질 속 매콤한 풍미까지 진하게 농축된",
  );
  // 포도로 빚은 향 would have the aroma brewed: the wine is, the aroma comes of it.
  said(
    "ginger",
    bottle("wine", "white_wine", { name: "시험 Auslese" }),
    "생강 향은 늦가을까지 나무에서 푹 익으며 껍질의 매콤하고 깊은 풍미가 진해진 포도로 빚어서 오는",
  );
  // Words with a subject of their own stand around the name, not after 와인이.
  said(
    "peach",
    bottle("wine", "sweet_white_wine", { regionKey: "fr_sauternes" }),
    "복숭아 향은 껍질에 핀 이로운 곰팡이가 수분을 빼앗아 과즙이 잼처럼 진해진 포도로 빚은 소테른 스위트 화이트 와인의",
  );
  said(
    "honey",
    { ...MALT, producer: "글렌 기어리", producerKey: "glen_garioch" },
    "꿀 향은 버번 통의 달큰한 바닐라 내음과 셰리 통의 진한 과일 내음이 글렌 기어리 증류소의 위스키에 함께 밴",
  );
  said(
    "orange",
    bottle("wine", "madeira_wine"),
    "오렌지 향은 신맛이 강한 포도로 빚어 따뜻하게 숙성한 마데이라 와인 속에서도 줄어들지 않고 상큼하게 살아남은",
  );
  // ○○의 주원료에서 우러나는 named nothing; the row now says what the
  // drink is made of and how (res/3_1_109 (1).md).
  const junmai = bottle("sake", "junmai");
  said(
    "rice",
    junmai,
    "쌀 향은 준마이의 주원료인 찐 쌀과 누룩이 발효되며 배어 나오는 구수한",
  );
  // A kind whose row has no words of its own for the aroma tells what it
  // usually comes from (res/3_151.md, 2026-11-28).
  said(
    "rice",
    bottle("sake", "futsushu"),
    "후쓰슈의 쌀 향은 찐 쌀과 쌀누룩이 함께 발효되며 우러나는 구수한",
  );
  // A label word is said without its quotes; a spirit's house distils.
  said(
    "cedar",
    bottle("sake", "junmai", { name: "시험 樽酒" }),
    "삼나무 향은 타루자케에서 오는",
  );
  said(
    "honey",
    bottle("wine", "white_wine", { name: "시험 moelleux" }),
    "꿀 향은 포도를 늦게 따서 달콤한 당분을 넉넉히 남긴 무알뢰 방식으로 빚은 와인에서 피어나는",
  );
  said(
    "malt",
    { ...MALT, producer: "아마하간", producerKey: "amahagan" },
    "맥아 향은 여러 증류소의 맥아 원액을 섞어 만드는 아마하간 위스키의",
  );
});

Deno.test("card sense: an aroma the bottle's rows tell nothing of is told by what it usually comes from in its kind, unless the bottle says otherwise (res/1_341.md, 2_214.md, 3_151.md, 2026-11-28)", () => {
  const liked = (aroma: string, product: SensoryProduct) =>
    textOf(card([`aroma:nose:${aroma}:liked`], product).positive);
  const usually = (aroma: string, product: SensoryProduct, from: string) =>
    assert(
      // Of the kind: as its habit. Of the bottle's own rows: as its fact.
      liked(aroma, product).startsWith(`• ${from} 향인 경우가 많아요.`) ||
        liked(aroma, product).startsWith(`• ${from} 향이에요.`),
      liked(aroma, product),
    );
  const untold = (aroma: string, product: SensoryProduct) =>
    equal(liked(aroma, product), "");
  // The kind is named, and the words stand after it.
  usually(
    "apple",
    bottle("korean_traditional", "takju"),
    "탁주의 사과 향은 쌀과 누룩을 낮은 온도에서 발효할 때 효모가 만들어 내는 상큼한",
  );
  // What the bottle's own rows say comes first.
  usually(
    "raisin",
    { ...MALT, processes: ["ex_sherry_cask"] },
    "건포도 향은 셰리 와인을 담아 두었던 오크통에서 숙성하는 동안 밴",
  );
  // An aroma the kind has no usual cause for (병마다 다름) is not told: how
  // it sat in the glass alone is no reason.
  untold("raisin", bottle("whisky", "blended_whisky"));
  untold("oak", RED);
  equal(
    card(["aroma:nose:oak:disliked"], RED).burden,
    [],
  );
  // A fruit put in the drink is where its smell comes from, not the yeast.
  untold(
    "apple",
    bottle("korean_traditional", "takju", {
      ingredients: ["rice", "apple_fruit"],
    }),
  );
  // Casks the words name: said of a bottle that names none, or one of them.
  const BLENDED_MALT = bottle("whisky", "blended_malt_whisky");
  const caramel =
    "블렌디드 몰트 위스키의 캐러멜 향은 안쪽을 불에 구운 버번·셰리 오크통에서 숙성한 몰트 원액에서 배어 나온";
  usually("caramel", BLENDED_MALT, caramel);
  usually("caramel", {
    ...BLENDED_MALT,
    processes: ["ex_sherry_cask", "ex_wine_cask"],
  }, caramel);
  untold("caramel", { ...BLENDED_MALT, processes: ["ex_wine_cask"] });
  // A place the words are of, and a climate or a making they do not fit.
  const port = bottle("wine", "port_wine");
  const douro =
    "포트 와인의 자두 향은 도우루 계곡의 뜨거운 햇볕에 농익은 검은 포도를 발효할 때 피어나는";
  usually("plum", port, douro);
  usually("plum", { ...port, regionKey: "pt_douro" }, douro);
  untold("plum", { ...port, regionKey: "au_barossa_valley" });
  const white = bottle("wine", "white_wine");
  usually(
    "peach",
    white,
    "화이트 와인의 복숭아 향은 따뜻한 햇볕 아래 잘 익은 청포도를 발효할 때 피어나는",
  );
  untold("peach", { ...white, regionKey: "fr_chablis" });
  const sparkling = bottle("wine", "sparkling_wine");
  usually(
    "yeast",
    sparkling,
    "스파클링 와인의 효모 향은 기포를 만드는 2차 발효와 병 속 효모 앙금 접촉 과정에서 배어 나오는",
  );
  untold("yeast", { ...sparkling, regionKey: "it_prosecco" });
});

Deno.test("card sense: a cask the bottle's regional style brings and the bottle does not state is told as usual of the style's wine (the user's review, 2026-11-28)", () => {
  const first = (keys: string[], product: SensoryProduct) => {
    const written = card(keys, product);
    return textOf([...written.positive, ...written.burden]).split(". ")[0]
      .replace(/\.$/, "");
  };
  const BAROSSA = bottle("wine", "red_wine", {
    abv: 14.5,
    regionKey: "au_barossa_valley",
    grapeVarietyKeys: ["syrah"],
  });
  equal(
    first(["level:sweetness:4:liked"], BAROSSA),
    "• 바로사 밸리 지역 레드 와인의 진한 단맛은 아메리칸 오크에서 나오는 경우가 많아요",
  );
  // A bottle that states the cask has it for a fact.
  equal(
    first(["level:sweetness:4:liked"], {
      ...BAROSSA,
      processes: ["american_oak"],
    }),
    "• 진한 단맛은 아메리칸 오크에서 나와요",
  );
  // An aroma the style's cask gives is told the same way.
  const JULIEN = bottle("wine", "red_wine", {
    abv: 13.5,
    regionKey: "fr_saint_julien",
    grapeVarietyKeys: ["cabernet_sauvignon", "merlot"],
  });
  const oak =
    "한 번도 술을 담지 않은 새 오크통에서 숙성하며 생나무의 그윽한 기운이 배어든 향";
  equal(
    first(["aroma:nose:oak:liked"], JULIEN),
    `• 보르도 좌안 레드 와인의 오크 향은 ${oak}인 경우가 많아요`,
  );
  equal(
    first(["aroma:nose:oak:liked"], {
      ...JULIEN,
      processes: ["new_oak_cask"],
    }),
    `• 오크 향은 ${oak}이에요`,
  );
});

Deno.test("card sense: two aromas are not told in the same words twice (the user's review, 2026-11-28)", () => {
  const WHITE = bottle("wine", "white_wine", { abv: 12.5 });
  // What let the aromas through the glass (도수가 높지 않은 덕분에 …
  // 또렷하게 피어올라요) is not said: with no word of where they come from,
  // nothing is (the user's decision, 2026-12-01).
  equal(
    card(["aroma:nose:apricot:liked", "aroma:nose:plum:liked"], WHITE)
      .positive.length,
    0,
  );
  const JULIEN = bottle("wine", "red_wine", {
    abv: 13.5,
    regionKey: "fr_saint_julien",
    grapeVarietyKeys: ["cabernet_sauvignon", "merlot"],
  });
  // The same cask: one line names both.
  const cask = textOf(
    card(["aroma:nose:vanilla:disliked", "aroma:nose:oak:disliked"], JULIEN)
      .burden,
  );
  assert(
    cask.startsWith("• 보르도 좌안 레드 와인의 오크 향과 바닐라 향은 ") &&
      !cask.includes("\n\n"),
    cask,
  );
  // Where they come from differs: a line each, and nothing after it.
  const two = textOf(
    card(
      ["aroma:nose:apple:disliked", "aroma:nose:pear:disliked"],
      bottle("wine", "white_wine", { abv: 13.5 }),
    ).burden,
  ).split("\n\n");
  equal(two.length, 2);
  assert(
    two[0].endsWith("신선하게 피어나는 향인 경우가 많아요."),
    two[0],
  );
  assert(
    two[1].endsWith("발효될 때 생기는 향인 경우가 많아요."),
    two[1],
  );
});

Deno.test("card sense: demi-sec on a still wine is not read as sec, and a grape's other key is the grape", () => {
  const VOUVRAY = bottle("wine", "white_wine", {
    name: "시험 드미 섹 부브레",
    regionKey: "fr_vouvray",
    grapeVarietyKeys: ["chenin_blanc"],
  });
  const dry = (product: SensoryProduct) =>
    textOf(card(["level:sweetness:1:disliked"], product).burden);
  assert(dry({ ...VOUVRAY, name: "시험 섹 부브레" }).includes("'섹'"));
  assert(!dry(VOUVRAY).includes("'섹'"), dry(VOUVRAY));
  // A middle sweetness names no cause (the user's decision, 2026-11-30).
  equal(card(["level:sweetness:3:liked"], VOUVRAY).positive.length, 0);
  equal(grapeByKey("touriga"), null);
  equal(grapeByKey("viura"), null);
  equal(grapeByKey("shiraz")?.key, "syrah");
  equal(grapeByKey("lambrusco_salamino"), null);
  equal(
    grapesOfWine({
      name: "시험",
      kind_key: "red_wine",
      region_key: null,
      grape_keys: ["touriga", "touriga_nacional", "tempranillo"],
    }),
    ["touriga_nacional", "tempranillo"],
  );
});

Deno.test("card sense: what the style's rules require is the bottle's fact; another grape's fruit is not the style's; a why does not call strong what the reader found faint (2026-11-28)", () => {
  const first = (keys: string[], product: SensoryProduct) => {
    const written = card(keys, product);
    return textOf([...written.positive, ...written.burden]).split(". ")[0]
      .replace(/\.$/, "");
  };
  // Champagne is made by a second fermentation in the bottle, by its rules.
  equal(
    first(
      ["level:sparkling:4:liked"],
      bottle("wine", "sparkling_wine", {
        regionKey: "fr_champagne",
        grapeVarietyKeys: ["chardonnay", "pinot_noir"],
      }),
    ),
    "• 강한 탄산은 병내 2차 발효에서 나와요",
  );
  // 아콩카구아's passion fruit and grapefruit are its Sauvignon Blanc's.
  const ACONCAGUA = (grape: string) =>
    bottle("wine", "white_wine", {
      regionKey: "cl_aconcagua_valley",
      grapeVarietyKeys: [grape],
    });
  const styleFruit = (grape: string) =>
    textOf(card(["aroma:nose:grapefruit:liked"], ACONCAGUA(grape)).positive);
  assert(
    !styleFruit("chardonnay").includes("아콩카구아"),
    styleFruit("chardonnay"),
  );
  // A port found not sweet is not told of its rich sweetness.
  const port = textOf(
    card(
      ["level:finish_character:4:liked", "level:sweetness:1:liked"],
      bottle("wine", "port_wine", {
        abv: 20,
        regionKey: "pt_porto_e_douro",
      }),
    ).positive,
  );
  assert(!port.includes("짙은 단맛"), port);
});

Deno.test("card sense: a colourless style is of its kind, a name with inner parentheses opens its help, Fino is not read in 피노 누아", () => {
  equal(kindOfStyle("fr_alsace_orange"), "orange_wine");
  equal(kindOfStyle("vintage_port"), "port_wine");
  assert(wordTerm("난부 토지 스타일") !== null, "난부 토지 스타일");
  const labelWords = (name: string) =>
    findEvidence(
      readRecord(
        recordFrom("sense", ["level:sweetness:4:liked"], {
          ...bottle("wine", "fortified_wine"),
          name,
        }),
      ),
    ).identity.causes.filter((c) => c.factor === "label_word").map((c) =>
      c.key
    );
  equal(labelWords("시험 라타피아 피노 누아"), []);
  equal(labelWords("시험 피노 셰리"), ["sherry_fino"]);
});

Deno.test("card sense: a cause whose own step is low is not the mark of none (2026-11-30)", () => {
  const BURGUNDY = bottle("wine", "red_wine", {
    regionKey: "fr_bourgogne",
  });
  const text = textOf(card(["level:tannin:1:liked"], BURGUNDY).positive);
  assert(text.startsWith("• 낮은 타닌은 부르고뉴"), text);
  assert(!text.includes("거의 없는 건"), text);
});

Deno.test("card sense: a middle step liked is told by a row written for the middle, and a minded one is not (2026-11-30)", () => {
  const MERLOT = bottle("wine", "red_wine", { grapeVarietyKeys: ["merlot"] });
  const liked = textOf(card(["level:tannin:3:liked"], MERLOT).positive);
  assert(liked.includes("껍질 두께가 중간쯤인"), liked);
  equal(card(["level:tannin:3:disliked"], MERLOT).burden.length, 0);
});
