// The head row of a friend's note (origin) and the facts under it, per kind of drink.
import "../dictionary_help_fixture.ts";
import "../producer_styles_fixture.ts";
import { assert, same as equal } from "../helpers/assert.ts";
import type { Drink } from "../../_shared/contract/api.g.ts";
import type { RecordReading } from "../../_shared/record_reading/read_record.ts";
import { noteDetail } from "../../_shared/friends/note_detail.ts";

const drinkOf = (over: Partial<Drink>): Drink => ({
  id: "c0000000-0000-4000-8000-000000000001",
  name: "병",
  name_en: null,
  category: "whisky",
  category_key: "whisky",
  style_key: "single_malt_whisky",
  style_label: "싱글 몰트 위스키",
  abv: 45.8,
  country_code: "GB",
  region: null,
  photo_url: null,
  ...over,
});

const readingOf = (bottle: Record<string, unknown>) =>
  ({
    answers: { gauges: [], revisit: "want_again" },
    bottle: {
      producer: null,
      producer_key: null,
      region_key: null,
      grapes: [],
      processes: [],
      age_years: null,
      style_key: null,
      ...bottle,
    },
  }) as unknown as RecordReading;

const detail = (drink: Drink, bottle: Record<string, unknown>) =>
  noteDetail(drink, {
    reading: readingOf({ style_key: drink.style_key, ...bottle }),
    written: undefined,
  });

const labels = (facts: { label: string }[] | undefined) =>
  (facts ?? []).map((fact) => fact.label);

Deno.test("origin: a whisky's head row is its distillery, and the facts do not say it again", () => {
  const note = detail(
    drinkOf({ region: "스카이" }),
    {
      producer: "탈리스커",
      producer_key: "talisker",
      region_key: "gb_skye",
      processes: ["american_oak", "peated_malt"],
      age_years: 10,
    },
  );
  equal(note.origin?.label, "증류소");
  equal(note.origin?.value, "탈리스커");
  assert(!labels(note.facts).includes("생산자"), "producer in facts");
  // The place is not in the head, so it is a fact, with the country.
  const place = note.facts!.find((fact) => fact.label === "산지");
  equal(place?.value, "영국 스카이");
  // The kind labels of the 맞는 술 detail screen, and the age under its own.
  equal(labels(note.facts), ["산지", "제조·숙성", "제조·숙성", "숙성 연수"]);
  equal(note.facts!.at(-1)?.value, "10년");
  assert(!labels(note.facts).includes("숙성"));
  // The place line is the country and the region, whatever the head row is.
  equal(note.place, "영국 스카이");
});

Deno.test("origin: a drink with no place has no place line", () => {
  equal(
    detail(drinkOf({ region: null, country_code: null }), {}).place,
    undefined,
  );
});

Deno.test("origin: a wine's head row is its place; the maker stays a fact", () => {
  const note = detail(
    drinkOf({
      category: "red_wine",
      category_key: "wine",
      style_key: "red_wine",
      country_code: "FR",
      region: "부르고뉴(Bourgogne) > 꼬뜨 드 뉘(Côte de Nuits)",
    }),
    { producer: "도멘", grapes: ["pinot_noir"] },
  );
  equal(note.origin?.label, "산지");
  equal(note.origin?.value, "프랑스 꼬뜨 드 뉘");
  equal(labels(note.facts), ["생산자", "품종"]);
});

Deno.test("origin: a sake and a traditional drink show the brewery, a distilled soju the distillery", () => {
  const sake = detail(
    drinkOf({
      category: "sake",
      category_key: "sake",
      style_key: "junmai",
      country_code: "JP",
    }),
    { producer: "닷사이" },
  );
  equal(sake.origin, { label: "양조장", value: "닷사이" });
  // The country alone is still a place, and the head does not carry it.
  equal(sake.facts, [{ label: "산지", value: "일본" }]);
  const makgeolli = detail(
    drinkOf({
      category: "korean_traditional",
      category_key: "korean_traditional",
      style_key: "takju",
      country_code: "KR",
    }),
    { producer: "배혜정도가" },
  );
  equal(makgeolli.origin?.label, "양조장");
  const soju = detail(
    drinkOf({
      category: "korean_traditional",
      category_key: "korean_traditional",
      style_key: "distilled_soju",
      country_code: "KR",
    }),
    { producer: "화요" },
  );
  equal(soju.origin?.label, "증류소");
});

Deno.test("origin: where the chosen field is unknown the other takes the row under its own name", () => {
  // A whisky with no maker on record shows its place.
  const whisky = detail(drinkOf({ region: "스카이" }), {});
  equal(whisky.origin, { label: "산지", value: "영국 스카이" });
  equal(whisky.facts, []);
  // A wine with no place shows its maker.
  const wine = detail(
    drinkOf({
      category: "white_wine",
      category_key: "wine",
      style_key: "white_wine",
      country_code: null,
    }),
    { producer: "도멘" },
  );
  equal(wine.origin, { label: "생산자", value: "도멘" });
  equal(wine.facts, []);
  // Neither known: no row, and no guess.
  const none = detail(drinkOf({ country_code: null }), {});
  equal(none.origin, undefined);
});

Deno.test("origin: the age fact is left out when the name states the same years", () => {
  const ageOf = (name: string, name_en: string | null = null, years = 10) =>
    labels(
      detail(drinkOf({ name, name_en }), { age_years: years }).facts,
    ).includes("숙성 연수");
  assert(!ageOf("탈리스커 10년"), "10년");
  assert(!ageOf("탈리스커 10 년"), "10 년");
  assert(!ageOf("탈리스커", "Talisker 10 Year Old"), "10 Year");
  assert(!ageOf("탈리스커", "Talisker 10YO"), "10YO");
  assert(!ageOf("탈리스커", "Talisker 10 years"), "10 years");
  // No age in the name, or another number: the fact stays.
  assert(ageOf("탈리스커"), "no age in the name");
  assert(ageOf("탈리스커 12년"), "another age");
  assert(ageOf("탈리스커 110년"), "110 is not 10");
  assert(ageOf("탈리스커 700ml 10개"), "10 of something else");
  assert(ageOf("탈리스커 스톰", "Talisker Storm 45.8% 10"), "bare number");
});
