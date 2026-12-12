// A function loads its modules before it reads the help texts from the
// database: what is built from the texts must follow them, not the empty
// set the modules were loaded with.
import { assertEquals } from "jsr:@std/assert@1";
import { useHelpTexts } from "../../_shared/record_reading/dictionary/help_texts.ts";
import {
  pickTerm,
  tagTerm,
  textTerms,
} from "../../_shared/taste_card/writing/help_balloons.ts";
import { explainedWords } from "../../_shared/taste_card/writing/reason_marks.ts";
import texts from "../fixtures/dictionary_help.json" with { type: "json" };

const line = "• 묵직한 **바디감**은 **뽀이약** 지역 레드 와인의 특징이에요.";

Deno.test("help read after the modules load opens the card's balloons and marks", () => {
  useHelpTexts({});
  assertEquals(textTerms(line, "red_wine"), []);
  assertEquals(tagTerm("묵직한바디감"), null);
  assertEquals(
    explainedWords("셰리 캐스크에서 익혔어요", []),
    "셰리 캐스크에서 익혔어요",
  );

  useHelpTexts(texts as Record<string, string>);
  assertEquals(textTerms(line, "red_wine").map((t) => t.word), [
    "바디감",
    "뽀이약",
  ]);
  assertEquals(tagTerm("묵직한바디감")?.label, "바디");
  assertEquals(pickTerm("셰리 캐스크")?.label, "셰리 캐스크");
  assertEquals(
    explainedWords("셰리 캐스크에서 익혔어요", []),
    "**셰리 캐스크**에서 익혔어요",
  );

  // A text taken away later is taken away from the balloons too.
  const { "all|axis|body": _, ...rest } = texts as Record<
    string,
    string
  >;
  useHelpTexts(rest);
  assertEquals(textTerms(line, "red_wine").map((t) => t.word), ["뽀이약"]);
});
