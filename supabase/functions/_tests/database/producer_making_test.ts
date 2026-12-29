import { productRow } from "../../_shared/taste_fit/repository.ts";
import { assertEquals } from "jsr:@std/assert@1";
import { readPublishedBottles } from "../../_shared/database/bottles.ts";
import type { ServiceRest } from "../../_shared/database/service_rest.ts";

/** A bottle row as PostgREST answers it, with its producer's style rows. */
function itemWith(own: string[], making: string[], kind = "red_wine") {
  return {
    id: "b1",
    style_key: kind,
    production_process_keys: own,
    category: { category_key: "wine" },
    producer: {
      producer_key: "krug",
      styles: [
        {
          category_key: "wine",
          style: {},
          making: {
            all: Object.fromEntries(making.map((k) => [k, {}])),
            white_wine: { lees_ageing: { months: [6, 6] } },
          },
        },
        {
          category_key: "whisky",
          style: {},
          making: { all: { ex_sherry_cask: {} } },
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
  return bottles.get("b1")!.item.production_process_keys;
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

Deno.test("producer methods stay identifiable and a held producer cannot fill a bottle", async () => {
  const input = itemWith([], ["wooden_cask"]);
  const read = async (held: string[]) => {
    const rest = ((path: string) =>
      Promise.resolve(
        path.startsWith("alcohol_items")
          ? [{ ...input, fit_review_fields: held }]
          : [],
      )) as ServiceRest;
    const row = (await readPublishedBottles(rest, ["b1"])).get("b1")!;
    return productRow(row.item, null).bottle;
  };
  const bottle = await read([]);
  assertEquals(bottle.producer_processes, ["wooden_cask"]);
  assertEquals(input.production_process_keys, []);
  assertEquals(input.producer.styles.length, 2);
  assertEquals((await read(["producer_key"])).processes, []);
});
