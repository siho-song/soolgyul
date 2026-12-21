// The likeness verdict on whisky: what must hold whatever the numbers are
// set to. The bottles are the catalog's own rows, read on 2026-12-13 and
// 2026-12-18 (fixtures/whisky_bottles.json).
import "../producer_styles_fixture.ts";
import { assert, assertEquals } from "jsr:@std/assert@1";
import { readRecord } from "../../_shared/record_reading/read_record.ts";
import { catalogProduct } from "../../_shared/record_reading/record/record_builder.ts";
import { recordFrom } from "../helpers/card_fixture_record.ts";
import type { FitBottle } from "../../_shared/taste_fit/fit_bottle.ts";
import { composeCopy } from "../../_shared/taste_fit/copy.ts";
import { productFacts } from "../../_shared/taste_fit/facts.ts";
import { GROUP_READERS } from "../../_shared/taste_fit/likeness/groups.ts";
import { starLine } from "../../_shared/taste_fit/likeness/line.ts";
import { memberTastes } from "../../_shared/taste_fit/likeness/member_taste.ts";
import { referenceSheets } from "../../_shared/taste_fit/likeness/reference.ts";
import {
  type GroupNumbers,
  SURE,
  WHISKY,
} from "../../_shared/taste_fit/likeness/numbers.ts";
import {
  likeness,
  type MakerFacts,
  type SheetBottle,
} from "../../_shared/taste_fit/likeness/sheet.ts";
import { likenessVerdict } from "../../_shared/taste_fit/likeness/verdict.ts";
import { whiskySheet } from "../../_shared/taste_fit/likeness/whisky_sheet.ts";
import {
  productRow,
  type TasteFitProductRow,
  type TasteFitReader,
  type TasteFitRepository,
} from "../../_shared/taste_fit/repository.ts";
import {
  fitOfBottlesForUser,
  shownGauges,
} from "../../_shared/taste_fit/service.ts";
import type { RecordForFit } from "../../_shared/taste_fit/preferences_from_records.ts";
import bottles from "../fixtures/whisky_bottles.json" with { type: "json" };

type Row = (typeof bottles)[number];
const ROWS = new Map(bottles.map((row) => [row.name, row]));
const rowOf = (name: string): Row => {
  const row = ROWS.get(name);
  if (!row) throw new Error(`no such bottle in the fixture: ${name}`);
  return row;
};

/** The catalog's two rows of a bottle, as the store reads them. */
function rows(row: Row) {
  return {
    item: {
      id: row.name,
      name_ko: row.name,
      style_key: row.style,
      region_key: null,
      grape_variety_keys: [],
      production_process_keys: row.processes,
      ingredient_keys: row.ingredients,
      abv_percent: row.abv,
      age_statement_years: row.age,
      category: { category_key: "whisky" },
      producer: row.producer
        ? {
          producer_key: row.producer,
          name_ko: row.producer_name,
          name_en: null,
        }
        : null,
    },
    profile: {
      alcohol_item_id: row.name,
      aroma_tags: row.aromas,
      palate_tags: row.palate,
      finish_tags: row.finish,
      level_sources: {},
    },
  };
}
const bottle = (name: string): FitBottle => {
  const { item, profile } = rows(rowOf(name));
  return productRow(item, profile).bottle;
};
const sheet = (name: string) => whiskySheet(bottle(name));
const WANT = "revisit:wantAgain";
const NOT_AGAIN = "revisit:doNotWantAgain";
/** A record of the bottle with these answers; wanted again unless a revisit answer is given. */
const record = (name: string, keys: string[] = []) => {
  const { item, profile } = rows(rowOf(name));
  const revisit = keys.some((key) => key.startsWith("revisit:")) ? [] : [WANT];
  // Every record answers a sensation: the app's default, a liked middle step.
  const sensation = keys.some((key) => !key.startsWith("revisit:"))
    ? []
    : ["level:body:3:liked"];
  return readRecord(
    recordFrom(
      name,
      [...revisit, ...keys, ...sensation],
      catalogProduct(item, profile),
    ),
  );
};
type Rec = ReturnType<typeof record>;
const tasteOf = (records: Rec[]) => memberTastes(records).get("whisky")!;
const judge = (records: Rec[], name: string) =>
  likenessVerdict(bottle(name), tasteOf(records));
const face = (records: Rec[], name: string) => judge(records, name).badge;
const score = (a: string, b: string, numbers: GroupNumbers = WHISKY) =>
  likeness(sheet(a), sheet(b), numbers).score;

const GLENFIDDICH = [record("글렌피딕 15년")];
const BLUE_AND_GLENFIDDICH = [record("조니워커 블루 라벨"), ...GLENFIDDICH];
const SCOTCH = [
  "글렌피딕 12년",
  "글렌피딕 18년",
  "발베니 12년 더블우드",
  "맥캘란 12년 셰리 오크",
  "더 글렌드로낙 12년",
  "더 글렌리벳 12년",
  "조니워커 블루 라벨",
  "발렌타인 파이니스트",
  "하이랜드 파크 12년",
  "탈리스커 10년",
  "라프로익 10년",
  "라프로익 로어",
  "아드벡 10년",
  "라가불린 16년",
];

/* ------------------------------------------------------------ the sheet */

Deno.test("a whisky's smoke is read from its maker and its own marks", () => {
  const smoke = (name: string) => {
    const item = sheet(name).items.smoke;
    return item && "scale" in item ? item.scale : null;
  };
  assertEquals(smoke("글렌피딕 15년"), 0);
  assertEquals(smoke("라프로익 10년"), 4);
  assertEquals(smoke("탈리스커 10년"), 3);
  // A blend with a little peated malt in it.
  assertEquals(smoke("조니워커 블루 라벨"), 1.5);
  // Nothing is written of the bottle, and its bottler is not its distillery.
  assertEquals(smoke("시그나토리 2016 부나하벤 8년 100 프루프"), null);
  // Found unpeated and marked so: no smoke, from the bottle.
  const unpeated = bottle("시그나토리 2016 부나하벤 8년 100 프루프");
  assertEquals(
    whiskySheet({
      ...unpeated,
      processes: [...unpeated.processes, "unpeated_malt"],
    }).items.smoke,
    {
      scale: 0,
      sure: whiskySheet(bottle("벤로막 언피티드 12년")).items.smoke!.sure,
    },
  );
  // The label says 언피티드: the word 피티드 inside it does not make it a peated malt.
  assertEquals(smoke("벤로막 언피티드 12년"), 0);
  // The label says 헤빌리 피티드: plainly smoky, though its house peats lightly.
  assertEquals(
    smoke("글렌스코샤 9년 캠벨타운 몰트 페스티벌 2025 헤빌리 피티드"),
    3,
  );
});

Deno.test("a strength found for the bottle's malt says how smoky it is, over its bottler's or its house's", () => {
  const marked = (name: string, strength: string) => {
    const found = bottle(name);
    return whiskySheet({ ...found, processes: [...found.processes, strength] })
      .items.smoke;
  };
  const sure = whiskySheet(bottle("벤로막 언피티드 12년")).items.smoke!.sure;
  // An independent bottling nothing else is known of: a peated bottle of a
  // house that peats so.
  const signatory = "시그나토리 2016 부나하벤 8년 100 프루프";
  assertEquals(marked(signatory, "heavily_peated_malt"), { scale: 4, sure });
  assertEquals(marked(signatory, "medium_peated_malt"), { scale: 3, sure });
  assertEquals(marked(signatory, "lightly_peated_malt"), { scale: 1.5, sure });
  // A heavily peated bottle of a house known for light peat is heavily
  // peated, more than the word on a label alone gives.
  assertEquals(
    marked(
      "글렌스코샤 9년 캠벨타운 몰트 페스티벌 2025 헤빌리 피티드",
      "heavily_peated_malt",
    ),
    { scale: 4, sure },
  );
  // A lightly peated bottle of a heavily peating house is light.
  assertEquals(marked("라프로익 10년", "lightly_peated_malt"), {
    scale: 1.5,
    sure,
  });
});

Deno.test("a taster naming peat once, at a house that does not peat, names a touch of smoke", () => {
  // 탐두 does not peat its malt, and one of the bottle's fifteen notes says peat.
  const tamdhu = sheet("탐두 12년").items.smoke;
  assertEquals(tamdhu, { scale: 0.7, sure: 0.8 });
  // So it is no unmet taste to a member whose bottles had no smoke.
  assertEquals(face(GLENFIDDICH, "탐두 12년"), "neutral");
  // A smoke note on a bourbon is its charred oak, not peat.
  assertEquals(sheet("스태그 배치 24C").items.smoke, { scale: 0.7, sure: 0.8 });
});

Deno.test("an American whiskey is written by its grain, a 스카치식 one by its kind", () => {
  const makers = sheet("메이커스 마크");
  assertEquals(makers.frame, "american");
  assertEquals(makers.items.grain, { name: "bourbon", sure: 1 });
  assertEquals(makers.items.kind, undefined);
  // New charred oak by rule, where no cask is written.
  assertEquals(makers.items.cask, { set: ["new_oak"], sure: 0.8 });
  const glenfiddich = sheet("글렌피딕 15년");
  assertEquals(glenfiddich.frame, "scotch_type");
  assertEquals(glenfiddich.items.kind, { name: "single_malt_whisky", sure: 1 });
  assertEquals(glenfiddich.items.grain, undefined);
  assertEquals(glenfiddich.items.recipe, undefined);
});

Deno.test("a bourbon's grain recipe is read from its own ingredients, or from its brand line", () => {
  const recipe = (name: string) => sheet(name).items.recipe;
  // Wheat and no rye among the bottle's own ingredients.
  assertEquals(recipe("메이커스 마크"), { name: "wheated", sure: 1 });
  // The brand line, where one distillery makes more than one recipe.
  assertEquals(recipe("웰러 스페셜 리저브"), { name: "wheated", sure: 0.8 });
  assertEquals(recipe("버팔로 트레이스"), { name: "traditional", sure: 0.8 });
  assertEquals(recipe("라세니 스몰 배치"), { name: "wheated", sure: 0.8 });
  assertEquals(recipe("일라이저 크레이그 스몰 배치"), {
    name: "traditional",
    sure: 0.8,
  });
  assertEquals(recipe("포 로지스 스몰 배치"), { name: "high_rye", sure: 0.8 });
  // A Tennessee whiskey is made mostly of corn too.
  assertEquals(recipe("잭 다니엘스 싱글배럴 배럴 스트렝스"), {
    name: "traditional",
    sure: 0.8,
  });
  // The label names its recipe, of a maker the dictionary has no line for.
  assertEquals(recipe("윌더니스 트레일 하이 라이 버번"), {
    name: "high_rye",
    sure: 1,
  });
  // A rye is told by its kind: no recipe is written of it, and none is asked.
  assertEquals(recipe("불렛 라이"), undefined);
  assert(!sheet("불렛 라이").asked.includes("recipe"));
  assert(sheet("버팔로 트레이스").asked.includes("recipe"));
});

Deno.test("american oak written of a bourbon is its new charred oak, and a finishing cask is added to it", () => {
  // 아메리칸 오크, 태운 새 오크통: the same cask as a bourbon nothing is written of.
  assertEquals(sheet("납 크릭 9년").items.cask, { set: ["new_oak"], sure: 1 });
  assertEquals(
    likeness(sheet("납 크릭 9년"), sheet("와일드 터키 101"), WHISKY).parts
      .find((part) => part.item === "cask")?.closeness,
    1,
  );
  // Finished in a port cask after the new oak every bourbon ages in.
  assertEquals(sheet("엔젤스 엔비 포트 캐스크 피니시").items.cask, {
    set: ["new_oak", "wine"],
    sure: 1,
  });
});

Deno.test("a 스카치식 bottle that states no cask is lent one, at the least trust", () => {
  // 조니워커 15년 그린 states no cask, and nothing is written of its house's
  // casks: most of the house's bottles that state theirs state 버번 and 셰리.
  assertEquals(sheet("조니워커 15년 그린").items.cask, {
    set: ["bourbon", "sherry"],
    sure: SURE.lent,
  });
  // A bottler's bottles lend each other too.
  assertEquals(
    sheet("시그나토리 2016 부나하벤 8년 100 프루프").items.cask?.sure,
    SURE.lent,
  );
  // What the bottle states, or its maker's house casks, comes first.
  assertEquals(sheet("글렌피딕 15년").items.cask?.sure, SURE.bottle);
  assertEquals(sheet("라가불린 16년").items.cask?.sure, SURE.maker);
  // An American whiskey's cask is set by the rule of its kind, never lent.
  assertEquals(sheet("메이커스 마크").items.cask, {
    set: ["new_oak"],
    sure: SURE.rule,
  });
});

Deno.test("where its maker lends none, its kind and region do; where neither does, the cask stays unwritten", () => {
  const cask = (facts: Partial<SheetBottle>) =>
    whiskySheet({
      name: "어느 싱글 몰트",
      style_key: "single_malt_whisky",
      region_key: null,
      ingredients: [],
      processes: [],
      producer: null,
      producer_key: "a_maker_nobody_wrote_of",
      age_years: null,
      abv: null,
      tags: [],
      ...facts,
    }, null).items.cask;
  assertEquals(cask({ region_key: "gb_islay" })?.sure, SURE.lent);
  assertEquals(cask({ region_key: "a_place_nobody_wrote_of" }), undefined);
  assertEquals(cask({}), undefined);
  // Its own mark still speaks first.
  assertEquals(
    cask({ region_key: "gb_islay", processes: ["ex_sherry_cask"] }),
    { set: ["sherry"], sure: SURE.bottle },
  );
});

Deno.test("an American whiskey nothing marks as smoky has no smoke, whoever made it", () => {
  const smoke = (name: string) => sheet(name).items.smoke;
  // No house style is written of this maker in the fixture, and no taster named smoke.
  assertEquals(smoke("라세니 스몰 배치"), { scale: 0, sure: 1 });
  // Nothing at all is written of the bottle: none by the rule of its kind.
  const bare = whiskySheet({
    ...bottle("라세니 스몰 배치"),
    tags: [],
  });
  assertEquals(bare.items.smoke, { scale: 0, sure: 0.8 });
});

/* ---------------------------------------------------------- the likeness */

Deno.test("a bottle is most like itself, and likeness reads the same both ways", () => {
  for (const name of SCOTCH) {
    assertEquals(score(name, name), 1, name);
    for (const other of SCOTCH) {
      assert(score(name, other) <= 1);
      assert(
        Math.abs(score(name, other) - score(other, name)) < 1e-9,
        `${name} / ${other}`,
      );
    }
  }
});

Deno.test("the bottles of the same distillery come before the others, and peated malts last", () => {
  const order = SCOTCH.filter((name) => name !== "글렌피딕 15년")
    .sort((a, b) => score("글렌피딕 15년", b) - score("글렌피딕 15년", a));
  assertEquals(
    new Set(order.slice(0, 2)),
    new Set(["글렌피딕 18년", "글렌피딕 12년"]),
  );
  const peated = [
    "탈리스커 10년",
    "라프로익 10년",
    "라프로익 로어",
    "아드벡 10년",
    "라가불린 16년",
  ];
  assertEquals(new Set(order.slice(-peated.length)), new Set(peated));
});

Deno.test("what experts pair comes above an unrelated malt", () => {
  // "라프로익 10년을 좋아하면 라가불린, 아드벡."
  for (const paired of ["라가불린 16년", "아드벡 10년", "라프로익 로어"]) {
    for (
      const unrelated of [
        "글렌피딕 12년",
        "맥캘란 12년 셰리 오크",
        "더 글렌리벳 12년",
      ]
    ) {
      assert(
        score("라프로익 10년", paired) > score("라프로익 10년", unrelated),
        `${paired} over ${unrelated}`,
      );
    }
  }
  // "맥캘란 셰리 오크를 좋아하면 글렌드로낙."
  assert(
    score("맥캘란 12년 셰리 오크", "더 글렌드로낙 12년") >
      score("맥캘란 12년 셰리 오크", "더 글렌리벳 12년"),
  );
});

Deno.test("more smoke apart is never more alike", () => {
  // From no smoke upward: 0, 1.5, 3, 4, with everything else left as it is.
  const base = sheet("글렌피딕 15년");
  const at = (smoke: number) => ({
    ...base,
    items: { ...base.items, smoke: { scale: smoke, sure: 1 } },
  });
  const scores = [0, 0.5, 1, 1.5, 2, 2.5, 3, 4].map((smoke) =>
    likeness(base, at(smoke), WHISKY).score
  );
  for (let i = 1; i < scores.length; i++) {
    assert(scores[i] <= scores[i - 1], `${scores}`);
  }
});

Deno.test("a 밀 버번 is more like another 밀 버번 than like a bourbon of another recipe", () => {
  // Three bourbons of other distilleries at nearly one strength: what tells
  // them apart from 메이커스 마크 is the grain beside the corn.
  const wheated = score("메이커스 마크", "웰러 스페셜 리저브");
  assert(wheated > score("메이커스 마크", "버팔로 트레이스"));
  assert(
    score("메이커스 마크", "버팔로 트레이스") >
      score("메이커스 마크", "포 로지스 스몰 배치"),
  );
  // "메이커스 마크를 좋아하면 라세니": what experts pair comes above the
  // bourbon they warn against ("밀을 쓰지 않아 호밀 맛이 앞선다").
  assert(
    score("메이커스 마크", "라세니 스몰 배치") >
      score("메이커스 마크", "일라이저 크레이그 스몰 배치"),
  );
  // A bourbon whose recipe nobody wrote counts neither for nor against.
  const known = sheet("웰러 스페셜 리저브");
  const { recipe: _recipe, ...rest } = known.items;
  const unwritten = likeness(
    sheet("메이커스 마크"),
    { ...known, items: rest },
    WHISKY,
  );
  assert(unwritten.score < wheated);
  assert(unwritten.score > score("메이커스 마크", "포 로지스 스몰 배치"));
});

Deno.test("a rye is less like a bourbon than another bourbon is, and 미국식 is never close to 스카치식", () => {
  assert(
    score("메이커스 마크", "메이커스 마크 46") >
      score("메이커스 마크", "와일드 터키 101"),
  );
  assert(
    score("와일드 터키 101", "버팔로 트레이스") >
      score("와일드 터키 101", "불렛 라이") + 0.1,
  );
  for (const scotch of ["글렌피딕 15년", "맥캘란 12년 셰리 오크"]) {
    assert(score("메이커스 마크", scotch) <= WHISKY.frameCap);
  }
});

Deno.test("an item only one bottle states counts neither for nor against", () => {
  const known = sheet("글렌피딕 18년");
  const { age: _age, ...rest } = known.items;
  const withoutAge = { ...known, items: rest };
  const full = likeness(sheet("글렌피딕 15년"), known, WHISKY);
  const less = likeness(sheet("글렌피딕 15년"), withoutAge, WHISKY);
  assert(less.known < full.known);
  // The age was the one item the two differed on.
  assert(less.score >= full.score);
  assert(Math.abs(less.score - full.score) < 0.1);
});

/* ----------------------------------------------------------- the verdict */

Deno.test("with one bottle recorded, the bottles very like it are 딱 맞음", () => {
  assertEquals(face(GLENFIDDICH, "글렌피딕 15년"), "star");
  assertEquals(face(GLENFIDDICH, "글렌피딕 18년"), "star");
  assertEquals(face(GLENFIDDICH, "글렌피딕 12년"), "star");
  assertEquals(face(GLENFIDDICH, "발베니 12년 더블우드"), "star");
  // At 79 beside 글렌피딕 15년: in, since the line came down to where
  // experts' pairs and reviewers' records show liking (2026-12-13).
  assertEquals(face(GLENFIDDICH, "맥캘란 12년 셰리 오크"), "star");
  assertEquals(face(GLENFIDDICH, "더 글렌드로낙 12년"), "neutral");
  // "라프로익 10년을 좋아하면 아드벡": few whiskies are like a heavily
  // peated malt, so the nearest of them are all in.
  const laphroaig = [record("라프로익 10년")];
  assertEquals(face(laphroaig, "라프로익 로어"), "star");
  assertEquals(face(laphroaig, "아드벡 10년"), "star");
  assertEquals(face(laphroaig, "라가불린 16년"), "neutral");
  // A bourbon of the same grain recipe and nearly the same strength.
  assertEquals(face([record("버팔로 트레이스")], "와일드 터키 101"), "star");
  assertEquals(face([record("메이커스 마크")], "라세니 스몰 배치"), "star");
  assertEquals(face([record("메이커스 마크")], "버팔로 트레이스"), "neutral");
});

Deno.test("a liked bottle with hundreds of bottles like it takes only its nearest", () => {
  const reader = GROUP_READERS.whisky;
  const { from, sure } = WHISKY.lines.star;
  // Few whiskies are like a heavily peated malt or a 밀 버번: the line
  // stays at its lowest.
  assertEquals(starLine(sheet("라프로익 10년"), reader), from);
  assertEquals(starLine(sheet("메이커스 마크"), reader), from);
  // Hundreds are like an unpeated malt of ordinary strength: the line
  // rises, and never past the score that is always enough.
  const crowded = starLine(sheet("글렌피딕 12년"), reader);
  assert(crowded > from + 0.02 && crowded <= sure, `${crowded}`);
  // 발렌타인 파이니스트 is nearer than the lowest line asks and still not
  // among the nearest of 글렌피딕 12년; 발베니 12년 더블우드 is.
  assert(score("글렌피딕 12년", "발렌타인 파이니스트") < crowded);
  const glenfiddich12 = [record("글렌피딕 12년")];
  assertEquals(face(glenfiddich12, "발렌타인 파이니스트"), "neutral");
  assertEquals(face(glenfiddich12, "발베니 12년 더블우드"), "star");
  // From the score that is always enough, however many bottles are as near.
  for (const name of SCOTCH) {
    if (score("글렌피딕 12년", name) >= sure) {
      assertEquals(face(glenfiddich12, name), "star", name);
    }
  }
});

Deno.test("the reference bottles are the catalog's whiskies as today's reader writes them", () => {
  const reference = GROUP_READERS.whisky.reference();
  assert(reference.length > 1000);
  assertEquals(
    new Set(reference.map((made) => made.frame)),
    new Set(["scotch_type", "american"]),
  );
  // Made once, on the first call.
  assert(GROUP_READERS.whisky.reference() === reference);
  // A reference bottle's maker is the one its file writes, whatever the
  // dictionary holds: a house of heavily peated malt, and nothing else known.
  const [made] = referenceSheets({
    read_on: "2026-12-13",
    makers: { somewhere: { peat: "heavy" } },
    bottles: [{
      name: "어느 증류소 12년",
      style_key: "single_malt_whisky",
      producer_key: "somewhere",
      abv: 46,
      age_years: 12,
    }],
  }, whiskySheet)();
  assertEquals(made.items.smoke, { scale: 4, sure: 0.6 });
  assertEquals(made.items.abv, { scale: 46, sure: 1 });
  assertEquals(made.items.cask, undefined);
});

Deno.test("recording one more liked bottle never takes a 딱 맞음 away", () => {
  for (
    const more of [
      "글렌피딕 12년",
      "라프로익 10년",
      "메이커스 마크",
      "조니워커 블루 라벨",
    ]
  ) {
    for (const name of ROWS.keys()) {
      if (face(GLENFIDDICH, name) !== "star") continue;
      assertEquals(
        face([...GLENFIDDICH, record(more)], name),
        "star",
        `${name} after ${more}`,
      );
    }
  }
});

Deno.test("a taste never drunk is 낯선, never 아쉬운", () => {
  for (const records of [GLENFIDDICH, BLUE_AND_GLENFIDDICH]) {
    for (
      const peated of [
        "라프로익 로어",
        "라프로익 10년",
        "탈리스커 10년",
        "아드벡 10년",
      ]
    ) {
      assertEquals(face(records, peated), "unfamiliar", peated);
    }
  }
  // The other way round: only heavily peated malts, then an unpeated one.
  const peat = [record("라프로익 10년"), record("아드벡 10년")];
  assertEquals(face(peat, "글렌피딕 12년"), "unfamiliar");
  // Another heavily peated malt is inside what they have drunk.
  assert(face(peat, "라가불린 16년") !== "unfamiliar");
  // No smoke is the plain state: after a blend with a touch of smoke, an
  // unpeated malt is not a taste never met.
  assert(
    face([record("조니워커 블루 라벨")], "글렌피딕 12년") !== "unfamiliar",
  );
});

Deno.test("a frame never drunk is guessed at: 잘 맞을 것 같아요 for a bottle that shares what marks the liked one out, 낯설 것 같아요 only for smoke beyond what was drunk", () => {
  const guessOf = (records: Rec[], name: string) => {
    const verdict = judge(records, name);
    return [verdict.badge, verdict.guess?.side];
  };
  // 미국식 was never drunk, and what these Scotches share with a bourbon (no
  // smoke) nine bourbons in ten share: a record of them says neither that it
  // suits nor that it is strange.
  for (const records of [GLENFIDDICH, BLUE_AND_GLENFIDDICH]) {
    for (
      const american of [
        "메이커스 마크",
        "잭 다니엘스 싱글배럴 배럴 스트렝스",
      ]
    ) {
      assertEquals(guessOf(records, american), ["neutral", "plain"], american);
    }
  }
  // The roasted, nutty notes that repeat in this malt repeat in one bourbon
  // and in few others: something of its character that tells one bourbon
  // from another. That bourbon, as like the malt as few bourbons are, is
  // 잘 맞을 것 같아요; one without the notes is plain.
  const nutty = [record("벤로막 언피티드 12년")];
  assertEquals(guessOf(nutty, "메이커스 마크"), ["star", "near"]);
  assertEquals(guessOf(nutty, "버팔로 트레이스"), ["neutral", "plain"]);
  // A guess across frames names nothing: it says its side's line.
  const near = composeCopy(judge(nutty, "메이커스 마크"), null);
  assertEquals(
    [near.headline, near.sentence],
    [
      "잘 맞을 것 같아요",
      "평소 좋아하시는 스타일과 비슷한 특징을 갖고 있어요.",
    ],
  );
  // The other way round: a bourbon drinker's first Scotch, and a peated one.
  const bourbon = [record("메이커스 마크")];
  assertEquals(guessOf(bourbon, "벤로막 언피티드 12년"), ["star", "near"]);
  assertEquals(guessOf(bourbon, "글렌피딕 12년"), ["neutral", "plain"]);
  for (const peated of ["라프로익 10년", "탈리스커 10년"]) {
    assertEquals(guessOf(bourbon, peated), ["unfamiliar", "different"], peated);
  }
  // Less smoke than was drunk is asked only inside a frame: a bourbon is
  // not strange to a drinker of peated malts for having none.
  const peat = [record("라프로익 10년"), record("아드벡 10년")];
  assertEquals(guessOf(peat, "메이커스 마크"), ["neutral", "plain"]);
  // A frame they have drunk is judged.
  assertEquals(
    judge(bourbon, "잭 다니엘스 싱글배럴 배럴 스트렝스").guess,
    undefined,
  );
});

Deno.test("less smoke than was drunk, or less strength, is not a kind never met", () => {
  // A blended malt with a touch of smoke and no cask written of it: an
  // unpeated malt has a little less smoke, which the range tried allows, and
  // nothing else sets it far apart.
  const green = [record("조니워커 15년 그린")];
  for (
    const plain of ["글렌피딕 12년", "더 글렌리벳 12년", "발렌타인 파이니스트"]
  ) {
    assertEquals(face(green, plain), "neutral", plain);
  }
  assertEquals(face(green, "라프로익 10년"), "unfamiliar");
  // A cask-strength malt recorded: bottles of ordinary strength are not
  // unmet for being weaker.
  const strong = [record("벤로막 12년 캐스크 스트렝스")];
  for (const plain of ["글렌피딕 12년", "발렌타인 파이니스트"]) {
    assertEquals(face(strong, plain), "neutral", plain);
  }
});

Deno.test("how much a bottle was wanted again never makes another bottle 낯선", () => {
  const wanted = [record("탈리스커 10년")];
  const accepted = [record("탈리스커 10년", ["revisit:wouldAcceptAgain"])];
  for (const name of ROWS.keys()) {
    assertEquals(
      face(accepted, name) === "unfamiliar",
      face(wanted, name) === "unfamiliar",
      name,
    );
  }
  // Another smoky malt is inside what they have drunk either way.
  assertEquals(face(accepted, "라가불린 16년"), "neutral");
});

Deno.test("a bottle whose kind is far from every recorded one is 낯선, and its maker alone never makes it so", () => {
  // Mizunara casks only, at cask strength, a blended malt: nothing of it is
  // like the one bottle recorded.
  const far = judge(GLENFIDDICH, "카이요 재패니즈 미즈나라 캐스크 스트렝스");
  assertEquals(far.badge, "unfamiliar");
  const basis = far.likeness!.basis;
  assert(basis.is === "far" && basis.unlike.includes("cask"));
  assert(basis.is === "far" && !basis.unlike.includes("producer"));
  // An unpeated malt of another house, other casks and the same strength
  // is only 무난.
  assertEquals(
    face([record("맥캘란 12년 셰리 오크")], "더 글렌리벳 12년"),
    "neutral",
  );
  // A recorded bottle that was not wanted again is met all the same: with
  // a cask-strength malt on record, the cask-strength bottle is no longer
  // far from everything the member has drunk.
  const both = [
    record("글렌피딕 15년"),
    record("벤로막 12년 캐스크 스트렝스", [NOT_AGAIN]),
  ];
  assertEquals(
    face(both, "카이요 재패니즈 미즈나라 캐스크 스트렝스"),
    "neutral",
  );
});

Deno.test("a member who took no bottle of the kind well gets no 딱 맞음", () => {
  const none = [record("라프로익 10년", [NOT_AGAIN])];
  assertEquals(face(none, "라프로익 10년"), "caution");
  // Smoky like the bottle they would not have again, though not very like it.
  const talisker = judge(none, "탈리스커 10년");
  assertEquals(talisker.badge, "neutral");
  assertEquals(talisker.likeness!.basis.is, "none_liked");
  // What lies outside what they have drunk is still 낯선.
  assertEquals(face(none, "글렌피딕 12년"), "unfamiliar");
  for (const name of ROWS.keys()) assert(face(none, name) !== "star", name);
});

Deno.test("two tastes stay two strands: neither pulls the other's bottles away", () => {
  const both = [record("맥캘란 12년 셰리 오크"), record("라프로익 10년")];
  const taste = tasteOf(both);
  assertEquals(taste.strands.length, 2);
  // Each side's bottle is held against its own strand.
  const sherried = judge(both, "더 글렌드로낙 12년").likeness!.basis;
  assert("nearest" in sherried && sherried.nearest === "맥캘란 12년 셰리 오크");
  const peated = judge(both, "아드벡 10년").likeness!.basis;
  assert("nearest" in peated && peated.nearest === "라프로익 10년");
  // Both ends were drunk, so neither is outside what was tried.
  assert(face(both, "아드벡 10년") !== "unfamiliar");
  assert(face(both, "글렌피딕 12년") !== "unfamiliar");
});

Deno.test("아쉬운 comes only from what the member marked", () => {
  // Would not have it again: that bottle, and bottles very like it.
  const notAgain = [
    record("라프로익 10년", [NOT_AGAIN]),
    record("탈리스커 10년"),
  ];
  assertEquals(face(notAgain, "라프로익 10년"), "caution");
  // The peat called too much on a bottle: bottles as smoky.
  const tooSmoky = [
    record("탈리스커 10년", [
      "revisit:wouldAcceptAgain",
      "level:peat:4:disliked",
    ]),
    ...GLENFIDDICH,
  ];
  assertEquals(face(tooSmoky, "라프로익 10년"), "caution");
  assertEquals(face(tooSmoky, "아드벡 10년"), "caution");
  assertEquals(face(tooSmoky, "글렌피딕 18년"), "star");
  // Never from likeness alone: nobody marked anything here.
  for (const name of [...SCOTCH, "메이커스 마크", "불렛 라이"]) {
    assert(face(BLUE_AND_GLENFIDDICH, name) !== "caution", name);
  }
});

Deno.test("some peat called too much reaches the smokier bottles too", () => {
  // The middle step of 피트 marked 아쉬웠어요 on a lightly peated malt: the
  // peat was too much, so a smokier bottle is 아쉬운 and not a taste never
  // met.
  const someTooMuch = [
    record("하이랜드 파크 12년", [
      "revisit:wouldAcceptAgain",
      "level:peat:3:disliked",
    ]),
    ...GLENFIDDICH,
  ];
  for (const name of ["탈리스커 10년", "라프로익 10년", "아드벡 10년"]) {
    assertEquals(face(someTooMuch, name), "caution", name);
  }
  // Less smoke than the marked bottle is not what was minded.
  assertEquals(face(someTooMuch, "글렌피딕 18년"), "star");
});

Deno.test("a mark is dropped where the member liked more bottles on its side", () => {
  const peatLover = [
    record("아드벡 10년", [
      "revisit:wouldAcceptAgain",
      "level:peat:5:disliked",
    ]),
    record("라프로익 10년"),
    record("라가불린 16년"),
  ];
  assertEquals(tasteOf(peatLover).minded.length, 0);
  assert(face(peatLover, "라프로익 로어") !== "caution");
});

Deno.test("adding a mark never makes a face better", () => {
  const RANK = { star: 0, neutral: 1, unfamiliar: 2, caution: 3, no_info: 4 };
  const plain = [record("탈리스커 10년"), ...GLENFIDDICH];
  const marked = [
    record("탈리스커 10년", ["level:peat:4:disliked"]),
    ...GLENFIDDICH,
  ];
  for (const name of SCOTCH) {
    assert(RANK[face(marked, name)] >= RANK[face(plain, name)], name);
  }
});

Deno.test("a bottle nothing is written of is 무난", () => {
  // A kind and a strength, and no bottle to lend it a cask.
  const unknown = "사부로마루 싱글몰트 6 연인";
  const verdict = judge(GLENFIDDICH, unknown);
  assertEquals(verdict.badge, "neutral");
  assertEquals(verdict.likeness!.basis.is, "thin");
  // A bottle lent its cask is known enough to be held against the recorded one.
  const lent = judge(GLENFIDDICH, "시그나토리 2016 부나하벤 8년 100 프루프");
  assertEquals([lent.badge, lent.likeness!.basis.is], ["neutral", "like"]);
});

Deno.test("a lent cask weighs in the score and is never named", () => {
  // 벤로막 12년 캐스크 스트렝스 states no cask and is lent 버번, the cask
  // 탈리스커 10년 states.
  const like = likeness(
    sheet("탈리스커 10년"),
    sheet("벤로막 12년 캐스크 스트렝스"),
    WHISKY,
  );
  const cask = like.parts.find((part) => part.item === "cask");
  assertEquals(cask?.closeness, 1);
  assertEquals(cask?.sure, SURE.lent);
  const verdict = judge(
    [record("탈리스커 10년")],
    "벤로막 12년 캐스크 스트렝스",
  );
  const basis = verdict.likeness!.basis;
  assert(basis.is === "like");
  assert(!basis.alike.includes("cask") && !basis.unlike.includes("cask"));
  assertEquals(
    verdict.reasons.filter((reason) =>
      "fact" in reason && reason.fact === "cask"
    ),
    [],
  );
});

Deno.test("a malt whose smoke is unknown is never 딱 맞음", () => {
  // Everything else as the recorded bottle, the smoke left unwritten.
  const reader = GROUP_READERS.whisky;
  const blind = {
    ...reader,
    sheet: (b: SheetBottle, maker?: MakerFacts | null) => {
      const made = maker === undefined ? whiskySheet(b) : whiskySheet(b, maker);
      if (b.name !== "글렌피딕 18년") return made;
      const { smoke: _smoke, ...rest } = made.items;
      return { ...made, items: rest };
    },
  };
  const taste = { ...tasteOf(GLENFIDDICH), reader: blind };
  assertEquals(
    likenessVerdict(bottle("글렌피딕 18년"), taste).badge,
    "neutral",
  );
});

Deno.test("more liked bottles in a strand reach further", () => {
  const one = [record("글렌피딕 15년")];
  const four = [
    record("글렌피딕 12년"),
    record("글렌피딕 15년"),
    record("글렌피딕 18년"),
    record("발베니 12년 더블우드"),
  ];
  assertEquals(tasteOf(four).strands.length, 1);
  const RANK = { star: 0, neutral: 1, unfamiliar: 2, caution: 3, no_info: 4 };
  for (const name of SCOTCH) {
    assert(RANK[face(four, name)] <= RANK[face(one, name)], name);
  }
});

Deno.test("the member's own weights, once switched on, widen what a strand reaches", () => {
  // Three sherried malts of three distilleries: what they share is no smoke
  // and the sherry cask, and what differs among them weighs less for this
  // member. Off, the strand keeps the shared weights.
  const sherried = [
    record("맥캘란 12년 셰리 오크"),
    record("더 글렌드로낙 12년"),
    record("발베니 12년 더블우드"),
  ];
  const off = tasteOf(sherried);
  assertEquals(off.strands.length, 1);
  assertEquals(off.strands[0].weights, {});
  const own: GroupNumbers = { ...WHISKY, own: { from: 3, strength: 0.8 } };
  const on = memberTastes(sherried, {
    whisky: { ...GROUP_READERS.whisky, numbers: own },
  }).get("whisky")!;
  const weights = on.strands[0].weights;
  // The distillery differed among the three; no smoke was the same in all.
  assert(weights.producer < WHISKY.items.producer.weight);
  assertEquals(weights.smoke, WHISKY.items.smoke.weight);
  // Another unpeated malt from sherry casks, of a fourth distillery, comes closer.
  const asked = bottle("글렌피딕 18년");
  const closeness = (taste: typeof on) =>
    likenessVerdict(asked, taste).closeness;
  assert(closeness(on) > closeness(off));
});

Deno.test("a recorded bottle little is known of does not hide a match with another", () => {
  // 토민툴 틀라스: a kind and a strength, nothing else written. Beside it
  // 글렌피딕 18년 scores full on the little both state.
  const sparse = record("토민툴 틀라스 스페이사이드 싱글 몰트");
  assertEquals(face(GLENFIDDICH, "글렌피딕 18년"), "star");
  // Recording it too takes no 딱 맞음 away, whichever was recorded first.
  assertEquals(face([sparse, ...GLENFIDDICH], "글렌피딕 18년"), "star");
  assertEquals(face([...GLENFIDDICH, sparse], "글렌피딕 18년"), "star");
  // And a bottle below the line is held against the bottle enough is known of.
  const plain = judge([sparse, ...GLENFIDDICH], "더 글렌드로낙 12년");
  assertEquals(plain.badge, "neutral");
  const basis = plain.likeness!.basis;
  assertEquals(basis.is === "like" && basis.nearest, "글렌피딕 15년");
  // With that record alone nothing can be compared.
  const alone = judge([sparse], "글렌피딕 18년");
  assertEquals(alone.badge, "neutral");
  assertEquals(alone.likeness!.basis, { is: "thin" });
  // And so where the bottle asked about is the one little is known of.
  const asked = judge(GLENFIDDICH, "사부로마루 싱글몰트 6 연인");
  assertEquals(asked.likeness!.basis, { is: "thin" });
});

Deno.test("a mark of too much or too little peat sits where the member felt it, not where the sheet misplaces the bottle", () => {
  // 피트 4칸이 아쉬웠다, of a bottle whose sheet reads hardly any smoke:
  // the mark is of strong peat, and an unpeated malt does not carry it.
  const tooMuch = [
    record("브룩라디 더 클래식 라디", [
      "revisit:wouldAcceptAgain",
      "level:peat:4:disliked",
    ]),
  ];
  assertEquals(face(tooMuch, "글렌피딕 12년") === "caution", false);
  assertEquals(face(tooMuch, "라프로익 10년"), "caution");
  // 피트 2칸이 아쉬웠다, of a heavily peated malt: the mark is of little
  // peat, and another heavily peated malt does not carry it.
  const tooLittle = [
    record("아드벡 10년", [
      "revisit:wouldAcceptAgain",
      "level:peat:2:disliked",
    ]),
  ];
  assertEquals(face(tooLittle, "라가불린 16년") === "caution", false);
  // Where the sheet and the answer agree the mark sits on the bottle's own
  // place: 탈리스커's peat was too much, and bottles as smoky carry it.
  const talisker = [
    record("탈리스커 10년", [
      "revisit:wouldAcceptAgain",
      "level:peat:4:disliked",
    ]),
  ];
  assertEquals(face(talisker, "라프로익 10년"), "caution");
  assertEquals(face(talisker, "글렌피딕 12년") === "caution", false);
});

Deno.test("smoke in a bourbon's brand name is not peat", () => {
  // 스모크 웨건 is a brand; nothing of its making or its notes says smoke.
  assertEquals(sheet("스모크 웨건 스트레이트 버번").items.smoke, {
    scale: 0,
    sure: 1,
  });
  assertEquals(
    face([record("버팔로 트레이스")], "스모크 웨건 스트레이트 버번") ===
      "unfamiliar",
    false,
  );
});

/* -------------------------------------------------------------- the copy */

// The verdict only gives a face and what it rests on. What a member reads
// is written by copy.ts, in the lines and hashtags every other drink has.
const STAR_LINE =
  "평소 민지님께서 좋아하신 특징들을 갖고 있어서 시도해 보셔도 괜찮아요.";
const PLAIN_LINE =
  "평소 민지님께서 좋아하신 위스키와 크게 다르지 않아서, 무난하게 즐기기 좋은 술이에요.";
const NOTHING_READ_LINE =
  "아직 자료가 적은 술이라 민지님께서 기록하신 위스키와 비교하기 어려워요.";
const UNMET_LINE =
  "평소 민지님께서 좋아하신 위스키와는 꽤 다른 특징이 있어요. 부담이라고 하신 적은 없는, 아직 기록에 없는 쪽이에요.";
const MINDED_LINE =
  "평소 민지님께서 부담을 느끼신 특징들을 갖고 있어서 입에 안 맞을 수 있어요.";

Deno.test("a likeness verdict is said in the lines every verdict is said in, one a face", () => {
  const said = (records: Rec[], name: string) =>
    composeCopy(judge(records, name), "민지");
  const sister = said(GLENFIDDICH, "글렌피딕 18년");
  assertEquals(sister.headline, "딱 맞는 PICK");
  assertEquals(sister.sentence, STAR_LINE);
  // The member's own bottle, wanted again.
  assertEquals(said(GLENFIDDICH, "글렌피딕 15년").sentence, STAR_LINE);
  // 무난, held against the recorded bottle: the usual line, whether they
  // share a cask a hashtag can name or nothing it can.
  assertEquals(said(GLENFIDDICH, "더 글렌드로낙 12년").sentence, PLAIN_LINE);
  const blend = judge(GLENFIDDICH, "발렌타인 파이니스트");
  assertEquals([blend.badge, blend.reasons.length], ["neutral", 0]);
  assertEquals(composeCopy(blend, "민지").sentence, PLAIN_LINE);
  // A bottle too little is known of to be held against any: the other line.
  assertEquals(
    said(GLENFIDDICH, "사부로마루 싱글몰트 6 연인").sentence,
    NOTHING_READ_LINE,
  );
  // 낯선: smoke beyond what was drunk.
  assertEquals(
    said(BLUE_AND_GLENFIDDICH, "라프로익 로어").sentence,
    UNMET_LINE,
  );
  // A frame never drunk is a guess, said in a guess's lines.
  const american = said(GLENFIDDICH, "메이커스 마크");
  assertEquals(
    [american.headline, american.sentence],
    ["무난할 것 같아요", "취향에서 크게 벗어나는 특징은 없어요."],
  );
  const peated = said([record("메이커스 마크")], "라프로익 10년");
  assertEquals(
    [peated.headline, peated.sentence],
    ["낯설 것 같아요", "지금까지 드신 기록엔 없던 스모키한 향을 갖고 있어요."],
  );
  // 아쉬운: the bottle they would not have again.
  const refused = [
    record("라프로익 10년", [NOT_AGAIN, "level:body:3:liked"]),
    record("탈리스커 10년"),
  ];
  assertEquals(said(refused, "라프로익 10년").sentence, MINDED_LINE);
});

Deno.test("its hashtags name what it rests on: the maker and casks shared with the recorded bottle, and 피트", () => {
  const tags = (records: Rec[], name: string) =>
    composeCopy(judge(records, name), "민지").tags;
  // The same distillery and the same casks as the recorded bottle.
  assertEquals(tags(GLENFIDDICH, "글렌피딕 18년").slice(0, 3), [
    "#글렌피딕_증류소",
    "#버번_캐스크_숙성",
    "#셰리_캐스크_숙성",
  ]);
  // Another distillery: the cask both aged in. That neither has any smoke
  // is true of most pairs and is not named.
  const doublewood = tags(GLENFIDDICH, "발베니 12년 더블우드");
  assertEquals(doublewood[0], "#셰리_캐스크_숙성");
  assert(!doublewood.includes("#연기향_없는_깔끔함"));
  // Both smoky.
  const laphroaig = [record("라프로익 10년")];
  assertEquals(tags(laphroaig, "아드벡 10년").slice(0, 2), [
    "#버번_캐스크_숙성",
    "#스모키향",
  ]);
  // 낯선 for its smoke, and for having none.
  assertEquals(tags(GLENFIDDICH, "라프로익 10년")[0], "#스모키향");
  assertEquals(tags(laphroaig, "글렌피딕 12년")[0], "#연기향_없는_깔끔함");
  // One of its notes names peat: not said to be clean of smoke.
  assert(!tags(GLENFIDDICH, "탐두 12년").includes("#연기향_없는_깔끔함"));
  // No bourbon is peated, so that is no reason between two bourbons.
  const makers = [record("메이커스 마크")];
  assert(!tags(makers, "버팔로 트레이스").includes("#연기향_없는_깔끔함"));
  assertEquals(tags(makers, "메이커스 마크 46")[0], "#메이커스_마크_증류소");
  // Never more than three reasons, as for every verdict.
  for (const name of ROWS.keys()) {
    assert(judge(BLUE_AND_GLENFIDDICH, name).reasons.length <= 3, name);
  }
});

Deno.test("the very bottle a member recorded takes the face of their own answer", () => {
  // 무난하게 괜찮았어요 of the 12, 꼭 다시 of its sister. Beside the sister
  // alone the 12 would be 딱 맞음; recorded, it is what the member said of it.
  const accepted = [
    record("글렌피딕 12년", ["revisit:wouldAcceptAgain", "level:body:3:liked"]),
    record("글렌피딕 18년"),
  ];
  assertEquals(face([accepted[1]], "글렌피딕 12년"), "star");
  assertEquals(face(accepted, "글렌피딕 12년"), "neutral");
  assertEquals(judge(accepted, "글렌피딕 12년").likeness!.basis, {
    is: "same",
    revisit: "would_accept_again",
  });
  assertEquals(face(accepted, "글렌피딕 18년"), "star");
  // Not wanted again: 아쉬운 as that very bottle, whatever else was marked.
  const refused = [
    record("탈리스커 10년", [
      "revisit:wouldAcceptAgain",
      "level:peat:4:disliked",
    ]),
    record("라프로익 10년", [NOT_AGAIN, "level:body:3:liked"]),
  ];
  assertEquals(face(refused, "라프로익 10년"), "caution");
  assertEquals(judge(refused, "라프로익 10년").likeness!.basis, {
    is: "minded_bottle",
    name: "라프로익 10년",
    very: true,
  });
  // And the bottle whose peat they minded, taken as 무난하게 괜찮았어요, is
  // theirs: not a bottle that carries their own mark.
  assertEquals(face(refused, "탈리스커 10년"), "neutral");
});

/* ----------------------------------------------------------- the service */

class FakeRepository implements TasteFitRepository {
  constructor(
    private readonly records: RecordForFit[],
    private readonly products: TasteFitProductRow[],
  ) {}
  loadReader(): Promise<TasteFitReader> {
    return Promise.resolve({ active: true, display_name: "민지" });
  }
  loadRecords(): Promise<RecordForFit[]> {
    return Promise.resolve(this.records);
  }
  loadProducts(ids: readonly string[]): Promise<TasteFitProductRow[]> {
    return Promise.resolve(this.products.filter((p) => ids.includes(p.id)));
  }
}
const productOf = (name: string): TasteFitProductRow => {
  const { item, profile } = rows(rowOf(name));
  return productRow(item, profile);
};

Deno.test("the service judges a whisky by likeness for a member with a whisky record, best fit first", async () => {
  const asked = ["라프로익 로어", "더 글렌드로낙 12년", "글렌피딕 18년"];
  const repository = new FakeRepository(GLENFIDDICH, asked.map(productOf));
  const answer = await fitOfBottlesForUser(repository, "user", asked);
  assertEquals(answer.has_cards, true);
  assertEquals(
    answer.verdicts.map((v) => [v.drink_id, v.badge, v.shown, v.guessed]),
    [
      ["라프로익 로어", "unfamiliar", true, false],
      ["더 글렌드로낙 12년", "neutral", true, false],
      ["글렌피딕 18년", "star", true, false],
    ],
  );
  const [lore, glendronach, sister] = answer.verdicts;
  // A list puts the closest first, face by face.
  assert(sister.rank < glendronach.rank && glendronach.rank < lore.rank);
  assertEquals(sister.headline, "딱 맞는 PICK");
  assertEquals(sister.sentence, STAR_LINE);
  assert(sister.tags.includes("#글렌피딕_증류소"));
  assert(lore.tags.includes("#스모키향"));
});

Deno.test("the service lists a whisky of a frame never drunk as a guess, outside the judged", async () => {
  const asked = ["메이커스 마크", "글렌피딕 18년"];
  const repository = new FakeRepository(GLENFIDDICH, asked.map(productOf));
  const answer = await fitOfBottlesForUser(repository, "user", asked);
  assertEquals(
    answer.verdicts.map((v) => [v.drink_id, v.badge, v.shown, v.guessed]),
    [
      ["메이커스 마크", "neutral", false, true],
      ["글렌피딕 18년", "star", true, false],
    ],
  );
  assertEquals(answer.verdicts[0].headline, "무난할 것 같아요");
});

Deno.test("a member with no whisky record is still guessed at the older way", async () => {
  const repository = new FakeRepository([], [productOf("글렌피딕 18년")]);
  const answer = await fitOfBottlesForUser(repository, "user", [
    "글렌피딕 18년",
  ]);
  assertEquals(answer.has_cards, false);
  assertEquals(answer.verdicts[0].shown, false);
});

Deno.test("a whisky's page draws 피트 from the smoke its verdict reads, on the steps a record's 피트 answer stands for", () => {
  const peat = (name: string) =>
    shownGauges(productOf(name)).find((gauge) => gauge.axis === "peat")
      ?.level;
  // A house that peats heavily, a medium one, a light one, none.
  assertEquals(peat("라프로익 10년"), 5);
  assertEquals(peat("탈리스커 10년"), 4);
  assertEquals(peat("하이랜드 파크 12년"), 2);
  assertEquals(peat("글렌피딕 12년"), 1);
  // A label saying so, whatever the house: 헤빌리 피티드, 언피티드.
  assertEquals(
    peat("글렌스코샤 9년 캠벨타운 몰트 페스티벌 2025 헤빌리 피티드"),
    4,
  );
  assertEquals(peat("벤로막 언피티드 12년"), 1);
  // A bourbon is not peated unless it says so.
  assertEquals(peat("메이커스 마크"), 1);
  // A bottling whose distillery's smoke nobody wrote draws no 피트.
  assertEquals(peat("시그나토리 2016 부나하벤 8년 100 프루프"), undefined);
  // Found heavily peated, it draws the top step; the strength is the gauge's
  // to tell, not a fact of its own beside 피트 처리 맥아.
  const signatory = productOf("시그나토리 2016 부나하벤 8년 100 프루프");
  const heavy: TasteFitProductRow = {
    ...signatory,
    bottle: {
      ...signatory.bottle,
      processes: [
        ...signatory.bottle.processes,
        "peated_malt",
        "heavily_peated_malt",
      ],
    },
    product: {
      ...signatory.product,
      processes: [
        ...(signatory.product.processes ?? []),
        "peated_malt",
        "heavily_peated_malt",
      ],
    },
  };
  assertEquals(
    shownGauges(heavy).find((gauge) => gauge.axis === "peat")?.level,
    5,
  );
  const made = productFacts(heavy.product).filter((f) => f.kind === "process")
    .map((f) => f.label);
  assert(made.includes("피트 처리 맥아"), made.join());
  assert(!made.includes("강한 피트 맥아"), made.join());
  // In the questionnaire's order and words, with its ends.
  const gauge = shownGauges(productOf("라프로익 10년")).find((g) =>
    g.axis === "peat"
  )!;
  assertEquals([gauge.label, gauge.ends], ["피트", ["논피트", "강한 피트"]]);
});
