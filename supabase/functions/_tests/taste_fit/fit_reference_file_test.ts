// The reference bottles' file (catalog/fit) is written by its builder and
// kept up with the catalog by tools/catalog/refresh_fit_reference.ts, never
// by hand: what the builder keeps of a bottle, how the file reads, and how
// two states of it are told apart.
import {
  fitReference,
  type ReadBottle,
  referenceChanges,
  referencePath,
  referenceText,
} from "../../../../tools/catalog/build_fit_reference.ts";
import { same } from "../helpers/assert.ts";

const bottle = (facts: Partial<ReadBottle> & { name: string }) =>
  ({
    style_key: null,
    region_key: null,
    producer: null,
    producer_key: null,
    processes: [],
    ingredients: [],
    abv: null,
    age_years: null,
    tags: [],
    ...facts,
  }) as ReadBottle;

Deno.test("the whisky reference file is as its builder writes it", async () => {
  const text = await Deno.readTextFile(referencePath("whisky"));
  same(referenceText(JSON.parse(text)) === text, true);
});

Deno.test("a reference keeps what a bottle states, by name, and what a sheet reads of its maker", () => {
  const reference = fitReference(
    [
      {
        bottle: bottle({
          name: "나 12년",
          style_key: "single_malt_whisky",
          region_key: "gb_islay",
          producer: "가 증류소",
          producer_key: "ga",
          processes: ["ex_sherry_cask"],
          abv: { of: "bottle", percent: 46 },
          age_years: 12,
          tags: [{ key: "peat" }] as unknown as ReadBottle["tags"],
        }),
      },
      // Its strength is its kind's, not its own; its maker has no key.
      {
        bottle: bottle({
          name: "가",
          producer: "다 병입",
          abv: {
            of: "kind",
            low: 40,
            high: 46,
            scope: "whisky",
          } as ReadBottle["abv"],
        }),
      },
    ],
    {
      ga: { ko: "가 증류소", peat: 4, house_casks: ["ex_bourbon_cask"] },
      other: { peat: 1 },
    },
    "2026-12-18",
  );
  same(reference, {
    read_on: "2026-12-18",
    makers: { ga: { peat: 4, house_casks: ["ex_bourbon_cask"] } },
    bottles: [
      { name: "가", producer: "다 병입" },
      {
        name: "나 12년",
        style_key: "single_malt_whisky",
        region_key: "gb_islay",
        producer_key: "ga",
        processes: ["ex_sherry_cask"],
        abv: 46,
        age_years: 12,
        tags: ["peat"],
      },
    ],
  });
});

Deno.test("two references differ by the lines only one of them holds, the day aside", () => {
  const before = fitReference(
    [
      { bottle: bottle({ name: "가", producer_key: "ga" }) },
      { bottle: bottle({ name: "나" }) },
      { bottle: bottle({ name: "나" }) },
    ],
    { ga: { peat: 0 } },
    "2026-12-13",
  );
  const after = fitReference(
    [
      {
        bottle: bottle({
          name: "가",
          producer_key: "ga",
          processes: ["ex_sherry_cask"],
        }),
      },
      { bottle: bottle({ name: "나" }) },
      { bottle: bottle({ name: "다" }) },
    ],
    { ga: { peat: 4 } },
    "2026-12-18",
  );
  same(referenceChanges(before, before), []);
  same(referenceChanges(before, { ...before, read_on: "2026-12-18" }), []);
  same(referenceChanges(before, after), [
    '- maker "ga": {"peat":0}',
    '+ maker "ga": {"peat":4}',
    '- {"name":"가","producer_key":"ga"}',
    '+ {"name":"가","producer_key":"ga","processes":["ex_sherry_cask"]}',
    '- {"name":"나"}',
    '+ {"name":"다"}',
  ]);
});
