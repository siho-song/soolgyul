import {
  adVisitOf,
  parseCreateTasteCardResultRequest,
} from "../../_shared/taste_card/service/serialization.ts";
import flutterWire from "../fixtures/sensory_flutter_wire_v2.json" with {
  type: "json",
};

function requestWithIdentification(identification: Record<string, unknown>) {
  const request: Record<string, unknown> = structuredClone(flutterWire);
  request.alcohol_identification = identification;
  return request;
}

function rejectionCode(request: Record<string, unknown>): string | undefined {
  try {
    parseCreateTasteCardResultRequest(request);
  } catch (error) {
    return (error as { code?: string }).code;
  }
  return undefined;
}

function expectCode(actual: string | undefined, expected: string) {
  if (actual !== expected) {
    throw new Error(`expected ${expected}, received ${actual}`);
  }
}

Deno.test("catalog matches must carry a UUID item id before any attempt exists", () => {
  const catalogMatch = (alcoholItemId: unknown) =>
    requestWithIdentification({
      mode: "catalog_match",
      alcohol_item_id: alcoholItemId,
      alcohol_name_snapshot: "테스트 와인",
      category: "wine",
    });
  const parsed = parseCreateTasteCardResultRequest(
    catalogMatch("20000000-0000-4000-8000-000000000001"),
  );
  if (
    parsed.alcohol_identification.alcohol_item_id !==
      "20000000-0000-4000-8000-000000000001"
  ) {
    throw new Error("catalog match lost");
  }
  expectCode(rejectionCode(catalogMatch("alcohol-item-1")), "uuid_required");
  expectCode(rejectionCode(catalogMatch(null)), "string_required");
});

Deno.test("a drink entered by name is refused: the old mode and the old key fail closed", () => {
  expectCode(
    rejectionCode(requestWithIdentification({
      mode: "direct_input",
      alcohol_item_id: null,
      alcohol_name_snapshot: "직접 입력 술",
      category: null,
    })),
    "direct_input_removed",
  );
  expectCode(
    rejectionCode(requestWithIdentification({
      mode: "catalog_match",
      alcohol_item_id: "20000000-0000-4000-8000-000000000001",
      entered_alcohol_name: null,
      alcohol_name_snapshot: "테스트 와인",
      category: "wine",
    })),
    "entered_alcohol_name_removed",
  );
});

Deno.test("the look chosen with the answers may come with the request, as option keys by the note's field", () => {
  const withLook = (look: unknown) => ({
    ...structuredClone(flutterWire) as Record<string, unknown>,
    look,
  });
  const look = (value: unknown) =>
    parseCreateTasteCardResultRequest(withLook(value)).look;
  const same = (actual: unknown, expected: unknown) => {
    if (JSON.stringify(actual) !== JSON.stringify(expected)) {
      throw new Error(`${JSON.stringify(actual)}`);
    }
  };
  same(look({ appearance: "garnet", appearance_texture: "medium" }), {
    appearance: "garnet",
    appearance_texture: "medium",
  });
  same(look({ appearance_texture: "milky" }), { appearance_texture: "milky" });
  same(look({}), {});
  // A request without a look, or with a null one, reads as it always did.
  const plain = parseCreateTasteCardResultRequest(structuredClone(flutterWire));
  if ("look" in plain) throw new Error("a look appeared from nowhere");
  if (
    "look" in parseCreateTasteCardResultRequest(withLook(null))
  ) throw new Error("a null look became one");
  // Nothing but the two fields, and nothing but an option key in them.
  expectCode(
    rejectionCode(withLook({ appearance: "garnet", serving: "neat" })),
    "wire_keys_mismatch",
  );
  expectCode(rejectionCode(withLook({ appearance: 3 })), "string_required");
  expectCode(
    rejectionCode(withLook({ appearance: "Garnet; drop table" })),
    "look_option_invalid",
  );
  expectCode(
    rejectionCode(withLook({ appearance_texture: "a".repeat(41) })),
    "look_option_invalid",
  );
});

Deno.test("the aromas of the palate and the finish may come with the request; none, null or empty reads as before", () => {
  const withAromas = (fields: Record<string, unknown>) => ({
    ...structuredClone(flutterWire) as Record<string, unknown>,
    ...fields,
  });
  const parsed = parseCreateTasteCardResultRequest(
    withAromas({
      palate_aromas: ["cherry", "vanilla"],
      finish_aromas: ["oak"],
    }),
  );
  if (JSON.stringify(parsed.palate_aromas) !== '["cherry","vanilla"]') {
    throw new Error(`palate ${JSON.stringify(parsed.palate_aromas)}`);
  }
  if (JSON.stringify(parsed.finish_aromas) !== '["oak"]') {
    throw new Error(`finish ${JSON.stringify(parsed.finish_aromas)}`);
  }
  // Left out, null or empty: the request reads, and digests, as before.
  for (
    const none of [{}, { palate_aromas: null }, {
      palate_aromas: [],
      finish_aromas: [],
    }]
  ) {
    const plain = parseCreateTasteCardResultRequest(withAromas(none));
    if ("palate_aromas" in plain || "finish_aromas" in plain) {
      throw new Error(`aromas from nowhere: ${JSON.stringify(none)}`);
    }
  }
  expectCode(
    rejectionCode(withAromas({ palate_aromas: "cherry" })),
    "array_required",
  );
  expectCode(
    rejectionCode(withAromas({ finish_aromas: [3] })),
    "string_required",
  );
});

Deno.test("a wine's year may come with the drink; none sent or null reads as before", () => {
  const withYear = (year: unknown) =>
    requestWithIdentification({
      mode: "catalog_match",
      alcohol_item_id: "20000000-0000-4000-8000-000000000001",
      alcohol_name_snapshot: "테스트 와인",
      category: "wine",
      vintage_year: year,
    });
  const year = (value: unknown) =>
    parseCreateTasteCardResultRequest(withYear(value)).alcohol_identification;
  if (year(2018).vintage_year !== 2018) throw new Error("year lost");
  if ("vintage_year" in year(null)) throw new Error("null year kept");
  const plain = parseCreateTasteCardResultRequest(structuredClone(flutterWire));
  if ("vintage_year" in plain.alcohol_identification) {
    throw new Error("a year appeared from nowhere");
  }
  for (const bad of [18, 2018.5, "2018", 3000]) {
    expectCode(rejectionCode(withYear(bad)), "vintage_year_invalid");
  }
});

Deno.test("an ad campaign rides beside the request: a plain name is kept, anything else is none, and the parsed request is the same", () => {
  const plain = structuredClone(flutterWire) as Record<string, unknown>;
  const named = {
    ...plain,
    ad_campaign: " web_onboarding ",
    ad_source: " Meta ",
    ad_medium: " PAID ",
    ad_content: "기본-1",
  };
  const visit = adVisitOf(named);
  if (
    visit.ad_source !== "meta" || visit.ad_medium !== "paid" ||
    visit.ad_content !== "기본-1" ||
    adVisitOf({ ad_content: "https://example.com/" }).ad_content !== null
  ) throw new Error("bad attribution");
  if (
    JSON.stringify(parseCreateTasteCardResultRequest(named)) !==
      JSON.stringify(parseCreateTasteCardResultRequest(plain))
  ) {
    throw new Error("the campaign changed the parsed request");
  }
  const seen = [
    named,
    { ad_campaign: "새 잠재 고객" },
    { ad_campaign: "<script>" },
    { ad_campaign: "x".repeat(101) },
    { ad_campaign: 7 },
    {},
  ].map((body) => adVisitOf(body).ad_campaign);
  const expected = ["web_onboarding", "새 잠재 고객", null, null, null, null];
  if (JSON.stringify(seen) !== JSON.stringify(expected)) {
    throw new Error(
      `expected ${JSON.stringify(expected)}, got ${JSON.stringify(seen)}`,
    );
  }
});
