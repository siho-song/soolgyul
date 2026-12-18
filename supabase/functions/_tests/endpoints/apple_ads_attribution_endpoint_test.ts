import {
  type AppleAdsDependencies,
  type AppleAttribution,
  attributionFrom,
  handleAppleAdsAttributionRequest,
} from "../../apple-ads-attribution/index.ts";
import { same } from "../helpers/assert.ts";

const member = async () => ({ user_id: "user-1" });
const visitor = async () => null;

const tapThrough = {
  attribution: true,
  orgId: 40669820,
  campaignId: 542370539,
  conversionType: "Download",
  clickDate: "2024-10-08T17:17Z",
  claimType: "Click",
  adGroupId: 542317095,
  countryOrRegion: "KR",
  keywordId: 87675432,
  adId: 542317136,
  supplyPlacement: "APPSTORE_SEARCH_RESULTS",
};

function post(body: unknown): Request {
  return new Request(
    "https://example.test/functions/v1/apple-ads-attribution",
    {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(body),
    },
  );
}

type World = {
  dependencies: AppleAdsDependencies;
  kept: Map<string, AppleAttribution>;
  asked: string[];
  waited: number[];
};

/** Apple answers each try with the next status (and the body on a 200). */
function world(
  statuses: number[],
  { enabled = true, body = tapThrough as unknown } = {},
): World {
  const kept = new Map<string, AppleAttribution>();
  const asked: string[] = [];
  const waited: number[] = [];
  return {
    kept,
    asked,
    waited,
    dependencies: {
      enabled,
      store: () => ({
        has: async (userId) => kept.has(userId),
        keep: async (userId, attribution) => {
          if (!kept.has(userId)) kept.set(userId, attribution);
        },
      }),
      askApple: async (token) => {
        asked.push(token);
        const status = statuses[asked.length - 1] ?? 500;
        return status === 200
          ? Response.json(body)
          : new Response("", { status });
      },
      wait: async (ms) => {
        waited.push(ms);
      },
    },
  };
}

Deno.test("apple-ads-attribution keeps Apple's answer once per member, never the token", async () => {
  const { dependencies, kept, asked } = world([200]);
  const first = await handleAppleAdsAttributionRequest(
    post({ token: "token-1" }),
    dependencies,
    member,
  );
  same(first.status, 200);
  same(await first.json(), { kept: true });
  same(asked, ["token-1"]);
  same(kept.get("user-1"), {
    attributed: true,
    campaign_id: 542370539,
    ad_group_id: 542317095,
    keyword_id: 87675432,
    ad_id: 542317136,
    claim_type: "Click",
    conversion_type: "Download",
    country_or_region: "KR",
    supply_placement: "APPSTORE_SEARCH_RESULTS",
  });

  // A second phone of the same member is not checked with Apple again.
  const again = await handleAppleAdsAttributionRequest(
    post({ token: "token-2" }),
    dependencies,
    member,
  );
  same(await again.json(), { kept: true });
  same(asked, ["token-1"]);
});

Deno.test("apple-ads-attribution keeps an install no ad brought as not attributed", async () => {
  const { dependencies, kept } = world([200], {
    body: { attribution: false },
  });
  const response = await handleAppleAdsAttributionRequest(
    post({ token: "t" }),
    dependencies,
    member,
  );
  same(await response.json(), { kept: true });
  same(kept.get("user-1")?.attributed, false);
  same(kept.get("user-1")?.campaign_id, null);
});

Deno.test("apple-ads-attribution asks nothing and keeps nothing while it is off", async () => {
  const { dependencies, kept, asked } = world([200], { enabled: false });
  const response = await handleAppleAdsAttributionRequest(
    post({ token: "t" }),
    dependencies,
    member,
  );
  same(response.status, 200);
  same(await response.json(), { kept: false });
  same(asked, []);
  same(kept.size, 0);
});

Deno.test("apple-ads-attribution tries a not-ready token three times, five seconds apart", async () => {
  const ready = world([404, 404, 200]);
  const answer = await handleAppleAdsAttributionRequest(
    post({ token: "t" }),
    ready.dependencies,
    member,
  );
  same(await answer.json(), { kept: true });
  same(ready.asked.length, 3);
  same(ready.waited, [5000, 5000]);

  const never = world([404, 404, 404, 200]);
  const late = await handleAppleAdsAttributionRequest(
    post({ token: "t" }),
    never.dependencies,
    member,
  );
  same(await late.json(), { kept: false });
  same(never.asked.length, 3);
  same(never.kept.size, 0);
});

Deno.test("apple-ads-attribution leaves a refused token or Apple being down for the next launch", async () => {
  for (const status of [400, 500]) {
    const { dependencies, kept, asked, waited } = world([status]);
    const response = await handleAppleAdsAttributionRequest(
      post({ token: "t" }),
      dependencies,
      member,
    );
    same(await response.json(), { kept: false }, `status ${status}`);
    same(asked.length, 1);
    same(waited, []);
    same(kept.size, 0);
  }
});

Deno.test("apple-ads-attribution refuses a visitor and a missing or oversized token", async () => {
  const { dependencies, asked } = world([200]);
  const signedOut = await handleAppleAdsAttributionRequest(
    post({ token: "t" }),
    dependencies,
    visitor,
  );
  same(signedOut.status, 401);
  for (const body of [{}, { token: "" }, { token: "x".repeat(4097) }]) {
    const response = await handleAppleAdsAttributionRequest(
      post(body),
      dependencies,
      member,
    );
    same(response.status, 400);
    same(await response.json(), { error_code: "attribution_token_invalid" });
  }
  same(asked, []);
});

Deno.test("Apple's answer becomes a row only in the shape Apple documents", () => {
  same(attributionFrom(null), null);
  same(attributionFrom({ campaignId: 1 }), null);
  same(
    attributionFrom({
      attribution: true,
      campaignId: "542370539",
      adGroupId: -1,
      countryOrRegion: "toolongcountry",
    }),
    {
      attributed: true,
      campaign_id: null,
      ad_group_id: null,
      keyword_id: null,
      ad_id: null,
      claim_type: null,
      conversion_type: null,
      country_or_region: null,
      supply_placement: null,
    },
  );
});
