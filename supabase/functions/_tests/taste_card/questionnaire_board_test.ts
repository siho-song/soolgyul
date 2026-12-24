// The questionnaire the app is given for one drink: the aroma menu, the
// gauges and the look its category and kind are asked, and the endpoint
// that serves it.
import taxonomy from "../../../../config/catalog/enrichment_taxonomy_v2.json" with {
  type: "json",
};
import served from "../fixtures/questionnaires.json" with { type: "json" };
import { assert as check, same as equal } from "../helpers/assert.ts";
import {
  aromaMenuName,
  aromaMenus,
  questionnaireFor,
  questionPlace,
} from "../../_shared/taste_card/questions/questionnaire.ts";
import { handleQuestionnaireRequest } from "../../questionnaires/index.ts";
import { senseChoices } from "../../_shared/record_reading/dictionary/aromas.ts";

const DRINK = "00000000-0000-4000-8000-000000000001";

const offered = new Set(
  senseChoices()
    .filter((choice) =>
      choice.of === "descriptor" && choice.said_of.includes("aroma")
    )
    .map((choice) => choice.key),
);

Deno.test("questionnaire: the shared fixture is what the server serves", () => {
  // The app's tests draw their questions from this file.
  for (const [place, questionnaire] of Object.entries(served)) {
    const [category, kind] = place.split("/");
    equal(
      questionnaireFor(DRINK, category, kind === "" ? null : kind),
      questionnaire,
      place,
    );
  }
});

Deno.test("questionnaire: a drink gets the aroma menu of its category and kind", () => {
  const menuOfKind: Record<string, string> = {
    red_wine: "wine_red",
    white_wine: "wine_white_sparkling_rose",
    sparkling_wine: "wine_white_sparkling_rose",
    rose_wine: "wine_white_sparkling_rose",
    orange_wine: "wine_white_sparkling_rose",
    fortified_wine: "wine_fortified",
    port_wine: "wine_fortified",
    sherry_wine: "wine_fortified",
    madeira_wine: "wine_fortified",
    vermouth: "wine_fortified",
    flavored_wine: "wine_red",
    sweet_white_wine: "wine_white_sparkling_rose",
    sweet_red_wine: "wine_red",
    single_malt_whisky: "whisky_malt_blended",
    blended_whisky: "whisky_malt_blended",
    blended_malt_whisky: "whisky_malt_blended",
    single_pot_still_whisky: "whisky_malt_blended",
    grain_whisky: "whisky_malt_blended",
    bourbon: "whisky_american",
    rye_whisky: "whisky_american",
    tennessee_whisky: "whisky_american",
    corn_whisky: "whisky_american",
    wheat_whisky: "whisky_american",
    american_whisky: "whisky_american",
    junmai: "sake",
    ginjo: "sake",
    daiginjo: "sake",
    junmai_ginjo: "sake",
    junmai_daiginjo: "sake",
    honjozo: "sake",
    futsushu: "sake",
    takju: "korean_takju_yakju",
    yakju: "korean_takju_yakju",
    korean_cheongju: "korean_takju_yakju",
    gwahaju: "korean_takju_yakju",
    distilled_soju: "korean_distilled_soju",
    diluted_soju: "korean_distilled_soju",
    korean_fruit_wine: "korean_fruit_wine",
  };
  const categoryOfKind = Object.fromEntries(
    (taxonomy as unknown as {
      primary_styles: { style_key: string; category_key: string }[];
    }).primary_styles.map((row) => [row.style_key, row.category_key]),
  );
  equal(Object.keys(menuOfKind).sort(), Object.keys(categoryOfKind).sort());
  for (const [kind, menu] of Object.entries(menuOfKind)) {
    equal(aromaMenuName(categoryOfKind[kind], kind), menu, kind);
  }
  equal(new Set(Object.values(menuOfKind)).size, 9);
  // No kind, or one the category does not have: its widest menu.
  for (const kind of [null, "unknown", "bourbon"]) {
    equal(aromaMenuName("wine", kind), "wine_red");
    equal(aromaMenuName("sake", kind), "sake");
    equal(aromaMenuName("korean_traditional", kind), "korean_takju_yakju");
  }
  for (const kind of [null, "unknown", "white_wine"]) {
    equal(aromaMenuName("whisky", kind), "whisky_malt_blended");
  }
  // Any other category is asked as a malt whisky.
  for (const category of [null, "unknown", "beer"]) {
    equal(aromaMenuName(category, "bourbon"), "whisky_malt_blended");
  }
});

Deno.test("questionnaire: the menus draw every offered aroma once each, and no other", () => {
  const inMenus = new Set<string>();
  for (const [name, menu] of Object.entries(aromaMenus())) {
    check(menu.groups.length > 0, name);
    const keys = menu.groups.flatMap((group) => {
      check(group.title !== "" && group.aromas.length > 0, name);
      return group.aromas;
    });
    equal(new Set(keys).size, keys.length, name);
    for (const key of keys) {
      check(offered.has(key), `${name}: ${key}`);
      inMenus.add(key);
    }
  }
  equal(inMenus.size, 136);
  equal([...inMenus].sort(), [...offered].sort());
});

Deno.test("questionnaire: menus differ where the drinks do", () => {
  const keys = (category: string, kind: string) =>
    questionnaireFor(DRINK, category, kind).aroma_menu.flatMap((group) =>
      group.aroma_keys
    );
  check(keys("whisky", "single_malt_whisky").includes("peat"));
  check(!keys("whisky", "bourbon").includes("peat"));
  check(keys("whisky", "bourbon").includes("corn"));
  check(keys("wine", "red_wine").includes("blackberry"));
  check(!keys("wine", "white_wine").includes("blackberry"));
  check(keys("wine", "port_wine").includes("raisin"));
  check(keys("sake", "junmai").includes("nuruk"));
  check(!keys("sake", "junmai").includes("smoke"));
  check(keys("korean_traditional", "takju").includes("mugwort"));
  equal(keys("korean_traditional", "korean_fruit_wine").slice(0, 2), [
    "omija_bokbunja",
    "blackberry",
  ]);
});

Deno.test("questionnaire: the kind decides the gauges and the look", () => {
  const palate = (category: string, kind: string | null) =>
    questionnaireFor(DRINK, category, kind).gauges.palate.map((g) => g.axis);
  equal(palate("wine", "sparkling_wine"), [
    "sweetness",
    "acidity",
    "body",
    "sparkling",
  ]);
  equal(palate("sake", null), ["sweetness", "acidity", "umami", "body"]);
  const look = (category: string, kind: string | null) =>
    questionnaireFor(DRINK, category, kind).look.map((choice) => choice.field);
  equal(look("wine", "red_wine"), ["appearance", "appearance_texture"]);
  equal(look("korean_traditional", "takju"), ["appearance_texture"]);
  equal(look("sake", "junmai"), []);
  // The groups are named as the questionnaire and the note name them.
  const labels = (category: string, kind: string | null) =>
    questionnaireFor(DRINK, category, kind).look.map((choice) => choice.label);
  equal(labels("wine", "red_wine"), ["색상", "점성"]);
  equal(labels("korean_traditional", "takju"), ["탁도"]);
  // A sparkling wine is noted on the white wine's colours.
  equal(
    questionnaireFor(DRINK, "wine", "sparkling_wine").look[0].options,
    questionnaireFor(DRINK, "wine", "white_wine").look[0].options,
  );
});

Deno.test("questionnaire: a bottle is placed by the kind as it is called now", () => {
  // A kind kept under an older name is asked as the kind it is now.
  equal(questionPlace("whisky", "single_grain_whisky"), {
    category: "whisky",
    kind: "grain_whisky",
  });
  // A kind its category does not have is dropped.
  equal(questionPlace("wine", "bourbon"), { category: "wine", kind: null });
  equal(questionPlace("wine", null), { category: "wine", kind: null });
  equal(questionPlace("beer", "lager"), null);
  equal(questionPlace(undefined, "red_wine"), null);
});

async function ask(
  body: unknown,
  kinds: Record<string, { category_key: string; style_key: string | null }>,
): Promise<Response> {
  return await post("", body, (id) => {
    const kind = kinds[id];
    return kind
      ? {
        category: { category_key: kind.category_key },
        style_key: kind.style_key,
      }
      : null;
  });
}

async function post(
  path: string,
  body: unknown,
  item: (id: string) => Record<string, unknown> | null,
): Promise<Response> {
  return await handleQuestionnaireRequest(
    new Request(`https://example.test/functions/v1/questionnaires${path}`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(body),
    }),
    (id) => Promise.resolve(item(id)),
    () => Promise.resolve(null),
  );
}

Deno.test("questionnaire endpoint: serves the drink's questionnaire", async () => {
  const response = await ask({ drink_id: DRINK }, {
    [DRINK]: { category_key: "wine", style_key: "red_wine" },
  });
  equal(response.status, 200);
  equal(await response.json(), served["wine/red_wine"]);
});

Deno.test("questionnaire endpoint: refuses a drink it cannot ask about", async () => {
  for (
    const [body, kinds, status, code] of [
      [{ drink_id: "x" }, {}, 400, "drink_id_invalid"],
      [{}, {}, 400, "drink_id_invalid"],
      [{ drink_id: DRINK }, {}, 404, "catalog_item_not_found"],
      [
        { drink_id: DRINK },
        { [DRINK]: { category_key: "beer", style_key: null } },
        404,
        "catalog_item_not_found",
      ],
    ] as const
  ) {
    const response = await ask(body, kinds);
    equal(response.status, status);
    equal(await response.json(), { error_code: code });
  }
});

Deno.test("facts endpoint: says who makes a wine and its grapes, to a visitor too", async () => {
  const wine = {
    category: { category_key: "wine" },
    style_key: "red_wine",
    producer: { producer_key: "no_such_house", name_ko: "몬테스" },
    grape_variety_keys: ["cabernet_sauvignon", "merlot"],
  };
  const response = await post("/facts", { drink_id: DRINK }, () => wine);
  equal(response.status, 200);
  equal(await response.json(), {
    producer: "몬테스",
    grapes: ["까베르네 소비뇽", "메를로"],
  });
  const bare = await post(
    "/facts",
    { drink_id: DRINK },
    () => ({ category: { category_key: "wine" }, style_key: "red_wine" }),
  );
  equal(await bare.json(), { producer: null, grapes: [] });
  const none = await post("/facts", { drink_id: DRINK }, () => null);
  equal(none.status, 404);
});
