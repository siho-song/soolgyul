import { assert, assertEquals } from "jsr:@std/assert@1";
import {
  grapeByKey,
  regionByKey,
  termByKey,
} from "../_shared/record_reading/dictionary/dictionary.ts";
import { useHelpTexts } from "../_shared/record_reading/dictionary/help_texts.ts";
import { useLiveHelpTexts } from "../_shared/record_reading/dictionary/help_live.ts";
import { termHelp } from "../_shared/record_reading/dictionary/term_help.ts";

const cherry = () => termByKey("aroma", "cherry");

Deno.test("help: a drink's own text goes before every drink's, and a place says only what its drink's text says", () => {
  useHelpTexts({
    "all|aroma|cherry": "모든 술의 체리",
    "wine|aroma|cherry": "와인의 체리",
    "sake|region|jp_niigata": "사케의 니가타",
  });
  assertEquals(termHelp(cherry(), "wine")?.description, "와인의 체리");
  assertEquals(termHelp(cherry(), "sake")?.description, "모든 술의 체리");
  assertEquals(termHelp(cherry())?.description, "모든 술의 체리");
  const niigata = regionByKey("jp_niigata");
  assertEquals(termHelp(niigata, "sake")?.description, "사케의 니가타");
  assertEquals(termHelp(niigata, "wine"), null);
});

Deno.test("help: a term whose text is hidden or missing opens no balloon", () => {
  useHelpTexts({});
  assertEquals(termHelp(grapeByKey("merlot")), null);
  assertEquals(termHelp(cherry()), null);
});

const env = (name: string) =>
  ({ SUPABASE_URL: "https://db.test", SUPABASE_SERVICE_ROLE_KEY: "key" })[name];

Deno.test("help: the texts are read from the database, kept a while, and a failed read keeps those in use", async () => {
  let answer: { status: number; body: unknown } = { status: 200, body: [] };
  let reads = 0;
  const fetcher = ((input: string | URL | Request) => {
    reads++;
    assert(String(input).includes("/rest/v1/dictionary_help_shown?"));
    return Promise.resolve(
      new Response(JSON.stringify(answer.body), { status: answer.status }),
    );
  }) as typeof fetch;
  const minute = 60 * 1000;
  const at = (ms: number) => () => 1e12 + ms;

  answer = { status: 200, body: [{ texts: { "all|aroma|cherry": "첫 글" } }] };
  await useLiveHelpTexts(env, fetcher, at(0));
  assertEquals(termHelp(cherry())?.description, "첫 글");

  await useLiveHelpTexts(env, fetcher, at(9 * minute));
  assertEquals(reads, 1);

  answer = { status: 500, body: {} };
  await useLiveHelpTexts(env, fetcher, at(11 * minute));
  assertEquals([reads, termHelp(cherry())?.description], [2, "첫 글"]);

  await useLiveHelpTexts(env, fetcher, at(11 * minute + 30_000));
  assertEquals(reads, 2);

  answer = {
    status: 200,
    body: [{ texts: { "all|aroma|cherry": "고친 글" } }],
  };
  await useLiveHelpTexts(env, fetcher, at(12 * minute + 1));
  assertEquals([reads, termHelp(cherry())?.description], [3, "고친 글"]);
});
