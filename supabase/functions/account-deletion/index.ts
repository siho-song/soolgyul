// Schedules the signed-in member's withdrawal (the contract's
// requestMyAccountDeletion) after checking each linked social login, and
// tells a phone whose sign-in has ended whether that was the account's
// deletion (getDeletionStateAfterSignOut).
import { jwtVerify, type JWTVerifyGetKey } from "npm:jose@6.2.18";
import { allowedOrigin, corsHeaders } from "../_shared/http.ts";
import { sessionKeys } from "../_shared/auth.ts";
import {
  DeletionError,
  type Environment,
  prepareProviderRevocation,
  type ProviderProof,
} from "./providers.ts";
import {
  boundedFetch,
  callerHeaders,
  serviceRoleHeaders,
} from "../_shared/supabase.ts";
import type {
  GetDeletionStateAfterSignOutRequest,
  GetDeletionStateAfterSignOutResponse,
  RequestMyAccountDeletionRequest,
  RequestMyAccountDeletionResponse,
} from "../_shared/contract/api.g.ts";

export async function handleAccountDeletion(
  request: Request,
  env: Environment = Deno.env.get,
  fetcher: typeof fetch = boundedFetch,
  keys?: JWTVerifyGetKey,
): Promise<Response> {
  const headers: Record<string, string> = {
    "Content-Type": "application/json",
    "Cache-Control": "no-store",
    ...corsHeaders(request),
  };
  const reply = (status: number, body: unknown) =>
    new Response(JSON.stringify(body), { status, headers });
  if (request.headers.has("Origin") && allowedOrigin(request) === null) {
    return reply(403, { error_code: "origin_rejected" });
  }
  if (request.method === "OPTIONS") {
    return new Response(null, { status: 204, headers });
  }
  if (request.method !== "POST") {
    return reply(405, { error_code: "method_not_allowed" });
  }
  try {
    // A phone whose sign-in has just ended asks why with the token it
    // last held, which Auth no longer takes.
    if (new URL(request.url).pathname.endsWith("/after-sign-out")) {
      const asked = await jsonBody<GetDeletionStateAfterSignOutRequest>(
        request,
      );
      if (typeof asked?.access_token !== "string") {
        throw new DeletionError("invalid_request");
      }
      const answer: GetDeletionStateAfterSignOutResponse = await signedOutState(
        asked.access_token,
        env,
        fetcher,
        keys,
      );
      return reply(200, answer);
    }
    const account = await signedInAccount(request, env, fetcher);
    const body = await jsonBody<RequestMyAccountDeletionRequest>(request);
    if (!body || typeof body !== "object" || typeof body.proof !== "object") {
      throw new DeletionError("invalid_request");
    }
    const answer: RequestMyAccountDeletionResponse = await requestDeletion(
      account,
      body.proof,
      env,
      fetcher,
    );
    return reply(200, answer);
  } catch (error) {
    // Never return/log upstream bodies, credentials, tokens or free text.
    return reply(error instanceof DeletionError ? error.status : 503, {
      error_code: error instanceof DeletionError
        ? error.code
        : "account_service_unavailable",
    });
  }
}

/** The request's JSON body; a body too large or not JSON is refused. */
async function jsonBody<T>(request: Request): Promise<Partial<T>> {
  const raw = await request.text();
  if (raw.length > 16384) throw new DeletionError("request_too_large", 413);
  try {
    return JSON.parse(raw);
  } catch {
    throw new DeletionError("invalid_request");
  }
}

/**
 * How long after its expiry a session token still tells whose it was: the
 * seven days a deletion can be taken back, and one more.
 */
const SIGNED_OUT_LOOKBACK_SECONDS = 8 * 24 * 60 * 60;

/**
 * Whether the account of a session that has ended is set to be deleted:
 * the only thing told on a token Auth has stopped taking. Its signature
 * must still hold, and it may have expired within the lookback.
 */
async function signedOutState(
  token: string,
  env: Environment,
  fetcher: typeof fetch,
  keys?: JWTVerifyGetKey,
): Promise<GetDeletionStateAfterSignOutResponse> {
  const url = env("SUPABASE_URL");
  const service = env("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !service) {
    throw new DeletionError("server_configuration_missing", 503);
  }
  let userId: string;
  try {
    const { payload } = await jwtVerify(
      token,
      keys ?? sessionKeys(),
      {
        audience: "authenticated",
        algorithms: ["ES256", "RS256"],
        clockTolerance: SIGNED_OUT_LOOKBACK_SECONDS,
      },
    );
    if (payload.role !== "authenticated" || typeof payload.sub !== "string") {
      throw new Error("not a member's session");
    }
    userId = payload.sub;
  } catch {
    throw new DeletionError("authorization_rejected", 401);
  }
  const response = await fetcher(
    url + "/rest/v1/users?select=deletion_requested_at,purged_at&id=eq." +
      encodeURIComponent(userId),
    { headers: serviceRoleHeaders(service) },
  );
  if (!response.ok) {
    throw new DeletionError("account_service_unavailable", 503);
  }
  const [account] = await response.json();
  return {
    deletion_state: !account || account.purged_at
      ? "purged"
      : account.deletion_requested_at
      ? "scheduled"
      : "active",
  };
}

/** The caller's account: who they are, and the calls made in their name. */
type SignedInAccount = {
  // deno-lint-ignore no-explicit-any
  user: any;
  // deno-lint-ignore no-explicit-any
  rpc: (name: string, body?: unknown, admin?: boolean) => Promise<any>;
  revokeSessions: () => Promise<void>;
};

/** Confirms the session with Auth before anything is read or changed. */
async function signedInAccount(
  request: Request,
  env: Environment,
  fetcher: typeof fetch,
): Promise<SignedInAccount> {
  const url = env("SUPABASE_URL");
  const key = env("SUPABASE_ANON_KEY");
  const service = env("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !key || !service) {
    throw new DeletionError("server_configuration_missing", 503);
  }
  const authorization = request.headers.get("authorization");
  if (!authorization?.startsWith("Bearer ")) {
    throw new DeletionError("authorization_required", 401);
  }
  const authResponse = await fetcher(url + "/auth/v1/user", {
    headers: { apikey: key, Authorization: authorization },
  });
  if (!authResponse.ok) {
    throw new DeletionError("authorization_rejected", 401);
  }
  const user = await authResponse.json();
  if (typeof user.id !== "string") {
    throw new DeletionError("authorization_rejected", 401);
  }
  const rpc = async (name: string, body: unknown = {}, admin = false) => {
    const response = await fetcher(url + "/rest/v1/rpc/" + name, {
      method: "POST",
      headers: admin
        ? serviceRoleHeaders(service)
        : callerHeaders(key, authorization),
      body: JSON.stringify(body),
    });
    if (!response.ok) {
      const failure = await response.json().catch(() => ({}));
      const known = [
        // This session began before the deletion was asked for elsewhere.
        "account_deletion_requested",
        "restore_window_closed",
        "active_account_required",
        "account_restore_unavailable",
        "account_not_found",
      ];
      if (known.includes(failure?.message)) {
        throw new DeletionError(failure.message, 409);
      }
      // A server that is down is worth another try; a refusal is not.
      throw response.status >= 500
        ? new DeletionError("account_service_unavailable", 503)
        : new DeletionError("account_action_failed", 409);
    }
    return response.json();
  };
  const revokeSessions = async () => {
    const logout = await fetcher(url + "/auth/v1/logout?scope=global", {
      method: "POST",
      headers: { apikey: key, Authorization: authorization },
    });
    if (!logout.ok && logout.status !== 401) {
      throw new DeletionError("session_revocation_pending", 503);
    }
  };
  return { user, rpc, revokeSessions };
}

/**
 * Schedules the deletion: every linked social login is checked first, then
 * the account is scheduled, the logins are unlinked and the sessions end.
 * Once scheduled the answer is the scheduled state: a login that could not
 * be unlinked leaves `provider_revoked` false rather than failing the request.
 */
async function requestDeletion(
  { user, rpc, revokeSessions }: SignedInAccount,
  // deno-lint-ignore no-explicit-any
  proof: any,
  env: Environment,
  fetcher: typeof fetch,
) {
  const current = await rpc("soolgyul_get_my_deletion_state");
  if (current.deletion_state === "purged") {
    throw new DeletionError("account_restore_unavailable", 409);
  }
  if (current.deletion_state === "scheduled" && current.provider_revoked) {
    await revokeSessions();
    return current;
  }
  const identities = user.identities ?? [];
  // Do not silently revoke only one of several linked social identities.
  if (
    identities.length === 0 ||
    new Set(identities.map((i: { provider: string }) => i.provider)).size !==
      identities.length
  ) {
    throw new DeletionError("linked_provider_review_required", 409);
  }
  const revocations: Array<() => Promise<void>> = [];
  for (const identity of identities) {
    const sub = identity.identity_data?.sub ?? identity.id;
    if (typeof sub !== "string") {
      throw new DeletionError("provider_identity_mismatch", 403);
    }
    revocations.push(
      await prepareProviderRevocation(
        { provider: identity.provider, id: sub },
        (proof?.providers?.[identity.provider] ??
          (identities.length === 1 ? proof : {})) as ProviderProof ?? {},
        env,
        fetcher,
      ),
    );
  }
  // Only the server may schedule it, and only after the checks above.
  const scheduled = await rpc("soolgyul_request_account_deletion", {
    target_user_id: user.id,
  }, true);
  let revoked = true;
  for (const revoke of revocations) {
    try {
      await revoke();
    } catch (error) {
      revoked = false;
      console.warn(
        "account_deletion: provider not revoked (" +
          (error instanceof DeletionError ? error.code : "request_failed") +
          ")",
      );
    }
  }
  // False when the account changed meanwhile (restored, or signed in again).
  const marked = revoked &&
    await rpc("soolgyul_mark_deletion_provider_revoked", {
        target_user_id: user.id,
        requested_at: scheduled.requested_at,
        authenticated_at: user.last_sign_in_at,
      }, true).catch(() => false) === true;
  // Invalidate refresh sessions globally. Product RLS already denies reads.
  await revokeSessions();
  return { ...scheduled, provider_revoked: marked };
}

if (import.meta.main) Deno.serve((request) => handleAccountDeletion(request));
