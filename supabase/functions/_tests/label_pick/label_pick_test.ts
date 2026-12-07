import { assertEquals, assertRejects } from "jsr:@std/assert@1";
import {
  type LabelCandidate,
  type LabelCandidateRepository,
  SupabaseLabelCandidateRepository,
} from "../../_shared/label_pick/candidates.ts";
import {
  AnthropicLabelJudge,
  type LabelJudge,
  LabelJudgeUnavailable,
} from "../../_shared/label_pick/judge.ts";
import { pickDrinkOfLabel } from "../../_shared/label_pick/service.ts";

const FIRST = "11111111-1111-4111-8111-111111111111";
const SECOND = "22222222-2222-4222-8222-222222222222";
const PHOTO = "/9j/4AAQSkZJRg==";
/** A call whose instruction an earlier call had stored. */
const USAGE = {
  input_tokens: 600,
  cache_creation_input_tokens: 0,
  cache_read_input_tokens: 1300,
  output_tokens: 150,
};

function candidate(id: string, photo = true): LabelCandidate {
  return {
    id,
    name: `Wine ${id[0]}`,
    maker: "Maker",
    photo_url: photo ? `https://catalog.test/${id}.webp` : null,
  };
}

function catalogOf(...candidates: LabelCandidate[]): LabelCandidateRepository {
  return {
    loadCandidates: (ids) =>
      Promise.resolve(
        ids.flatMap((id) => candidates.filter((one) => one.id === id)),
      ),
  };
}

/** A judge that answers [pick] and [sure], and [same] of the catalog photo; `null` fails that question. */
function judgeSaying(
  pick: number | null,
  sure: boolean,
  same: boolean | null = false,
): LabelJudge & { asked: string[] } {
  const asked: string[] = [];
  return {
    asked,
    pickCandidate: () => {
      asked.push("pick");
      return pick === null
        ? Promise.reject(new LabelJudgeUnavailable("api_529"))
        : Promise.resolve({ pick, sure, usage: USAGE });
    },
    matchCatalogPhoto: (_photo, picked) => {
      asked.push(`catalog photo of ${picked.id}`);
      return same === null
        ? Promise.reject(new LabelJudgeUnavailable("api_529"))
        : Promise.resolve({ same, usage: USAGE });
    },
  };
}

Deno.test("a drink is shown only when the model, the catalog photo or the unchallenged label match is sure of it", async () => {
  const cases: Array<{
    name: string;
    judge: ReturnType<typeof judgeSaying>;
    labelSure?: boolean;
    photo?: boolean;
    shown: string | null;
    asked: string[];
  }> = [
    {
      name: "the model is sure of a candidate",
      judge: judgeSaying(2, true),
      shown: SECOND,
      asked: ["pick"],
    },
    {
      name: "the model's sure pick overrules the label match's sure find",
      judge: judgeSaying(2, true),
      labelSure: true,
      shown: SECOND,
      asked: ["pick"],
    },
    {
      name: "the model is sure none is it, whatever the label match found",
      judge: judgeSaying(0, true),
      labelSure: true,
      shown: null,
      asked: ["pick"],
    },
    {
      name: "the model only guesses, so the label match's sure find stands",
      judge: judgeSaying(2, false, true),
      labelSure: true,
      shown: FIRST,
      asked: ["pick"],
    },
    {
      name: "a guess the catalog photo confirms",
      judge: judgeSaying(2, false, true),
      shown: SECOND,
      asked: ["pick", `catalog photo of ${SECOND}`],
    },
    {
      name: "a guess the catalog photo does not confirm",
      judge: judgeSaying(2, false, false),
      shown: null,
      asked: ["pick", `catalog photo of ${SECOND}`],
    },
    {
      name: "a guess whose catalog photo could not be asked about",
      judge: judgeSaying(2, false, null),
      shown: null,
      asked: ["pick", `catalog photo of ${SECOND}`],
    },
    {
      name: "a guess at a drink without a catalog photo",
      judge: judgeSaying(2, false, true),
      photo: false,
      shown: null,
      asked: ["pick"],
    },
    {
      name: "a guess that none is it",
      judge: judgeSaying(0, false, true),
      shown: null,
      asked: ["pick"],
    },
  ];
  for (const { name, judge, labelSure, photo, shown, asked } of cases) {
    const result = await pickDrinkOfLabel(
      catalogOf(candidate(FIRST), candidate(SECOND, photo ?? true)),
      judge,
      {
        photo: PHOTO,
        candidateIds: [FIRST, SECOND],
        labelSure: labelSure ?? false,
      },
    );
    assertEquals(result.drink_id, shown, name);
    assertEquals(judge.asked, asked, name);
  }
});

Deno.test("the label match's sure find does not stand once the catalog no longer publishes it", async () => {
  const judge = judgeSaying(1, false, false);
  const result = await pickDrinkOfLabel(catalogOf(candidate(SECOND)), judge, {
    photo: PHOTO,
    candidateIds: [FIRST, SECOND],
    labelSure: true,
  });
  assertEquals(result.drink_id, null);
  assertEquals(result.trace.label_sure, false);
  assertEquals(judge.asked, ["pick", `catalog photo of ${SECOND}`]);
});

Deno.test("no candidate left to judge asks the model nothing, and the trace adds up what was spent", async () => {
  const none = judgeSaying(1, true);
  const empty = await pickDrinkOfLabel(catalogOf(), none, {
    photo: PHOTO,
    candidateIds: [FIRST],
    labelSure: true,
  });
  assertEquals(empty.drink_id, null);
  assertEquals(none.asked, []);

  const twice = await pickDrinkOfLabel(
    catalogOf(candidate(FIRST)),
    judgeSaying(1, false, true),
    { photo: PHOTO, candidateIds: [FIRST], labelSure: false },
  );
  assertEquals(twice.trace, {
    candidates: 1,
    label_sure: false,
    picked: FIRST,
    model_sure: false,
    catalog_photo_same: true,
    input_tokens: 1200,
    cache_creation_input_tokens: 0,
    cache_read_input_tokens: 2600,
    output_tokens: 300,
  });
});

Deno.test("a model that does not answer the pick is a 503, not a find", async () => {
  await assertRejects(
    () =>
      pickDrinkOfLabel(catalogOf(candidate(FIRST)), judgeSaying(null, false), {
        photo: PHOTO,
        candidateIds: [FIRST],
        labelSure: true,
      }),
    Error,
    "label_pick_unavailable",
  );
});

/** A Messages API that answers [text] and bills it by [usage], and keeps what it was sent. */
function messagesApi(
  text: string,
  status = 200,
  usage: Record<string, unknown> = USAGE,
) {
  const sent: Record<string, unknown>[] = [];
  const fetchImpl = ((_url: unknown, init?: RequestInit) => {
    sent.push(JSON.parse(String(init?.body)));
    return Promise.resolve(
      new Response(
        JSON.stringify(
          status === 200
            ? {
              id: "msg_1",
              type: "message",
              role: "assistant",
              model: "claude-haiku-5-5",
              content: [{ type: "text", text }],
              stop_reason: "end_turn",
              stop_sequence: null,
              usage,
            }
            : { type: "error", error: { type: "invalid_request_error" } },
        ),
        { status, headers: { "Content-Type": "application/json" } },
      ),
    );
  }) as typeof fetch;
  return { sent, fetchImpl };
}

Deno.test("the pick question sends the photo and the numbered candidates, and reads the answer", async () => {
  const api = messagesApi('{"read":"MUGA Reserva","pick":2,"sure":true}');
  const judge = new AnthropicLabelJudge("test-key", api.fetchImpl);
  const answer = await judge.pickCandidate(PHOTO, [
    candidate(FIRST),
    candidate(SECOND),
  ]);
  assertEquals(answer, { pick: 2, sure: true, usage: USAGE });
  const [body] = api.sent;
  assertEquals(body.model, "claude-haiku-5-5");
  assertEquals(
    (body.output_config as Record<string, unknown>).effort,
    "medium",
  );
  const content = (body.messages as { content: Record<string, unknown>[] }[])[0]
    .content;
  assertEquals(content[0].source, {
    type: "base64",
    media_type: "image/jpeg",
    data: PHOTO,
  });
  assertEquals(JSON.parse(String(content[1].text)), {
    candidates: [
      { n: 1, name: "Wine 1 | maker: Maker" },
      { n: 2, name: "Wine 2 | maker: Maker" },
    ],
  });
});

Deno.test("the catalog photo counts as the same product only when the model is sure", async () => {
  for (
    const [text, same] of [
      ['{"differs":"nothing","same":true,"sure":true}', true],
      ['{"differs":"too small to read","same":true,"sure":false}', false],
      ['{"differs":"rosé, not brut","same":false,"sure":true}', false],
    ] as const
  ) {
    const api = messagesApi(text);
    const judge = new AnthropicLabelJudge("test-key", api.fetchImpl);
    const picked = candidate(FIRST);
    const answer = await judge.matchCatalogPhoto(
      PHOTO,
      picked,
      picked.photo_url!,
    );
    assertEquals(answer.same, same, text);
    assertEquals(
      (api.sent[0].output_config as Record<string, unknown>).effort,
      "medium",
    );
    const content =
      (api.sent[0].messages as { content: Record<string, unknown>[] }[])[0]
        .content;
    assertEquals(content[1].source, { type: "url", url: picked.photo_url });
  }
});

Deno.test("each question marks its instruction to be stored, and a call is billed by the counts the API gives", async () => {
  const picked = candidate(FIRST);
  const stored = {
    input_tokens: 600,
    cache_creation_input_tokens: 1300,
    cache_read_input_tokens: 0,
    output_tokens: 150,
  };
  const pickApi = messagesApi('{"read":"","pick":1,"sure":true}', 200, stored);
  const pick = await new AnthropicLabelJudge("test-key", pickApi.fetchImpl)
    .pickCandidate(PHOTO, [picked]);
  assertEquals(pick.usage, stored);

  // An API that leaves the cache counts out stored and read nothing.
  const photoApi = messagesApi(
    '{"differs":"nothing","same":true,"sure":true}',
    200,
    { input_tokens: 1500, output_tokens: 100 },
  );
  const match = await new AnthropicLabelJudge("test-key", photoApi.fetchImpl)
    .matchCatalogPhoto(PHOTO, picked, picked.photo_url!);
  assertEquals(match.usage, {
    input_tokens: 1500,
    cache_creation_input_tokens: 0,
    cache_read_input_tokens: 0,
    output_tokens: 100,
  });

  for (const [body] of [pickApi.sent, photoApi.sent]) {
    const system = body.system as Record<string, unknown>[];
    assertEquals(system.length, 1);
    assertEquals(typeof system[0].text, "string");
    assertEquals(system[0].cache_control, { type: "ephemeral" });
  }
});

Deno.test("an answer outside the candidates, unreadable or refused by the API is no answer", async () => {
  const outside = new AnthropicLabelJudge(
    "test-key",
    messagesApi('{"read":"","pick":3,"sure":true}').fetchImpl,
  );
  await assertRejects(
    () => outside.pickCandidate(PHOTO, [candidate(FIRST)]),
    LabelJudgeUnavailable,
    "pick_out_of_range",
  );
  const unreadable = new AnthropicLabelJudge(
    "test-key",
    messagesApi("pick 1").fetchImpl,
  );
  await assertRejects(
    () => unreadable.pickCandidate(PHOTO, [candidate(FIRST)]),
    LabelJudgeUnavailable,
    "answer_unreadable",
  );
  const refused = new AnthropicLabelJudge(
    "test-key",
    messagesApi("", 400).fetchImpl,
  );
  await assertRejects(
    () => refused.pickCandidate(PHOTO, [candidate(FIRST)]),
    LabelJudgeUnavailable,
    "api_400",
  );
});

Deno.test("candidates are read in the order asked, named in English without the year, by the maker's own name", async () => {
  let asked = "";
  const repository = new SupabaseLabelCandidateRepository(
    "https://project.test",
    "service-key",
    ((url: unknown) => {
      asked = String(url);
      return Promise.resolve(
        new Response(JSON.stringify([
          {
            id: SECOND,
            name_ko: "마스미 긴센",
            name_en: null,
            producer: {
              name_ko: "미야사카",
              name_en: null,
              name_native: "真澄",
            },
            photo: { media_path: "sake/a b.webp", publish_status: "staging" },
          },
          {
            id: FIRST,
            name_ko: "무가 레세르바",
            name_en: "Muga Reserva 2019",
            producer: { name_ko: "무가", name_en: "Bodegas Muga" },
            photo: [{
              media_path: "wine/a b.webp",
              publish_status: "published",
            }],
          },
        ])),
      );
    }) as typeof fetch,
  );
  assertEquals(await repository.loadCandidates([FIRST, SECOND]), [
    {
      id: FIRST,
      name: "Muga Reserva",
      maker: "Bodegas Muga",
      photo_url:
        "https://project.test/storage/v1/object/public/alcohol-product-images/wine/a%20b.webp",
    },
    { id: SECOND, name: "마스미 긴센", maker: "真澄", photo_url: null },
  ]);
  assertEquals(
    asked.includes(`id=in.(${FIRST},${SECOND})&publish_status=eq.published`),
    true,
  );
});
