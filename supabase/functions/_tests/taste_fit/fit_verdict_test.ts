import "../producer_styles_fixture.ts";
import { assert, assertEquals } from "jsr:@std/assert@1";
import { readRecord } from "../../_shared/record_reading/read_record.ts";
import { catalogProduct } from "../../_shared/record_reading/record/record_builder.ts";
import {
  producerByKey,
  regionalStyleByKey,
} from "../../_shared/record_reading/dictionary/dictionary.ts";
import { recordFrom } from "../helpers/card_fixture_record.ts";
import { badgeForBottle } from "../../_shared/taste_fit/badge_for_bottle.ts";
import { composeCopy } from "../../_shared/taste_fit/copy.ts";
import {
  expectedLevels,
  factsOf,
  type FitBottle,
} from "../../_shared/taste_fit/fit_bottle.ts";
import { preferencesFromRecords } from "../../_shared/taste_fit/preferences_from_records.ts";
import { productRow } from "../../_shared/taste_fit/repository.ts";

type Row = {
  name: string;
  category: string;
  style: string;
  region?: string;
  grapes?: string[];
  producer?: string;
  processes?: string[];
  levels: Record<string, number>;
  /** Levels copied from the kind (source grade 4). */
  kindLevels?: string[];
  aromas?: string[];
  palate?: string[];
};

/** The catalog's two rows of a bottle, as the store reads them. */
function rows(bottle: Row) {
  const item = {
    id: bottle.name,
    name_ko: bottle.name,
    style_key: bottle.style,
    region_key: bottle.region ?? null,
    grape_variety_keys: bottle.grapes ?? [],
    production_process_keys: bottle.processes ?? [],
    ingredient_keys: [],
    abv_percent: null,
    category: { category_key: bottle.category },
    producer: bottle.producer
      ? {
        producer_key: bottle.producer,
        name_ko: bottle.producer,
        name_en: null,
      }
      : null,
  };
  const profile = {
    alcohol_item_id: bottle.name,
    ...bottle.levels,
    level_sources: Object.fromEntries(
      Object.keys(bottle.levels).map((
        key,
      ) => [key, bottle.kindLevels?.includes(key) ? 4 : 1]),
    ),
    aroma_tags: bottle.aromas ?? [],
    palate_tags: bottle.palate ?? [],
    finish_tags: [],
  };
  return { item, profile };
}
const fit = (bottle: Row): FitBottle => {
  const { item, profile } = rows(bottle);
  return productRow(item, profile).bottle;
};
const recordOf = (bottle: Row, keys: string[]) => {
  const { item, profile } = rows(bottle);
  const { answers, bottle: read } = readRecord(
    recordFrom(bottle.name, keys, catalogProduct(item, profile)),
  );
  return { answers, bottle: read };
};

// The catalog's values for these bottles, read on 2026-11-30.
const BAROLO_PRUNOTTO: Row = {
  name: "프루노토 부시아 바롤로",
  category: "wine",
  style: "red_wine",
  region: "it_barolo",
  grapes: ["nebbiolo"],
  producer: "prunotto",
  levels: { sweetness: 1, acidity: 4, astringency: 2, body: 3 },
  aromas: ["berry", "earth", "floral", "oak", "strawberry", "rose"],
};
const BAROLO_GRIMALDI: Row = {
  name: "지아코모 그리말디 바롤로 르 꼬스트",
  category: "wine",
  style: "red_wine",
  region: "it_barolo",
  grapes: ["nebbiolo"],
  producer: "az_agr_grimaldi_giacomo_s",
  levels: {
    sweetness: 1,
    acidity: 4,
    astringency: 4,
    body: 4,
    finish_length: 4,
  },
  aromas: ["berry", "mineral", "spice", "blueberry", "liquorice"],
};
const BEAUJOLAIS: Row = {
  name: "루이 자도 쌩 따무르",
  category: "wine",
  style: "red_wine",
  region: "fr_beaujolais",
  grapes: ["gamay"],
  producer: "louis_jadot",
  levels: { sweetness: 1, acidity: 4, astringency: 2, body: 2 },
  aromas: ["floral", "violet"],
};
const LAPHROAIG_QC: Row = {
  name: "라프로익 쿼터 캐스크",
  category: "whisky",
  style: "single_malt_whisky",
  region: "gb_islay",
  producer: "laphroaig",
  processes: ["cask_finishing", "ex_bourbon_cask", "peated_malt"],
  levels: { sweetness: 3, acidity: 2, body: 4, finish_length: 4 },
  aromas: ["cream", "peat", "coconut", "banana", "saline"],
};
const LAPHROAIG_10: Row = {
  name: "라프로익 10년",
  category: "whisky",
  style: "single_malt_whisky",
  region: "gb_islay",
  producer: "laphroaig",
  processes: ["ex_bourbon_cask", "peated_malt"],
  levels: { sweetness: 1, acidity: 2, body: 4, finish_length: 4 },
  aromas: ["peat", "smoke", "mineral"],
};

const OBAN_10: Row = {
  name: "오반 10년 스페셜 릴리즈",
  category: "whisky",
  style: "single_malt_whisky",
  region: "gb_highland",
  producer: "oban",
  processes: ["cask_finishing", "cask_strength", "ex_sherry_cask"],
  levels: { sweetness: 3, acidity: 2, body: 4, finish_length: 4 },
  aromas: ["saline", "citrus", "orange"],
  palate: ["sweet_aromatic", "smoke", "saline"],
};
const BONNES_MARES: Row = {
  name: "도멘 제라드 뻬라조 본 마르 그랑 크뤼",
  category: "wine",
  style: "red_wine",
  region: "fr_morey_st_denis",
  grapes: ["pinot_noir"],
  levels: {
    sweetness: 1,
    acidity: 2,
    astringency: 3,
    body: 3,
    finish_length: 4,
  },
  aromas: ["berry", "clove", "floral", "mineral", "pepper", "plum", "rose"],
};
const GAMBAL: Row = {
  name: "알렉스 감발 부르고뉴 피노 누아 레 두 빠삐",
  category: "wine",
  style: "red_wine",
  region: "fr_bourgogne",
  grapes: ["pinot_noir"],
  levels: { sweetness: 1, acidity: 3, astringency: 4, body: 3 },
  aromas: ["fermentation", "oak", "yeast"],
};
const BAROLO_CANNUBI: Row = {
  name: "이. 피라 에 필리 바롤로 깐누비",
  category: "wine",
  style: "red_wine",
  region: "it_barolo",
  grapes: ["nebbiolo"],
  levels: {
    sweetness: 1,
    acidity: 4,
    astringency: 4,
    body: 5,
    finish_length: 5,
  },
  aromas: ["berry", "floral", "rose", "wood", "plum", "cherry", "oak"],
};
const BARBARESCO: Row = {
  name: "벨 꼴레 바르바레스코 빠요레",
  category: "wine",
  style: "red_wine",
  region: "it_barbaresco",
  grapes: ["nebbiolo"],
  levels: { sweetness: 1, acidity: 3, astringency: 3, body: 3 },
  aromas: ["coffee", "floral", "pepper", "rose", "orange"],
};
const CARLO_ROSSI: Row = {
  name: "칼로 로씨 캘리포니아 화이트",
  category: "wine",
  style: "white_wine",
  region: "us_california",
  grapes: ["colombard", "chenin_blanc"],
  levels: { sweetness: 3, acidity: 2, astringency: 1, body: 2 },
  aromas: ["apple", "citrus", "floral", "lemon", "white_flower"],
};

Deno.test("a wine is expected to taste like its style, and its own number replaces that only when it differs clearly", () => {
  const style = regionalStyleByKey("barolo_red")!.taste!;
  const levels = expectedLevels(fit(BAROLO_PRUNOTTO));
  // 산미 4 read against the style's 5: a step apart, the style stands.
  assertEquals(style.acidity.step, 5);
  assertEquals(levels.acidity, { level: 5, of: "facts" });
  // 타닌 2 read against the style's 5: clearly another bottle, its own number stands.
  assertEquals(style.astringency.step, 5);
  assertEquals(levels.astringency, { level: 2, of: "bottle" });
});

Deno.test("a maker's house style and the kind fill only what nothing else says", () => {
  const house = producerByKey("laphroaig")!.taste!;
  const read = expectedLevels(fit(LAPHROAIG_QC));
  // A whisky has no style of place or grape: its own numbers stand.
  assertEquals(read.body, { level: 4, of: "bottle" });
  const unread = expectedLevels(fit({ ...LAPHROAIG_QC, levels: {} }));
  if (house.body?.step) {
    assertEquals(unread.body, { level: house.body.step, of: "maker" });
  }
  // A number copied from the kind is the kind's.
  const copied = expectedLevels(
    fit({ ...BEAUJOLAIS, region: undefined, grapes: [], kindLevels: ["body"] }),
  );
  assertEquals(copied.body?.of, "kind");
});

Deno.test("what a drinker knows a bottle by differs by drink", () => {
  const kinds = (bottle: Row) => factsOf(fit(bottle)).map((fact) => fact.kind);
  assertEquals(kinds(BAROLO_PRUNOTTO), ["style", "grape", "producer"]);
  assertEquals(kinds(LAPHROAIG_QC), ["producer", "cask"]);
});

Deno.test("a bottle of the style the reader wanted again is like it; one of the distillery they would not have again is a caution", () => {
  const wanted = preferencesFromRecords([
    recordOf(BAROLO_GRIMALDI, ["revisit:wantAgain", "level:body:4:liked"]),
  ]);
  const barolo = badgeForBottle(fit(BAROLO_CANNUBI), wanted);
  assert(
    barolo.reasons.some((reason) =>
      "fact" in reason && reason.fact === "style" && reason.name === "바롤로"
    ),
    JSON.stringify(barolo.reasons),
  );
  assert(composeCopy(barolo, null).tags.includes("#바롤로_산지"));
  // Another place and grape is held on its taste alone.
  const beaujolais = badgeForBottle(fit(BEAUJOLAIS), wanted);
  assert(!beaujolais.reasons.some((reason) => "fact" in reason));

  const minded = preferencesFromRecords([
    recordOf(LAPHROAIG_10, ["revisit:doNotWantAgain", "level:body:4:liked"]),
  ]);
  const quarter = badgeForBottle(fit(LAPHROAIG_QC), minded);
  assertEquals(quarter.badge, "caution");
  assert(composeCopy(quarter, null).tags.includes("#라프로익_증류소"));
});

Deno.test("a value the reader liked in one bottle and minded in another speaks neither way", () => {
  const preferences = preferencesFromRecords([
    recordOf(BAROLO_GRIMALDI, [
      "revisit:wantAgain",
      "level:sweetness:1:liked",
      "level:body:4:liked",
    ]),
    recordOf(BEAUJOLAIS, ["revisit:unsure", "level:sweetness:1:disliked"]),
  ]);
  // Nearly every red sits on 1; the like keeps its weight against the burden.
  assert(badgeForBottle(fit(BAROLO_GRIMALDI), preferences).badge !== "caution");
});

Deno.test("the bottle the reader wanted again is a match, and the one they would not have again a caution", () => {
  for (const bottle of [BAROLO_GRIMALDI, LAPHROAIG_10]) {
    const liked = preferencesFromRecords([
      recordOf(bottle, [
        "revisit:wantAgain",
        "level:body:4:liked",
        "level:finish_length:4:liked",
      ]),
    ]);
    assertEquals(badgeForBottle(fit(bottle), liked).badge, "star", bottle.name);
    const minded = preferencesFromRecords([
      recordOf(bottle, ["revisit:doNotWantAgain", "level:body:4:disliked"]),
    ]);
    assertEquals(
      badgeForBottle(fit(bottle), minded).badge,
      "caution",
      bottle.name,
    );
  }
});

Deno.test("a wine's touch of smoke is no peated malt", () => {
  const preferences = preferencesFromRecords([
    recordOf(BAROLO_GRIMALDI, ["revisit:unsure", "level:body:4:liked"]),
  ]);
  const smoky = {
    ...BAROLO_GRIMALDI,
    name: "연기 노트가 있는 바롤로",
    aromas: [...BAROLO_GRIMALDI.aromas!, "smoke"],
  };
  const verdict = badgeForBottle(fit(smoky), preferences);
  assert(verdict.badge !== "unfamiliar", JSON.stringify(verdict));
  // A peated whisky to a reader who never met smoke in a whisky is.
  const malt = preferencesFromRecords([
    recordOf({
      ...LAPHROAIG_10,
      name: "버번 캐스크 몰트",
      producer: undefined,
      processes: ["ex_bourbon_cask"],
      aromas: ["vanilla", "pear"],
    }, [
      "revisit:unsure",
      "level:body:4:liked",
    ]),
  ]);
  assertEquals(badgeForBottle(fit(LAPHROAIG_QC), malt).badge, "unfamiliar");
});

Deno.test("aromas of one family picked in one record are one preference", () => {
  const mine = preferencesFromRecords([
    recordOf(BEAUJOLAIS, [
      "revisit:unsure",
      "aroma:nose:strawberry:disliked",
      "aroma:nose:raspberry:disliked",
    ]),
  ]).get("wine")!;
  const families = mine.aromas.map((line) => `${line.family}:${line.side}`);
  assertEquals(families.length, new Set(families).size);
});

Deno.test("sweetness is the bottle's own: a style says little of the sugar a maker leaves", () => {
  assertEquals(expectedLevels(fit(CARLO_ROSSI)).sweetness, {
    level: 3,
    of: "bottle",
  });
});

Deno.test("a whisky's passing smoke note is no meeting with a peated malt", () => {
  const preferences = preferencesFromRecords([
    recordOf(OBAN_10, ["revisit:wantAgain", "level:body:4:liked"]),
  ]);
  assertEquals(
    badgeForBottle(fit(LAPHROAIG_QC), preferences).badge,
    "unfamiliar",
  );
});

Deno.test("a bottle a step bigger than everything the reader liked on several dimensions is no 딱 맞음", () => {
  const burgundy = preferencesFromRecords([
    recordOf(BONNES_MARES, [
      "revisit:wantAgain",
      "level:acidity:2:liked",
      "level:tannin:3:liked",
      "level:body:3:liked",
      "level:finish_length:4:liked",
    ]),
    recordOf(GAMBAL, [
      "revisit:wantAgain",
      "level:acidity:3:liked",
      "level:tannin:4:liked",
      "level:body:3:liked",
    ]),
  ]);
  const barolo = badgeForBottle(fit(BAROLO_CANNUBI), burgundy);
  assert(barolo.badge !== "star", JSON.stringify(barolo));
});

Deno.test("a fact is tagged by its first name, one of each kind", () => {
  const wanted = preferencesFromRecords([
    recordOf(BAROLO_GRIMALDI, ["revisit:wantAgain", "level:body:4:liked"]),
  ]);
  const { tags } = composeCopy(badgeForBottle(fit(BARBARESCO), wanted), null);
  assert(tags.includes("#네비올로_품종"), tags.join(" "));
  assert(!tags.some((tag) => /[()·]/.test(tag)), tags.join(" "));
});

Deno.test("one minded aroma does not outweigh a bottle the reader's other answers meet", () => {
  const preferences = preferencesFromRecords([
    recordOf(BAROLO_GRIMALDI, [
      "revisit:wantAgain",
      "level:body:4:liked",
      "level:finish_length:4:liked",
    ]),
    recordOf(BEAUJOLAIS, ["revisit:unsure", "aroma:nose:rose:disliked"]),
  ]);
  const verdict = badgeForBottle(fit(BAROLO_CANNUBI), preferences);
  // Held back from 딱 맞음, not turned into 아쉬움.
  assertEquals(verdict.badge, "neutral", JSON.stringify(verdict));
});

const CAMBRAS: Row = {
  name: "깜브라스 미디엄 스위트",
  category: "wine",
  style: "red_wine",
  region: "fr_bordeaux",
  grapes: ["carignan", "grenache", "cabernet_sauvignon", "merlot"],
  levels: { sweetness: 4, acidity: 2, astringency: 2, body: 3 },
  aromas: ["plum", "apricot"],
};

Deno.test("liking a dry red says little among dry reds, and much against a sweet one", () => {
  const preferences = preferencesFromRecords([
    recordOf(BAROLO_GRIMALDI, [
      "revisit:wantAgain",
      "level:sweetness:1:liked",
    ]),
  ]);
  const verdict = badgeForBottle(fit(CAMBRAS), preferences);
  assertEquals(verdict.badge, "unfamiliar", JSON.stringify(verdict));
});

Deno.test("a bottle wanted again is liked as it is on what its gauges left unsaid, less surely", () => {
  const wine = preferencesFromRecords([
    recordOf(BAROLO_GRIMALDI, ["revisit:wantAgain", "level:body:4:liked"]),
  ]).get("wine")!;
  const acidity = wine.tastes.filter((line) => line.axis === "acidity");
  assertEquals(acidity.length, 1);
  assertEquals(acidity[0].side, "like");
  assert(acidity[0].weight < 1);
  // A bottle only accepted again, or not wanted, says nothing unsaid.
  const unsure = preferencesFromRecords([
    recordOf(BAROLO_GRIMALDI, ["revisit:unsure", "level:body:4:liked"]),
  ]).get("wine")!;
  assert(!unsure.tastes.some((line) => line.axis === "acidity"));
});
