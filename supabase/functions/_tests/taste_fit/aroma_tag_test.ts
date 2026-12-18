import "../dictionary_help_fixture.ts";
import { assertEquals } from "jsr:@std/assert@1";
import { aromaTag } from "../../_shared/taste_fit/copy.ts";

Deno.test("an aroma whose name already ends in 향 is not tagged 향 twice", () => {
  assertEquals(aromaTag("fermentation"), "#발효향");
  assertEquals(aromaTag("sandalwood"), "#백단향");
  assertEquals(aromaTag("vanilla"), "#바닐라향");
});
