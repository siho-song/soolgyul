import cases from "../../../../tests/fixtures/catalog_product_cases.json" with {
  type: "json",
};
import { catalogStrength } from "../../_shared/catalog/product_facts.ts";
import {
  catalogLevels,
  displayLevelEstimates,
} from "../../_shared/record_reading/facts/level_sources.ts";
import {
  buildKindSpreads,
  spreadBottle,
} from "../../_shared/record_reading/facts/kind_spreads_build.ts";
import { mainGrape } from "../../_shared/record_reading/wine_composition.ts";
import { productRow } from "../../_shared/taste_fit/repository.ts";
import { assert, same } from "../helpers/assert.ts";

const wine = { category_key: "wine", style_key: "red_wine", region_key: null };

Deno.test("product facts: collection and server accept the same strength and grade cases", () => {
  for (const [value, source, expected] of cases.levels) {
    const { levels, observed, levelSources } = catalogLevels({
      body: value,
      level_sources: { body: source },
    });
    same(observed.body, expected === 1 ? value : undefined);
    same(levelSources.body, expected === 1 ? source : undefined);
    same(levels.body, expected === 1 ? value : undefined);
    same(
      displayLevelEstimates(
        { body: value, level_sources: { body: source } },
        [],
      ).body,
      expected === 4 ? value : undefined,
    );
  }
  for (const [row, expected] of cases.strengths) {
    same(
      catalogStrength(row as Record<string, unknown>)?.kind ?? null,
      expected,
    );
  }
});

Deno.test("product facts: composition, card, fit and population agree, regardless of list order", () => {
  for (const [keys, shares, conflict, leader] of cases.blends) {
    const grapes = keys as string[];
    for (const order of [grapes, [...grapes].reverse()]) {
      const item = {
        ...wine,
        category: wine,
        grape_variety_keys: order,
        grape_shares: shares,
      };
      const { product, bottle, grape_shares } = productRow(item, null);
      same(Boolean(product.wine?.issues.length), conflict);
      same(mainGrape(bottle), leader);
      same(
        spreadBottle({ ...wine, grapes: order, grape_shares: shares })
          .leadingGrape,
        leader,
      );
      if (conflict) same(grape_shares, {});
    }
  }
});

Deno.test("product facts: an explicit grape survives a label colour mismatch, holds stay local", () => {
  const item = {
    ...wine,
    category: wine,
    style_key: "sparkling_wine",
    grape_variety_keys: ["pinot_noir"],
    name_ko: "피노 누아",
  };
  same(mainGrape(productRow(item, null).bottle), "pinot_noir");
  const held = productRow({
    ...item,
    fit_review_fields: ["grape_variety_keys"],
  }, null);
  same(held.bottle.grapes, []);
  same(mainGrape(held.bottle), null);
  const sake = {
    category: { category_key: "sake" },
    style_key: "junmai",
    rice_polishing_percent: 55.5,
    abv_min_percent: 15,
    abv_max_percent: 16,
    ingredient_keys: ["rice_yamada_nishiki"],
  };
  const ready = productRow(sake, null);
  same(ready.bottle.rice_polishing_percent, 55.5);
  for (const invalid of [0, -1, 100.1, 56.55, "55"]) {
    same(
      productRow({ ...sake, rice_polishing_percent: invalid }, null).bottle
        .rice_polishing_percent,
      undefined,
    );
  }
  same(ready.bottle.abv_range, { kind: "range", low: 15, high: 16 });
  same(ready.bottle.abv, null);
  same(ready.bottle.ingredients, ["rice_yamada_nishiki"]);
  const partial = productRow(
    { ...sake, fit_review_fields: ["rice_varieties"] },
    null,
  );
  same(partial.bottle.ingredients, []);
  same(partial.bottle.rice_polishing_percent, 55.5);
  same(
    productRow({ ...sake, fit_review_fields: ["rice_polishing_percent"] }, null)
      .bottle.rice_polishing_percent,
    undefined,
  );
});

Deno.test("product facts: estimated axes never feed a group, a name or derived sweetness", () => {
  const data = Array.from(
    { length: 150 },
    (_, i) => ({
      ...wine,
      grapes: ["merlot"],
      sweetness: i % 3 === 0 ? 5 : 2,
      body: 5,
      acidity: 1,
      level_sources: { sweetness: i % 3 === 0 ? 4 : 1, body: 4, acidity: 2 },
    }),
  );
  const first = buildKindSpreads(data, "2026-12-29");
  const changed = data.map((row) => ({
    ...row,
    body: 1,
    sweetness: row.level_sources.sweetness === 4 ? 1 : row.sweetness,
  }));
  same(buildKindSpreads(changed, "2026-12-29"), first);
  const kind = first.kinds.red_wine as {
    levels: Record<string, number[]>;
    named: { grapes: { merlot: { levels: Record<string, number[]> } } };
    felt_sweetness: number[];
  };
  same(kind.levels.sweetness, [0, 100, 0, 0, 0]);
  same(kind.levels.body, undefined);
  same(kind.named.grapes.merlot.levels.body, undefined);
  same(kind.named.grapes.merlot.levels.sweetness, [0, 100, 0, 0, 0]);
  assert(kind.felt_sweetness.length === 101);
  assert(data[0].body === 5);
  const held = spreadBottle({ ...data[1], fit_review_fields: ["acidity"] });
  same(held.acidity, undefined);
  same(held.sweetness, 2);
  let error;
  try {
    buildKindSpreads([{ ...wine, sweetness: 2 }], "2026-12-29");
  } catch (e) {
    error = e;
  }
  assert(String(error).includes("level_sources"));
});
