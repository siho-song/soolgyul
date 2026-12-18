// The 테이스팅 노트 sheet a friend's note carries (the card's own note and the
// entries the friend wrote, never the private ones) and the short place of a
// feed card.
import "../dictionary_help_fixture.ts";
import "../producer_styles_fixture.ts";
import { assert, same as equal } from "../helpers/assert.ts";
import type { Drink, TasteCardNote } from "../../_shared/contract/api.g.ts";
import type { RecordReading } from "../../_shared/record_reading/read_record.ts";
import { CARD_ENGINE_VERSION } from "../../_shared/record_reading/facts/facts.ts";
import { noteDetail, placeShortOf } from "../../_shared/friends/note_detail.ts";
import type { SharedTastingNote } from "../../_shared/friends/store.ts";

const drinkOf = (over: Partial<Drink>): Drink => ({
  id: "c0000000-0000-4000-8000-000000000001",
  name: "병",
  name_en: null,
  category: "red_wine",
  category_key: "wine",
  style_key: "red_wine",
  style_label: "레드 와인",
  abv: 13.5,
  country_code: "FR",
  region: "부르고뉴(Bourgogne) > 꼬뜨 드 뉘(Côte de Nuits)",
  photo_url: null,
  ...over,
});

const reading = {
  answers: { gauges: [], revisit: "want_again" },
  bottle: {
    producer: null,
    producer_key: null,
    region_key: null,
    grapes: [],
    processes: [],
    age_years: null,
    style_key: "red_wine",
    category: "red_wine",
  },
} as unknown as RecordReading;

const cardNote: TasteCardNote = {
  original_name: null,
  facts: [{ label: "생산자", value: "도멘" }],
  nose: [{
    label: "마음에 들었어요",
    marks: [{ label: "사과", felt: "liked", aroma_key: null }],
  }],
  balance: [],
  texture: [],
  revisit: "또 마시고 싶어요",
  appearance: {
    label: "외관",
    groups: [{
      key: "appearance",
      label: "색상",
      prompt: "색상을 선택해 주세요",
      options: [{ key: "ruby", label: "루비", swatch: "#9b111e" }],
    }],
  },
  serving: null,
};

const written = {
  appearance: "ruby",
  appearance_texture: null,
  serving: [],
  palate_aromas: ["apple"],
  finish_aromas: ["pear", "apple"],
  rating: 4,
  pairing: "치즈",
  vintage_year: 2019,
  // What a careless store might add: it must never reach the sheet.
  purchase_price_won: 99000,
  purchase_place: "와인샵",
  companion_place: "한강 친구들과",
  purchased_on: "2026-12-01",
} as unknown as SharedTastingNote;

const sheetOf = (
  card = { note: cardNote, engine_version: CARD_ENGINE_VERSION },
) =>
  noteDetail(drinkOf({}), {
    reading,
    written,
    card,
    memo: "향이 좋아요",
  }).sheet;

Deno.test("sheet: the card's own note with the look the friend chose and the entries they wrote", () => {
  const sheet = sheetOf()!;
  equal(sheet.note.facts, [{ label: "생산자", value: "도멘" }]);
  // The aroma of the nose is keyed so the app draws its picture.
  assert(sheet.note.nose[0].marks[0].aroma_key, "nose mark has no key");
  equal(sheet.note.appearance?.groups[0].chosen, "ruby");
  // The words of the redraw come with it, as the card serves it.
  assert(sheet.note.words, "no words");
  equal(sheet.entries.rating, 4);
  equal(sheet.entries.pairing, "치즈");
  equal(sheet.entries.memo, "향이 좋아요");
  equal(sheet.entries.vintage_year, 2019);
  equal(sheet.entries.palate_aromas, ["apple"]);
  equal(sheet.palate_aromas?.map((aroma) => aroma.label).length, 1);
  equal(sheet.finish_aromas?.length, 2);
});

Deno.test("sheet: the price, where it was bought, when and who with and where are never sent", () => {
  const { entries } = sheetOf()!;
  equal(entries.price_won, null);
  equal(entries.purchase_place, null);
  equal(entries.purchased_on, null);
  equal(entries.companion_place, null);
  const wire = JSON.stringify(sheetOf());
  for (const private_ of ["99000", "와인샵", "한강", "2026-12-01"]) {
    assert(!wire.includes(private_), `${private_} was sent`);
  }
});

Deno.test("sheet: a record with no card has none", () => {
  equal(
    noteDetail(drinkOf({}), { reading, written, memo: null }).sheet,
    undefined,
  );
});

Deno.test("place_short: the country and the region one step under it", () => {
  equal(placeShortOf(drinkOf({}), null), "프랑스 부르고뉴");
  equal(placeShortOf(drinkOf({ region: "스카이" }), null), "프랑스 스카이");
  equal(
    placeShortOf(drinkOf({ country_code: "GB", region: "스카이" }), null),
    "영국 스카이",
  );
  equal(
    placeShortOf(drinkOf({ country_code: "US", region: null }), null),
    "미국",
  );
  equal(
    placeShortOf(drinkOf({ country_code: null, region: null }), null),
    null,
  );
  // The full place stays as it was.
  equal(
    noteDetail(drinkOf({}), { reading, written: undefined }).place,
    "프랑스 꼬뜨 드 뉘",
  );
});

Deno.test("sheet: no 숙성 row when the name already says those years", () => {
  const facts = [
    { label: "생산자", value: "탈리스커" },
    { label: "숙성", value: "10년" },
  ];
  const card = {
    note: { ...cardNote, facts },
    engine_version: CARD_ENGINE_VERSION,
  };
  const sheetFor = (name: string) =>
    noteDetail(drinkOf({ name }), { reading, written, card, memo: null })
      .sheet!;
  equal(sheetFor("탈리스커 10년").note.facts, [facts[0]]);
  // Another number in the name keeps the row.
  equal(sheetFor("탈리스커 12년").note.facts, facts);
});
