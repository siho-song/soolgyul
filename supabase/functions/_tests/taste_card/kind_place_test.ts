import { assert, assertAlmostEquals, assertEquals } from "jsr:@std/assert@1";
import shipped from "../../../../catalog/dictionary/kind_spreads.json" with {
  type: "json",
};
import {
  FELT_SWEETNESS_CEILING,
  feltSweetness,
} from "../../_shared/record_reading/facts/felt_sweetness.ts";
import {
  familiesOfBottle,
  grapeLeans,
  kindGroup,
  placeOfAbv,
  placeOfLevel,
  placeOfSweetness,
  useKindSpreads,
} from "../../_shared/record_reading/facts/kind_place.ts";

const red = (
  levels: Record<string, number>,
  aromas: string[] = [],
  style = "red_wine",
) => ({ style_key: style, category_key: "wine", levels, aroma_tags: aromas });

Deno.test("place: the same number stands in a different place in each kind", () => {
  const at = (style: string, category: string) =>
    placeOfLevel("sweetness", style, category, 4)!;
  // Sweetness 4 is the middle of port, the top of red wine, high for a single malt.
  const port = at("port_wine", "wine");
  const redWine = at("red_wine", "wine");
  const malt = at("single_malt_whisky", "whisky");
  assertEquals(port.scope, "port_wine");
  assert(port.position > 0.25 && port.position < 0.6, `${port.position}`);
  assert(redWine.position > 0.95, `${redWine.position}`);
  assert(malt.position > 0.6 && malt.position < 0.9, `${malt.position}`);
  // How common the value is: nearly half of ports, under one red in a hundred.
  assert(port.share > 0.4 && redWine.share < 0.02);
  // Nine of ten reds sit on sweetness 1, so that value says little.
  assert(placeOfLevel("sweetness", "red_wine", "wine", 1)!.share > 0.9);
});

Deno.test("place: a small kind borrows its pool, a regional style reads as its kind", () => {
  assertEquals(
    placeOfLevel("body", "sherry_wine", "wine", 3)!.scope,
    "wine_fortified_other",
  );
  assertEquals(
    placeOfLevel("body", "tennessee_whisky", "whisky", 3)!.scope,
    "whisky_american",
  );
  assertEquals(
    placeOfLevel("body", "barolo_red", "wine", 4),
    placeOfLevel("body", "red_wine", "wine", 4),
  );
  // Whiskies carry no astringency level: nothing to place, so nothing to judge by.
  assertEquals(
    placeOfLevel("astringency", "single_malt_whisky", "whisky", 2),
    null,
  );
  // A strength is placed among the whole whisky shelf, the same for a malt and a blend.
  assertEquals(
    placeOfAbv("single_malt_whisky", "whisky", 40)!.position,
    placeOfAbv("blended_whisky", "whisky", 40)!.position,
  );
});

Deno.test("place: a kind with no count and no pool stands among its own bottles before a category of drinks nothing alike", () => {
  // The night's count names the catalog's flavoured wines under the wine
  // category: too few for a count of their own, and in no pool.
  const count = structuredClone(shipped) as unknown as {
    kinds: Record<
      string,
      { named: { kinds: Record<string, unknown> } }
    >;
  };
  count.kinds.wine.named.kinds.flavored_wine = {
    bottles: 49,
    levels: { sweetness: [3, 3, 19, 22, 2], acidity: [2, 15, 17, 15, 0] },
    aromas: {},
  };
  const sweetness = (style: string | null, level: number) =>
    placeOfLevel("sweetness", style, "wine", level)!;
  // Without that count a flavoured wine is one more wine, and a sweet one.
  assertEquals(sweetness("flavored_wine", 4).scope, "wine");
  assert(sweetness("flavored_wine", 4).position > 0.95);
  assert(useKindSpreads(count));
  try {
    // Among flavoured wines sweetness 4 is the commonest step, 3 the lower
    // middle and 5 the far end.
    const usual = sweetness("flavored_wine", 4);
    assertEquals(usual.scope, "flavored_wine");
    assertAlmostEquals(usual.position, (25 + 11) / 49);
    assertAlmostEquals(usual.share, 22 / 49);
    assert(sweetness("flavored_wine", 3).position < 1 / 3);
    assert(sweetness("flavored_wine", 5).position > 0.95);
    // A level its own bottles are not counted on is still read among wines,
    // and so is a wine whose kind is blank.
    assertEquals(
      placeOfLevel("body", "flavored_wine", "wine", 2)!.scope,
      "wine",
    );
    assertEquals(sweetness(null, 4).scope, "wine");
    // A kind with a pool keeps it, though the category names its bottles too.
    assertEquals(sweetness("madeira_wine", 4).scope, "wine_fortified_other");
    // Sake is one family of drinks: a daiginjo stays among all sake.
    assertEquals(
      placeOfLevel("acidity", "daiginjo", "sake", 2)!.scope,
      "sake",
    );
  } finally {
    useKindSpreads(null);
  }
});

Deno.test("place: the groups a record carries over between", () => {
  assertEquals(kindGroup("red_wine", "wine")?.key, "wine");
  assertEquals(kindGroup("rioja_red", "wine")?.key, "wine");
  assertEquals(kindGroup("white_wine", "wine")?.key, "wine");
  assertEquals(kindGroup("sparkling_wine", "wine")?.key, "sparkling_wine");
  assertEquals(kindGroup("port_wine", "wine")?.key, "fortified_wine");
  assertEquals(kindGroup("bourbon", "whisky")?.key, "whisky");
  assertEquals(kindGroup("takju", "korean_traditional")?.key, "takju");
  assertEquals(kindGroup("yakju", "korean_traditional")?.key, "yakju");
  assertEquals(kindGroup(null, null), null);
  // A wine of a kind no group names is a side of 와인 of its own; a kind of
  // another category that no group names is of none.
  assertEquals(kindGroup("flavored_wine", "wine"), {
    key: "wine",
    name: "와인",
    side: "flavored_wine",
  });
  assertEquals(kindGroup(null, "wine"), {
    key: "wine",
    name: "와인",
    side: "wine",
  });
  assertEquals(kindGroup("red_wine", "wine")?.side, "red_wine");
  assertEquals(kindGroup("liqueur", "korean_traditional"), null);
});

Deno.test("felt sweetness: orders wines that share a stored value and never passes the next step", () => {
  const plain = feltSweetness(
    red({ sweetness: 1, acidity: 3, astringency: 3, body: 3 }),
  )!;
  const jammy = feltSweetness(
    red(
      { sweetness: 1, acidity: 2, astringency: 2, body: 4 },
      ["dried_fruit", "vanilla"],
    ),
  )!;
  const grippy = feltSweetness(
    red({ sweetness: 1, acidity: 4, astringency: 5, body: 4 }, ["cherry"]),
  )!;
  assert(grippy < plain && plain < jammy, `${grippy} ${plain} ${jammy}`);
  assert(jammy <= 1 + FELT_SWEETNESS_CEILING);
  assert(grippy >= 1);
  // The jammiest dry red still stands below any red stored a step sweeter.
  const offDry = feltSweetness(
    red({ sweetness: 2, acidity: 5, astringency: 5, body: 2 }),
  )!;
  assert(jammy < offDry);
  // Tannin takes no part in a white; a trait without a value adds nothing.
  assertEquals(
    feltSweetness(
      red({ sweetness: 1, acidity: 3, astringency: 5 }, [], "white_wine"),
    ),
    feltSweetness(red({ sweetness: 1, acidity: 3 }, [], "white_wine")),
  );
  // Sparkling, fortified and every other drink keep their stored number.
  for (const style of ["sparkling_wine", "port_wine", "takju"]) {
    assertEquals(feltSweetness(red({ sweetness: 1 }, [], style)), null);
  }
  // Among reds the jammy one stands above the grippy one, though both are stored as 1.
  const place = (levels: Record<string, number>, aromas: string[]) =>
    placeOfSweetness(red(levels, aromas))!.position;
  assert(
    place({ sweetness: 1, acidity: 2, astringency: 2, body: 4 }, ["vanilla"]) >
      place({ sweetness: 1, acidity: 4, astringency: 5, body: 4 }, []) + 0.3,
  );
});

Deno.test("aroma families: the making counts where it is certain, and grapes lean by share not count", () => {
  // Peated malt smells of smoke whether or not a note says so.
  assert(familiesOfBottle(["chocolate"], ["peated_malt"]).has("effect_smoke"));
  assert(!familiesOfBottle(["chocolate"], []).has("effect_smoke"));
  const leans = new Map(grapeLeans("red_wine").map((g) => [g.grape, g]));
  const sweeter = (grape: string) => leans.get(grape)!.sweeter;
  // Cabernet has the most bottles, yet a smaller part of them feels sweet than Primitivo's.
  assert(
    leans.get("cabernet_sauvignon")!.bottles > leans.get("primitivo")!.bottles,
  );
  assert(sweeter("primitivo") > sweeter("cabernet_sauvignon"));
  assert(sweeter("zinfandel") > sweeter("pinot_noir"));
  assert(leans.get("nebbiolo")!.drier > leans.get("nebbiolo")!.sweeter);
  assertEquals(grapeLeans("takju"), []);
});
