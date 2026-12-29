// A bottle the label search did not find: the model reads its label, the
// reading is kept with the photo, and a reading that names the drink surely
// becomes a temporary drink shown as found.
import { same } from "../helpers/assert.ts";
import type { Drink } from "../../_shared/contract/api.g.ts";
import type {
  LabelReader,
  LabelReading,
} from "../../_shared/label_read/reader.ts";
import { readingOf } from "../../_shared/label_read/reader.ts";
import { unfoundLabelOf } from "../../_shared/label_read/service.ts";
import type { LabelReadStore } from "../../_shared/label_read/store.ts";
import {
  type TemporaryDrink,
  temporaryDrinkOf,
} from "../../_shared/label_read/temporary_drink.ts";
import { findLabelDrinks } from "../../_shared/label_find/service.ts";
import type { PhotoCheck } from "../../_shared/label_find/find.ts";
import { FakeLabelCatalog, line } from "../label_find/helpers.ts";
import { runLabelReadRetention } from "../../account-retention-purge/label_reads.ts";

const PHOTO = "/9j/4AAQSkZJRg==";

const reading = (over: Partial<LabelReading>): LabelReading => ({
  style: "red_wine",
  maker: "",
  name: "",
  label_words: [],
  abv: 0,
  vintage: 0,
  age: 0,
  settled: true,
  ...over,
});

Deno.test("temporary drink: the label's words in the catalog's keys, nothing it does not say", () => {
  const cava = temporaryDrinkOf(reading({
    style: "sparkling_wine",
    maker: "Can Descregut",
    name: "Corpinnat",
    label_words: ["Brut Nature Reserva", "Penedès", "Xarel·lo"],
    abv: 11.5,
    vintage: 2019,
  }));
  same(cava?.category_key, "wine");
  same(cava?.name, "Can Descregut Corpinnat");
  same(cava?.region_key, "es_penedes");
  same(cava?.country_code, "ES");
  same(cava?.ingredient_keys, ["grape"]);
  // Corpinnat is fermented in its bottle by its rules.
  same(cava?.production_process_keys, ["bottle_secondary_fermentation"]);
  same(cava?.abv, 11.5);

  const whisky = temporaryDrinkOf(reading({
    style: "single_malt_whisky",
    maker: "Aberlour",
    name: "12 Years Old",
    label_words: ["Speyside", "Sherry Cask", "Single Malt Scotch Whisky"],
    age: 12,
  }));
  same(whisky?.category_key, "whisky");
  same(whisky?.grape_variety_keys, []);
  same(whisky?.ingredient_keys, ["malted_barley"]);
  same(whisky?.production_process_keys, ["wooden_cask", "ex_sherry_cask"]);
  same(whisky?.age, 12);

  const bordeaux = temporaryDrinkOf(reading({
    maker: "Château Maillard",
    label_words: ["Graves", "Mis en bouteille au Château", "Produce of France"],
  }));
  // "à" folds to "a", which is no grape (a Korean grape name with a Latin A once matched it).
  same(bordeaux?.grape_variety_keys, []);
  same(bordeaux?.name, "Château Maillard");
});

Deno.test("temporary drink: none for an unsure reading, a drink not carried, an unknown kind or no name", () => {
  same(temporaryDrinkOf(reading({ maker: "Antinori", settled: false })), null);
  same(
    temporaryDrinkOf(reading({ style: "not_ours", maker: "Hendrick's" })),
    null,
  );
  same(
    temporaryDrinkOf(reading({ style: "unknown", maker: "Antinori" })),
    null,
  );
  same(temporaryDrinkOf(reading({})), null);
});

Deno.test("label reading: an answer of the wrong shape is read as empty", () => {
  same(
    readingOf({
      style: "beer",
      maker: 3,
      label_words: ["Rioja", 4, " "],
      abv: -1,
      vintage: 2020.5,
      age: 12.5,
      settled: "yes",
    }),
    {
      style: "unknown",
      maker: "",
      name: "",
      label_words: ["Rioja"],
      abv: 0,
      vintage: 0,
      age: 0,
      settled: false,
    },
  );
});

const SHOWN: Drink = {
  id: "33333333-3333-4333-8333-333333333333",
  name: "Can Descregut Corpinnat",
  name_en: null,
  category: "sparkling_wine",
  category_key: "wine",
  style_key: "sparkling_wine",
  style_label: "스파클링 와인",
  abv: 11.5,
  country_code: "ES",
  region: "페네데스",
  photo_url: null,
};

/** A store that keeps what it is given, and answers [shown] for a drink. */
function memoryStore(
  { failKeep = false, savePath = "label-reads/a.jpg" as string | null } = {},
) {
  const kept: {
    lines: readonly string[];
    reading: unknown;
    path: string | null;
    drink: TemporaryDrink | null;
  }[] = [];
  const deleted: string[] = [];
  const store: LabelReadStore = {
    savePhoto: () => Promise.resolve(savePath),
    deletePhoto: (path) => {
      deleted.push(path);
      return Promise.resolve();
    },
    keep: (lines, reading, path, drink) => {
      if (failKeep) return Promise.reject(new Error("db down"));
      kept.push({ lines, reading, path, drink });
      return Promise.resolve(drink ? SHOWN : null);
    },
  };
  return { store, kept, deleted };
}

const readerSaying = (answer: LabelReading | Error, ms = 0): LabelReader => ({
  readLabel: () =>
    new Promise((resolve, reject) =>
      setTimeout(
        () =>
          answer instanceof Error ? reject(answer) : resolve({
            reading: answer,
            usage: {
              input_tokens: 0,
              cache_creation_input_tokens: 0,
              cache_read_input_tokens: 0,
              output_tokens: 0,
            },
          }),
        ms,
      )
    ),
});

Deno.test("label reading: a sure reading is kept and its drink shown; any other is kept for research", async () => {
  const sure = memoryStore();
  const corpinnat = reading({
    style: "sparkling_wine",
    maker: "Can Descregut",
    name: "Corpinnat",
  });
  same(
    await unfoundLabelOf(readerSaying(corpinnat), sure.store)(PHOTO, [
      "CORPINNAT",
    ]),
    SHOWN,
  );
  same(sure.kept[0].path, "label-reads/a.jpg");
  same(sure.kept[0].lines, ["CORPINNAT"]);
  same(sure.kept[0].drink?.name, "Can Descregut Corpinnat");

  const unsure = memoryStore();
  same(
    await unfoundLabelOf(
      readerSaying({ ...corpinnat, settled: false }),
      unsure.store,
    )(PHOTO, []),
    null,
  );
  same(unsure.kept[0].drink, null);

  // A model that fails or is late: the bottle is kept unread, with its photo.
  const late = memoryStore();
  same(
    await unfoundLabelOf(readerSaying(corpinnat, 50), late.store, 5)(PHOTO, []),
    null,
  );
  same(late.kept[0].reading, { unread: "Error: label_read_late" });
  same(late.kept[0].path, "label-reads/a.jpg");

  // A reading the database could not keep leaves no photo behind.
  const down = memoryStore({ failKeep: true });
  same(
    await unfoundLabelOf(readerSaying(corpinnat), down.store)(PHOTO, []),
    null,
  );
  same(down.deleted, ["label-reads/a.jpg"]);
});

Deno.test("label find: a front label no one is sure of is read, and its temporary drink answered", async () => {
  const asked = {
    lines: [line("CORPINNAT", { height: 0.1 })],
    cut: false,
    photo: PHOTO,
    photoVector: null,
  };
  const none: PhotoCheck = () => Promise.resolve(null);
  const calls: string[] = [];
  const unfound = (photo: string, lines: readonly string[]) => {
    calls.push(`${photo}:${lines.join("|")}`);
    return Promise.resolve(SHOWN);
  };
  const answer = await findLabelDrinks(
    new FakeLabelCatalog(),
    none,
    asked,
    unfound,
  );
  same(answer.state, "sure");
  same(answer.drinks, [SHOWN]);
  same(calls, [`${PHOTO}:CORPINNAT`]);

  // Without the photo or the check, or for a back label, nothing is read.
  await findLabelDrinks(new FakeLabelCatalog(), null, asked, unfound);
  await findLabelDrinks(
    new FakeLabelCatalog(),
    none,
    { ...asked, photo: null },
    unfound,
  );
  const back = await findLabelDrinks(new FakeLabelCatalog(), none, {
    ...asked,
    lines: [
      line("원재료명: 포도"),
      line("수입원: 주식회사"),
      line("내용량 750ml"),
    ],
  }, unfound);
  same(back.back_side, true);
  same(calls.length, 1);

  // A reading that fails leaves the search's own answer.
  const failed = await findLabelDrinks(
    new FakeLabelCatalog(),
    none,
    asked,
    () => Promise.reject(new Error("x")),
  );
  same(failed.state, "none");
});

Deno.test("retention: a due photo is removed, then forgotten; a failure is tried again next run", async () => {
  const done: string[] = [];
  const result = await runLabelReadRetention({
    listDueLabelReadPhotos: () =>
      Promise.resolve([
        { id: "a", photo_path: "label-reads/a.jpg" },
        { id: "b", photo_path: "label-reads/b.jpg" },
      ]),
    deleteLabelReadPhotos: (paths) =>
      paths[0].endsWith("b.jpg")
        ? Promise.reject(new Error("storage"))
        : Promise.resolve(void done.push(...paths)),
    forgetLabelReadPhoto: (id) => Promise.resolve(void done.push(id)),
  });
  same(result, { removed: 1, failed: 1 });
  same(done, ["label-reads/a.jpg", "a"]);
});
