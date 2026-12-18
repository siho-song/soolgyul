// Apple Ads (the contract's keepMyAppleAdsAttribution): the iPhone app sends
// the attribution token Apple's AdServices made on the phone once a member is
// in. The token is checked with Apple, and Apple's answer (which campaign, ad
// group, keyword and ad brought the install, or none) is kept once per member
// in apple_ads_attributions. The token itself is never kept. Until the
// project's APPLE_ADS_ATTRIBUTION secret is "on" nothing is asked of Apple or
// kept, and the phone sends again at its next launch.
import {
  answerBeforeWork,
  jsonResponse,
  readJsonBody,
  SoolgyulHttpError,
} from "../_shared/http.ts";
import { errorResponse } from "../_shared/errors.ts";
import {
  requireSignedIn,
  resolveCaller,
  type TasteCardAuthContext,
} from "../_shared/auth.ts";
import {
  boundedFetch,
  postgrestJson,
  serviceRoleEnv,
  serviceRoleHeaders,
} from "../_shared/supabase.ts";
import type {
  KeepMyAppleAdsAttributionRequest,
  KeepMyAppleAdsAttributionResponse,
} from "../_shared/contract/api.g.ts";

const APPLE_ATTRIBUTION_URL = "https://api-adservices.apple.com/api/v1/";

/**
 * Apple answers 404 when a valid token is checked too soon after it was
 * made, and advises up to three tries five seconds apart.
 */
const NOT_READY_TRIES = 3;
const NOT_READY_WAIT_MS = 5_000;

/** One row of apple_ads_attributions, without the member. */
export type AppleAttribution = {
  attributed: boolean;
  campaign_id: number | null;
  ad_group_id: number | null;
  keyword_id: number | null;
  ad_id: number | null;
  claim_type: string | null;
  conversion_type: string | null;
  country_or_region: string | null;
  supply_placement: string | null;
};

export type AttributionStore = {
  /** Whether the member's answer is already kept. */
  has(userId: string): Promise<boolean>;
  /** Keeps the answer; a second one for the same member is ignored. */
  keep(userId: string, attribution: AppleAttribution): Promise<void>;
};

export type AppleAdsDependencies = {
  /** The APPLE_ADS_ATTRIBUTION secret is "on". */
  enabled: boolean;
  store: () => AttributionStore;
  askApple: (token: string) => Promise<Response>;
  wait: (ms: number) => Promise<void>;
};

function tokenFrom(body: unknown): string {
  const { token } = (body && typeof body === "object" ? body : {}) as Partial<
    Record<keyof KeepMyAppleAdsAttributionRequest, unknown>
  >;
  if (typeof token !== "string" || token.length === 0 || token.length > 4096) {
    throw new SoolgyulHttpError(400, "attribution_token_invalid");
  }
  return token;
}

function id(value: unknown): number | null {
  return typeof value === "number" && Number.isSafeInteger(value) && value > 0
    ? value
    : null;
}

function text(value: unknown, longest: number): string | null {
  return typeof value === "string" && value.length > 0 &&
      value.length <= longest
    ? value
    : null;
}

/** Apple's answer as a row; null when it is not one Apple documents. */
export function attributionFrom(body: unknown): AppleAttribution | null {
  if (!body || typeof body !== "object") return null;
  const answer = body as Record<string, unknown>;
  if (typeof answer.attribution !== "boolean") return null;
  return {
    attributed: answer.attribution,
    campaign_id: id(answer.campaignId),
    ad_group_id: id(answer.adGroupId),
    keyword_id: id(answer.keywordId),
    ad_id: id(answer.adId),
    claim_type: text(answer.claimType, 40),
    conversion_type: text(answer.conversionType, 40),
    country_or_region: text(answer.countryOrRegion, 8),
    supply_placement: text(answer.supplyPlacement, 60),
  };
}

/**
 * Apple's answer for the token; null when Apple refuses it (400), is down,
 * is still not ready after the advised tries, or answers something else.
 */
async function appleAnswer(
  token: string,
  dependencies: AppleAdsDependencies,
): Promise<AppleAttribution | null> {
  for (let attempt = 1;; attempt++) {
    let response: Response;
    try {
      response = await dependencies.askApple(token);
    } catch {
      return null;
    }
    if (response.ok) {
      try {
        return attributionFrom(await response.json());
      } catch {
        return null;
      }
    }
    await response.body?.cancel();
    if (response.status !== 404 || attempt >= NOT_READY_TRIES) return null;
    await dependencies.wait(NOT_READY_WAIT_MS);
  }
}

class AttributionStoreError extends SoolgyulHttpError {
  constructor() {
    super(503, "attribution_store_unavailable");
  }
}

function storeFromEnv(): AttributionStore {
  const { url, key } = serviceRoleEnv();
  const table = `${url}/rest/v1/apple_ads_attributions`;
  const failure = () => new AttributionStoreError();
  return {
    async has(userId) {
      const rows = await postgrestJson<unknown[]>(
        boundedFetch,
        `${table}?select=user_id&user_id=eq.${encodeURIComponent(userId)}`,
        { headers: serviceRoleHeaders(key) },
        failure,
      );
      return Array.isArray(rows) && rows.length > 0;
    },
    async keep(userId, attribution) {
      await postgrestJson<null>(
        boundedFetch,
        table,
        {
          method: "POST",
          headers: {
            ...serviceRoleHeaders(key),
            Prefer: "resolution=ignore-duplicates,return=minimal",
          },
          body: JSON.stringify({ user_id: userId, ...attribution }),
        },
        failure,
      );
    },
  };
}

const liveDependencies = (): AppleAdsDependencies => ({
  enabled: Deno.env.get("APPLE_ADS_ATTRIBUTION") === "on",
  store: storeFromEnv,
  askApple: (token) =>
    fetch(APPLE_ATTRIBUTION_URL, {
      method: "POST",
      headers: { "Content-Type": "text/plain" },
      body: token,
      signal: AbortSignal.timeout(10_000),
    }),
  wait: (ms) => new Promise((resolve) => setTimeout(resolve, ms)),
});

export async function handleAppleAdsAttributionRequest(
  request: Request,
  dependencies: AppleAdsDependencies = liveDependencies(),
  resolveAuth: (request: Request) => Promise<TasteCardAuthContext | null> =
    resolveCaller,
): Promise<Response> {
  const early = answerBeforeWork(request, ["POST"]);
  if (early !== null) return early;
  const answer = (kept: boolean): Response =>
    jsonResponse(
      request,
      200,
      { kept } satisfies KeepMyAppleAdsAttributionResponse,
    );
  try {
    const auth = requireSignedIn(await resolveAuth(request));
    const token = tokenFrom(await readJsonBody(request));
    if (!dependencies.enabled) return answer(false);
    const store = dependencies.store();
    if (await store.has(auth.user_id)) return answer(true);
    const attribution = await appleAnswer(token, dependencies);
    if (attribution === null) return answer(false);
    await store.keep(auth.user_id, attribution);
    return answer(true);
  } catch (error) {
    return errorResponse(request, error);
  }
}

if (import.meta.main) {
  Deno.serve((request) => handleAppleAdsAttributionRequest(request));
}
