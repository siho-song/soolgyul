// The card store over HTTP: what a failed or odd PostgREST answer becomes,
// and that long lists are read whole.
import { errorResponse } from "../../_shared/errors.ts";
import {
  AnonymousGenerationLimitError,
  TasteCardRepositoryError,
} from "../../_shared/taste_card/service/errors.ts";
import { SupabaseTasteCardRepository } from "../../_shared/taste_card/service/repository.ts";
import { serviceRest } from "../../_shared/database/service_rest.ts";
import { SENSORY_QUESTIONNAIRE_VERSION } from "../../_shared/record_reading/record/questionnaire.ts";
import { loadRecordReadings } from "../../_shared/record_reading/load_record_readings.ts";
import { ITEM } from "../helpers/taste_card_service.ts";
import envelopeFixture from "../fixtures/taste_card_envelope_v3.json" with {
  type: "json",
};
import { assert, same } from "../helpers/assert.ts";

type Handler = (url: URL, init?: RequestInit) => Response | Promise<Response>;

/** A store whose every HTTP call is answered by [handler]; the URLs asked are kept. */
function storeAnswering(handler: Handler) {
  const urls: URL[] = [];
  const repository = new SupabaseTasteCardRepository(
    "https://db.test",
    "service",
    async (input, init) => {
      const url = new URL(String(input));
      urls.push(url);
      return await handler(url, init);
    },
  );
  return { repository, urls };
}

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status });

async function failureOf(work: () => Promise<unknown>): Promise<unknown> {
  try {
    await work();
  } catch (error) {
    return error;
  }
  throw new Error("expected a failure");
}

Deno.test("handoff timestamps update only a matching final attempt and never overwrite an earlier event", async () => {
  for (const platform of ["ios", "android"] as const) {
    for (
      const [arrived, displayed] of [[false, false], [true, false], [
        true,
        true,
      ]]
    ) {
      const column = platform +
        (displayed ? "_displayed_at" : arrived ? "_arrived_at" : "_clicked_at");
      const { repository, urls } = storeAnswering((url, init) => {
        same(init?.method, "PATCH");
        same(url.pathname, "/rest/v1/taste_card_generation_attempts");
        same(Object.fromEntries(url.searchParams), {
          anonymous_session_digest: "eq.digest",
          result_summary_id: "eq.card",
          state: "eq.final",
          [column]: "is.null",
        });
        const patch = JSON.parse(String(init?.body));
        same(Object.keys(patch), [column]);
        assert(Number.isFinite(Date.parse(patch[column])));
        return new Response(null, { status: 204 });
      });
      await repository.recordHandoff(
        "digest",
        "card",
        platform,
        arrived,
        displayed,
      );
      same(urls.length, 1);
    }
  }
});

Deno.test("repository: an HTML gateway page, a timeout or a dropped connection is a transient store failure", async () => {
  const failures: Array<[string, Handler, string]> = [
    [
      "html 502",
      () => new Response("<html>Bad Gateway</html>", { status: 502 }),
      "http_502",
    ],
    ["plain 504", () => new Response("timeout", { status: 504 }), "http_504"],
    [
      "timeout",
      () => {
        throw new DOMException("signal timed out", "TimeoutError");
      },
      "timeout",
    ],
    [
      "network",
      () => {
        throw new TypeError("connection reset");
      },
      "network_unavailable",
    ],
    [
      "statement cancelled",
      () => json({ code: "57014", message: "canceling statement" }, 500),
      "57014",
    ],
  ];
  for (const [label, handler, code] of failures) {
    const { repository } = storeAnswering(handler);
    same(
      await repository.loadCatalog(ITEM),
      { status: "unavailable_transient" },
      label,
    );
    const error = await failureOf(() => repository.getProfileGate("user"));
    assert(error instanceof TasteCardRepositoryError, `${label}: ${error}`);
    same([error.code, error.transient], [code, true], label);
  }
});

Deno.test("repository: a refusal keeps the database code and is not transient", async () => {
  const { repository } = storeAnswering(() =>
    json({ code: "42501", message: "permission denied" }, 403)
  );
  const error = await failureOf(() => repository.getProfileGate("user"));
  assert(error instanceof TasteCardRepositoryError);
  same([error.code, error.transient], ["42501", false]);
  const unreadable = await failureOf(() =>
    storeAnswering(() => new Response("<html>ok</html>")).repository
      .getProfileGate("user")
  );
  assert(unreadable instanceof TasteCardRepositoryError);
  same(unreadable.code, "response_invalid");
});

Deno.test("repository: a visitor at the limit is told when the next card may be made", async () => {
  const begin = (details?: string) =>
    failureOf(() =>
      storeAnswering(() =>
        json({
          code: "P0001",
          message: "anonymous_generation_limit_reached",
          details,
        }, 400)
      ).repository.beginAttempt(
        {
          attempt_ref: "ref",
          idempotency_key: "key",
          principal: {
            kind: "anonymous",
            anonymous_session_digest: "a".repeat(64),
            client_address_digest: "b".repeat(64),
          },
          request_digest: "c".repeat(64),
          reserved_record_id: "record",
          reserved_result_summary_id: "summary",
        } as Parameters<SupabaseTasteCardRepository["beginAttempt"]>[0],
      )
    );
  const told = await begin("2026-12-03T06:20:00Z");
  assert(told instanceof AnonymousGenerationLimitError, `${told}`);
  same(
    [told.code, told.retry_at],
    ["anonymous_generation_limit_reached", "2026-12-03T06:20:00.000Z"],
  );
  // A database that gives no moment, or one that does not read: none.
  for (const details of [undefined, "soon"]) {
    const untold = await begin(details);
    assert(untold instanceof AnonymousGenerationLimitError, `${untold}`);
    same(untold.retry_at, null, String(details));
  }
});

Deno.test("repository: a visitor's attempt keeps the ad campaign; a member's has none", async () => {
  const rows: Record<string, unknown>[] = [];
  const { repository } = storeAnswering((_url, init) => {
    rows.push(JSON.parse(String(init?.body)));
    return json([]);
  });
  const begin = (principal: unknown) =>
    failureOf(() =>
      repository.beginAttempt(
        {
          attempt_ref: "ref",
          idempotency_key: "key",
          principal,
          request_digest: "c".repeat(64),
          reserved_record_id: "record",
          reserved_result_summary_id: "summary",
        } as Parameters<SupabaseTasteCardRepository["beginAttempt"]>[0],
      )
    );
  await begin({
    kind: "anonymous",
    anonymous_session_digest: "a".repeat(64),
    ad_campaign: "web_onboarding",
    ad_source: "meta",
    ad_medium: "paid",
    ad_content: "image1",
    web_origin: true,
  });
  await begin({ kind: "authenticated", user_id: "user" });
  await begin({ kind: "anonymous", anonymous_session_digest: "b".repeat(64) });
  same(rows.map((row) => row.ad_campaign), ["web_onboarding", null, null]);
  same(rows.map((row) => row.ad_source), ["meta", null, null]);
  same(rows.map((row) => row.ad_medium), ["paid", null, null]);
  same(rows.map((row) => row.ad_content), ["image1", null, null]);
  same(rows.map((row) => row.web_origin), [true, null, false]);
});

Deno.test("repository: a stored card that does not read is an internal error, not the caller's", async () => {
  const { repository } = storeAnswering(() =>
    json({
      wire_schema_version: "taste-card-result-wire-v3",
      result_id: "40000000-0000-4000-8000-000000000001",
      record_id: null,
      snapshot_ref: "snapshot",
      ownership_state: "saved",
      alcohol_identification: {},
      rendered_snapshot: { not: "a view" },
      created_at: "2026-09-05T00:00:00.000Z",
    })
  );
  const error = await failureOf(() =>
    repository.getOwnedResult("40000000-0000-4000-8000-000000000001", "user")
  );
  assert(error instanceof TasteCardRepositoryError, String(error));
  same(error.code, "stored_result_invalid");
  const response = errorResponse(new Request("https://edge.test"), error);
  same(response.status, 500);
  same(await response.json(), { error_code: "internal_error" });
});

Deno.test("repository: a stored card row of another version is not a card", async () => {
  const { repository } = storeAnswering(() =>
    json({
      wire_schema_version: "taste-card-result-wire-v2",
      result_id: envelopeFixture.result_id,
      record_id: envelopeFixture.record_id,
      snapshot_ref: envelopeFixture.snapshot_ref,
      ownership_state: "saved",
      alcohol_identification: envelopeFixture.alcohol_identification,
      rendered_snapshot: envelopeFixture.view,
      created_at: envelopeFixture.created_at,
    })
  );
  const error = await failureOf(() =>
    repository.getOwnedResult(envelopeFixture.result_id, "user")
  );
  assert(error instanceof TasteCardRepositoryError, String(error));
  same(error.code, "stored_wire_schema_version_invalid");
});

Deno.test("repository: the look the store gives beside a card is marked on the card's note, as far as the note offers it", async () => {
  // The fixture is a card as sent; without the marks sending adds, its view
  // reads as a card as stored.
  // deno-lint-ignore no-explicit-any
  const stored = structuredClone(envelopeFixture.view) as any;
  for (const group of stored.note.appearance.groups) delete group.chosen;
  const row = (look: unknown) => ({
    wire_schema_version: "taste-card-result-wire-v3",
    result_id: envelopeFixture.result_id,
    record_id: envelopeFixture.record_id,
    snapshot_ref: envelopeFixture.snapshot_ref,
    ownership_state: "anonymous",
    alcohol_identification: envelopeFixture.alcohol_identification,
    rendered_snapshot: stored,
    ...(look === undefined ? {} : { look }),
    created_at: envelopeFixture.created_at,
  });
  const chosen = async (look: unknown) => {
    const { repository } = storeAnswering(() => json(row(look)));
    const card = await repository.getResultForAttempt("attempt");
    return card!.view.note!.appearance!.groups.map((group) => group.chosen);
  };
  same(await chosen({ appearance: "ruby", appearance_texture: "heavy" }), [
    "ruby",
    "heavy",
  ]);
  same(await chosen({ appearance_texture: "medium" }), [undefined, "medium"]);
  // A whisky's colour is no red wine's; a database before the look was
  // given, and a note with none, mark nothing.
  same(await chosen({ appearance: "mahogany" }), [undefined, undefined]);
  same(await chosen({}), [undefined, undefined]);
  same(await chosen(undefined), [undefined, undefined]);
  same(await chosen("ruby"), [undefined, undefined]);
});

Deno.test("repository: an attempt whose card is gone has no result", async () => {
  const { repository } = storeAnswering(() => new Response("null"));
  same(await repository.getResultForAttempt("attempt"), null);
});

Deno.test("repository: an attempt stored as history_unavailable reads as a general retry", async () => {
  const row = {
    attempt_ref: "attempt",
    idempotency_key: "10000000-0000-4000-8000-000000000001",
    request_digest: "digest",
    state: "retryable",
    reserved_record_id: "record",
    reserved_result_summary_id: "result",
    error_code: "history_unavailable",
    retry_after: "2026-09-05T00:00:30.000Z",
    result_summary_id: null,
    claim_snapshot_id: null,
    conversion_key_version: null,
    conversion_expires_at: null,
    created_at: "2026-09-05T00:00:00.000Z",
    updated_at: "2026-09-05T00:00:00.000Z",
  };
  const { repository } = storeAnswering(() => json([row]));
  const attempt = await repository.findAttempt(
    { kind: "authenticated", user_id: "user" },
    row.idempotency_key,
  );
  same(attempt?.error_code, "engine_temporarily_unavailable");
  const unknown = await failureOf(() =>
    storeAnswering(() => json([{ ...row, error_code: "made_up" }])).repository
      .findAttempt({ kind: "authenticated", user_id: "user" }, "key")
  );
  assert(unknown instanceof TasteCardRepositoryError);
  same(unknown.code, "attempt_error_invalid");
});

Deno.test("records: every record is read past the API's 1000-row cap, from the records and not from their cards", async () => {
  const records = Array.from({ length: 2500 }, (_, index) => ({
    id: `record-${index}`,
    created_at: "2026-09-05T00:00:00Z",
    // A questionnaire without a reader: the record is listed without a reading.
    questionnaire_version: "sensory-questionnaire-v0",
    alcohol_item_id: "item",
    answers: [],
  }));
  const urls: URL[] = [];
  const rest = serviceRest("https://db.test", "service", (input) => {
    const url = new URL(String(input));
    urls.push(url);
    // Like PostgREST, never more than 1000 rows in one answer.
    const offset = Number(url.searchParams.get("offset") ?? 0);
    const limit = Math.min(Number(url.searchParams.get("limit") ?? 1000), 1000);
    return Promise.resolve(json(records.slice(offset, offset + limit)));
  });
  const loaded = await loadRecordReadings(rest, "user");
  same(loaded.length, 2500);
  same(loaded.at(-1)?.record_id, "record-2499");
  assert(loaded.every((record) => record.reading === null));
  same(urls.length, 3);
  for (const url of urls) {
    same(url.pathname.split("/").at(-1), "drink_records");
    same(url.searchParams.get("order"), "created_at.asc,id.asc");
    assert(!url.search.includes("semantic_snapshot"));
  }
});

const wine = {
  id: ITEM,
  category: { category_key: "wine" },
  producer_id: "maker",
  region_key: "fr_pauillac",
  name_ko: "런릭",
  name_en: "Runrig",
  abv_percent: 15,
  style_key: "red_wine",
  vintage_year: null,
  grape_variety_keys: ["syrah", "merlot"],
  grape_shares: { syrah: 70, merlot: 30 },
  ingredient_keys: [],
};
const annual = {
  ...wine,
  id: "year",
  wine_item_id: ITEM,
  vintage_year: 2018,
  abv_percent: 13.5,
  grape_variety_keys: ["merlot", "syrah"],
  grape_shares: { merlot: 80, syrah: 20 },
  profile: [{
    alcohol_item_id: "year",
    body: 5,
    sweetness: 4,
    level_sources: { body: 1, sweetness: 4 },
  }],
};
function answerWine(url: URL, years: unknown[]) {
  if (url.pathname.endsWith("/alcohol_tasting_profiles")) {
    return json([{
      alcohol_item_id: ITEM,
      body: 2,
      sweetness: 1,
      level_sources: { body: 1, sweetness: 1 },
    }]);
  }
  if (!url.pathname.endsWith("/alcohol_items")) return json([]);
  return json(url.searchParams.has("or") ? years : [wine]);
}

Deno.test("repository: a card and subsequent readings use only the requested wine and year", async () => {
  const years = [annual, {
    ...annual,
    id: "other",
    vintage_year: 2019,
    profile: null,
    grape_variety_keys: ["pinot_noir"],
    grape_shares: {},
  }];
  const { repository, urls } = storeAnswering((url) => answerWine(url, years));
  const plain = await repository.loadCatalog(ITEM);
  assert(plain.status === "ready");
  same([plain.abv_percent, plain.bottle.vintage_year], [15, null]);
  same(plain.product.wine?.leadingGrape, "syrah");
  same(urls.some((url) => url.searchParams.has("or")), false);
  const year = await repository.loadCatalog(ITEM, 2018);
  assert(year.status === "ready");
  same([year.abv_percent, year.bottle.vintage_year], [13.5, 2018]);
  same(year.product.wine?.leadingGrape, "merlot");
  same([year.product.levels.body, year.product.levels.sweetness], [5, 1]);
  const asked = urls.find((url) => url.searchParams.has("or"))!;
  same(asked.searchParams.get("publish_status"), "eq.vintage");
  same(
    asked.searchParams.get("or"),
    "(and(wine_item_id.eq." + ITEM + ",vintage_year.eq.2018))",
  );

  const calls: string[] = [];
  const rest = serviceRest("https://db.test", "service", (input) => {
    const url = new URL(String(input));
    if (url.pathname.endsWith("/drink_records")) {
      assert(
        url.searchParams.get("select")?.includes(
          "note:tasting_notes(vintage_year)",
        ),
      );
      return Promise.resolve(
        json([2018, 2019, null, 2018, 2021].map((v, n) => ({
          id: "record-" + n,
          alcohol_item_id: ITEM,
          created_at: "2026-09-05T00:00:00Z",
          questionnaire_version: SENSORY_QUESTIONNAIRE_VERSION,
          answers: [],
          note: v === null ? null : { vintage_year: v },
        }))),
      );
    }
    if (url.searchParams.has("or")) calls.push(url.searchParams.get("or")!);
    return Promise.resolve(answerWine(url, years));
  });
  const records = await loadRecordReadings(rest, "user");
  same(calls.length, 1);
  same(calls[0].split("vintage_year.eq.2018").length, 2);
  same(records.map((r) => r.drink_id), Array(5).fill(ITEM));
  const bottles = records.map((r) => r.reading!.bottle);
  same(bottles.map((b) => b.vintage_year), [2018, 2019, null, 2018, 2021]);
  same(bottles.map((b) => b.wine?.leadingGrape), [
    "merlot",
    "pinot_noir",
    "syrah",
    "merlot",
    "syrah",
  ]);
  same(bottles[1].wine?.shares, {});
  same(bottles[0].levels.body?.level, 5);
  same(bottles[0].levels.sweetness?.level, 1);
  same(bottles[2].levels.body?.level, 2);
});

Deno.test("record readings keep direct edition IDs and require the exact parent, year and link", async () => {
  const rest = serviceRest("https://db.test", "service", (input) => {
    const url = new URL(String(input));
    if (url.pathname.endsWith("/drink_records")) {
      assert(
        url.searchParams.get("select")?.includes(
          "recorded:alcohol_items!alcohol_item_id(",
        ),
      );
      return Promise.resolve(json(["year", "another", "year"].map((id, n) => ({
        id: "old-" + n,
        alcohol_item_id: id,
        created_at: "2026-09-05T00:00:00Z",
        questionnaire_version: SENSORY_QUESTIONNAIRE_VERSION,
        answers: [],
        recorded: {
          id,
          publish_status: "vintage",
          wine_item_id: ITEM,
          vintage_year: 2018,
        },
        note: n === 2 ? { vintage_year: 2019 } : null,
      }))));
    }
    return Promise.resolve(answerWine(url, [annual]));
  });
  const rows = await loadRecordReadings(rest, "user");
  same(rows.map((r) => r.drink_id), ["year", "another", "year"]);
  same(rows[0].reading!.bottle.levels.body?.level, 5);
  same(rows[0].reading!.bottle.vintage_year, 2018);
  same(rows.slice(1).map((r) => r.reading), [null, null]);
});

Deno.test("repository: inconsistent or ambiguous links contribute no annual facts", async () => {
  for (
    const rows of [
      [annual, annual],
      [{ ...annual, producer_id: "other" }],
      [{ ...annual, style_key: "white_wine" }],
      [{ ...annual, category: { category_key: "sake" } }],
      [{ ...annual, wine_item_id: "other" }],
      [{ ...annual, vintage_year: 2017 }],
      [{ ...annual, fit_review_fields: ["producer_key"] }],
    ]
  ) {
    const { repository } = storeAnswering((url) => answerWine(url, rows));
    const result = await repository.loadCatalog(ITEM, 2018);
    assert(result.status === "ready");
    same([
      result.abv_percent,
      result.bottle.vintage_year,
      result.product.wine?.leadingGrape,
      result.product.levels.body,
    ], [15, 2018, "syrah", 2]);
  }
});

Deno.test("repository: held facts and reviewed strength do not leak through the card header", async () => {
  const { repository } = storeAnswering((url) =>
    answerWine(url, [{
      ...annual,
      abv_needs_review: true,
      fit_review_fields: ["grape_variety_keys", "body"],
    }])
  );
  const result = await repository.loadCatalog(ITEM, 2018);
  assert(result.status === "ready");
  same(result.bottle.grape_keys, []);
  same(result.product.wine?.leadingGrape, null);
  same(result.abv_percent, null);
  same(result.product.levels.body, undefined);
});

Deno.test("repository: a broader vintage does not erase a subregion, incompatible regions do not win by year", async () => {
  for (
    const [base, year, expected] of [
      ["fr_pauillac", "fr_bordeaux", "fr_pauillac"],
      ["fr_bordeaux", "fr_pauillac", "fr_pauillac"],
      ["fr_pauillac", "fr_saint_emilion", "fr_bordeaux"],
      ["fr_pauillac", "it_montalcino", null],
    ]
  ) {
    const { repository } = storeAnswering((url) =>
      url.searchParams.get("publish_status") === "eq.published" &&
        url.pathname.endsWith("/alcohol_items")
        ? json([{ ...wine, region_key: base }])
        : answerWine(url, [{ ...annual, region_key: year }])
    );
    const result = await repository.loadCatalog(ITEM, 2018);
    assert(result.status === "ready");
    same(result.product.regionKey, expected);
    same(result.bottle.region_key, expected);
    same(result.product.wine?.leadingGrape, "merlot");
  }
});

Deno.test("repository: a dated legacy item is not the parent of a different year", async () => {
  const { repository } = storeAnswering((url) =>
    url.searchParams.get("publish_status") === "eq.published" &&
      url.pathname.endsWith("/alcohol_items")
      ? json([{ ...wine, vintage_year: 2015 }])
      : answerWine(url, [annual])
  );
  const sameYear = await repository.loadCatalog(ITEM, 2015);
  const other = await repository.loadCatalog(ITEM, 2018);
  assert(sameYear.status === "ready" && other.status === "ready");
  same(sameYear.product.wine?.leadingGrape, "syrah");
  same([
    other.product.vintageYear,
    other.abv_percent,
    other.product.wine?.leadingGrape,
  ], [2018, null, null]);
  same(other.product.levels, {});
});

Deno.test("repository: one reviewed label cannot authorize other vintages or producers", async () => {
  const proof = {
    identity_pair: [
      [
        annual.id,
        "estate",
        annual.style_key,
        2018,
        annual.name_ko,
        annual.name_en,
      ],
      [
        wine.id,
        wine.producer_id,
        wine.style_key,
        null,
        wine.name_ko,
        wine.name_en,
      ],
    ],
  };
  const linked = {
    ...annual,
    producer_id: "estate",
    wine_vintage_links: proof,
  };
  for (
    const [row, expected] of [
      [linked, 13.5],
      [{ ...linked, id: "elsewhere" }, 15],
      [{ ...linked, name_en: "other" }, 15],
      [{ ...linked, producer_id: "other" }, 15],
      [{ ...linked, style_key: "white_wine" }, 15],
      [{ ...linked, wine_vintage_links: {} }, 15],
    ] as const
  ) {
    const { repository } = storeAnswering((url) => answerWine(url, [row]));
    const result = await repository.loadCatalog(ITEM, 2018);
    assert(result.status === "ready");
    same(result.abv_percent, expected);
  }
});
