import { assertEquals } from "jsr:@std/assert@1";
import { readPublishedBottles } from "../../_shared/database/bottles.ts";
import type { ServiceRest } from "../../_shared/database/service_rest.ts";

/** A bottle row as PostgREST answers it, with its producer's making rows. */
function itemWith(own: string[], making: string[], kind = "red_wine") {
  return {
    id: "b1",
    style_key: kind,
    production_process_keys: own,
    category: { category_key: "wine" },
    producer: {
      producer_key: "krug",
      styles: [],
      making: [
        ...making.map((k) => ({
          category_key: "wine",
          style_key: null,
          process_key: k,
        })),
        {
          category_key: "wine",
          style_key: "white_wine",
          process_key: "lees_ageing",
        },
        {
          category_key: "whisky",
          style_key: null,
          process_key: "ex_sherry_cask",
        },
      ],
    },
  };
}

async function processesOf(own: string[], making: string[], kind?: string) {
  const rest = ((path: string) =>
    Promise.resolve(
      path.startsWith("alcohol_items") ? [itemWith(own, making, kind)] : [],
    )) as ServiceRest;
  const bottles = await readPublishedBottles(rest, ["b1"]);
  const item = bottles.get("b1")!.item;
  assertEquals((item.producer as Record<string, unknown>).making, undefined);
  return item.production_process_keys;
}

Deno.test("a bottle that says nothing of its cask takes its producer's", async () => {
  assertEquals(
    await processesOf(["bottle_secondary_fermentation"], ["wooden_cask"]),
    ["bottle_secondary_fermentation", "wooden_cask"],
  );
});

Deno.test("what the bottle says of a kind of making wins over its producer", async () => {
  assertEquals(
    await processesOf(["stainless_steel_vessel"], [
      "wooden_cask",
      "american_oak",
    ]),
    ["stainless_steel_vessel", "american_oak"],
  );
});

Deno.test("a producer's making of another drink or kind is not taken", async () => {
  assertEquals(await processesOf([], []), []);
  assertEquals(await processesOf([], [], "white_wine"), ["lees_ageing"]);
});
