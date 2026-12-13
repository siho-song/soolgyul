import "../dictionary_help_fixture.ts";
import { assertEquals } from "jsr:@std/assert@1";
import {
  kindByKey,
  termByKey,
} from "../../_shared/record_reading/dictionary/dictionary.ts";
import { termHelp } from "../../_shared/record_reading/dictionary/term_help.ts";
import { wordTerm } from "../../_shared/taste_card/writing/help_balloons.ts";

Deno.test("a kind the rules place inside another sits under it, the rest under their drink", () => {
  const above = (key: string) => kindByKey(key)?.parent;
  assertEquals(
    ["port_wine", "sherry_wine", "madeira_wine"].map(above),
    ["fortified_wine", "fortified_wine", "fortified_wine"],
  );
  assertEquals(above("vermouth"), "flavored_wine");
  assertEquals(above("tennessee_whisky"), "bourbon");
  assertEquals(above("gwahaju"), "yakju");
  assertEquals(above("red_wine"), "wine");
  assertEquals(above("fortified_wine"), "wine");
});

Deno.test("a kind inside another says so beside its name, a kind of its drink says only 종류", () => {
  const kindWord = (key: string, drink: string) =>
    termHelp(kindByKey(key), drink)?.kind;
  assertEquals(kindWord("port_wine", "wine"), "종류 · 주정강화");
  assertEquals(kindWord("vermouth", "wine"), "종류 · 가향");
  assertEquals(kindWord("gwahaju", "korean_traditional"), "종류 · 약주");
  assertEquals(kindWord("fortified_wine", "wine"), "종류");
  assertEquals(kindWord("red_wine", "wine"), "종류");
});

Deno.test("특별 on a sake label opens what the tax agency's rule makes of it", () => {
  const help = termHelp(termByKey("label_word", "tokubetsu"), "sake");
  assertEquals(help?.kind, "라벨 표기");
  assertEquals(help?.description?.includes("정미율 60% 이하"), true);
  assertEquals(wordTerm("특별 준마이")?.label, "토쿠베츠");
});
