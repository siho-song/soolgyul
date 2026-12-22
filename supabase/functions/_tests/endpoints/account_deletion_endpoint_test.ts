import { handleAccountDeletion } from "../../account-deletion/index.ts";
import { prepareProviderRevocation } from "../../account-deletion/providers.ts";
import {
  finalizeWithdrawnAccount,
  type WithdrawalPurgeStore,
} from "../../account-retention-purge/finalize.ts";
import { handleRetentionJob } from "../../account-retention-purge/index.ts";
import { SupabaseWithdrawalPurgeStore } from "../../account-retention-purge/supabase_store.ts";
import { assert } from "../helpers/assert.ts";
import {
  generateKeyPair,
  type JWTVerifyGetKey,
  SignJWT,
} from "npm:jose@6.2.18";

Deno.test("Apple revocation exchanges code, verifies signature/subject/audience and revokes refresh token", async () => {
  const keys = await crypto.subtle.generateKey(
    {
      name: "RSASSA-PKCS1-v1_5",
      modulusLength: 2048,
      publicExponent: new Uint8Array([1, 0, 1]),
      hash: "SHA-256",
    },
    true,
    ["sign", "verify"],
  );
  const encode = (bytes: Uint8Array) =>
    btoa(String.fromCharCode(...bytes)).replaceAll("+", "-").replaceAll(
      "/",
      "_",
    ).replaceAll("=", "");
  const part = (v: unknown) =>
    encode(new TextEncoder().encode(JSON.stringify(v)));
  const signing = part({ alg: "RS256", kid: "test" }) + "." +
    part({
      iss: "https://appleid.apple.com",
      aud: "app",
      sub: "owner",
      exp: Math.floor(Date.now() / 1000) + 60,
    });
  const jwt = signing + "." +
    encode(
      new Uint8Array(
        await crypto.subtle.sign(
          "RSASSA-PKCS1-v1_5",
          keys.privateKey,
          new TextEncoder().encode(signing),
        ),
      ),
    );
  const publicKey = await crypto.subtle.exportKey("jwk", keys.publicKey);
  let revoked = false;
  const fetcher = (async (url: string | URL | Request, init?: RequestInit) => {
    if (String(url).endsWith("/token")) {
      return response({ id_token: jwt, refresh_token: "refresh" });
    }
    if (String(url).endsWith("/keys")) {
      return response({ keys: [{ ...publicKey, kid: "test" }] });
    }
    if (String(url).endsWith("/revoke")) {
      const body = new URLSearchParams(String(init?.body));
      assert(
        body.get("token") === "refresh" && body.get("client_id") === "app",
      );
      revoked = true;
      return response({});
    }
    throw new Error("unexpected request");
  }) as typeof fetch;
  const appleEnv = (
    name: string,
  ) => ({
    APPLE_NATIVE_CLIENT_ID: "app",
    APPLE_NATIVE_CLIENT_SECRET: "test-secret",
  }[name]);
  const revoke = await prepareProviderRevocation(
    { provider: "apple", id: "owner" },
    { apple_client: "native", authorization_code: "code" },
    appleEnv,
    fetcher,
  );
  assert(!revoked);
  await revoke();
  assert(revoked);
  let mismatch = false;
  try {
    await prepareProviderRevocation(
      { provider: "apple", id: "other" },
      { apple_client: "native", authorization_code: "code" },
      appleEnv,
      fetcher,
    );
  } catch {
    mismatch = true;
  }
  assert(mismatch);
});
const env = (
  name: string,
) => ({
  SUPABASE_URL: "https://db.test",
  SUPABASE_ANON_KEY: "public",
  SUPABASE_SERVICE_ROLE_KEY: "service",
  GOOGLE_REVOCATION_CLIENT_IDS: "client",
}[name]);
const response = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status });
function req(body: unknown = { proof: {} }, authorized = true) {
  return new Request("https://edge.test", {
    method: "POST",
    headers: authorized ? { Authorization: "Bearer user" } : {},
    body: JSON.stringify(body),
  });
}
Deno.test("account deletion verifies authentication and does not log or return upstream errors", async () => {
  let count = 0;
  const fetcher = (async () => {
    count++;
    return response({ secret: "not exposed" }, 401);
  }) as typeof fetch;
  assert(
    (await handleAccountDeletion(req(undefined, false), env, fetcher))
          .status === 401 && count === 0,
  );
  const result = await handleAccountDeletion(req(), env, fetcher);
  assert(
    result.status === 401 && !(await result.text()).includes("not exposed"),
  );
});
Deno.test("deletion confirms owner proof, schedules, revokes and marks current generation only", async () => {
  const calls: string[] = [];
  const fetcher = (async (url: string | URL | Request, init?: RequestInit) => {
    const path = String(url);
    calls.push(path);
    if (path.endsWith("/auth/v1/user")) {
      return response({
        id: "owner",
        identities: [{
          provider: "google",
          identity_data: { sub: "google-user" },
        }],
      });
    }
    if (path.endsWith("/soolgyul_get_my_deletion_state")) {
      return response({ deletion_state: "active" });
    }
    if (path.includes("tokeninfo")) {
      return response({ sub: "google-user", aud: "client" });
    }
    if (path.endsWith("/soolgyul_request_account_deletion")) {
      // Scheduled by the server for the verified session's own account.
      assert(JSON.parse(String(init?.body)).target_user_id === "owner");
      assert(
        new Headers(init?.headers).get("authorization") === "Bearer service",
      );
      return response({ deletion_state: "scheduled", requested_at: "now" });
    }
    if (path.endsWith("/revoke")) return response({});
    if (path.endsWith("/soolgyul_mark_deletion_provider_revoked")) {
      assert(JSON.parse(String(init?.body)).target_user_id === "owner");
      return response(true);
    }
    if (path.includes("/logout")) return response({});
    throw new Error("unexpected call");
  }) as typeof fetch;
  const result = await handleAccountDeletion(
    req({
      user_id: "attacker",
      proof: { access_token: "temporary" },
    }),
    env,
    fetcher,
  );
  assert(result.status === 200);
  assert(
    calls.findIndex((x) => x.endsWith("/soolgyul_request_account_deletion")) <
      calls.findIndex((x) => x.endsWith("/revoke")),
  );
});
/**
 * A Google account's deletion where [answers] may override any call by its
 * path ending; the paths called are kept.
 */
function googleDeletion(answers: Record<string, () => Response> = {}) {
  const calls: string[] = [];
  const fetcher = (async (url: string | URL | Request) => {
    const path = String(url);
    calls.push(path);
    const own = Object.entries(answers).find(([end]) => path.includes(end));
    if (own) return own[1]();
    if (path.endsWith("/auth/v1/user")) {
      return response({
        id: "owner",
        last_sign_in_at: "signed-in",
        identities: [{
          provider: "google",
          identity_data: { sub: "google-user" },
        }],
      });
    }
    if (path.endsWith("/soolgyul_get_my_deletion_state")) {
      return response({ deletion_state: "active" });
    }
    if (path.includes("tokeninfo")) {
      return response({ sub: "google-user", aud: "client" });
    }
    if (path.endsWith("/soolgyul_request_account_deletion")) {
      return response({
        deletion_state: "scheduled",
        requested_at: "now",
        provider_revoked: false,
      });
    }
    if (path.endsWith("/revoke")) return response({});
    if (path.endsWith("/soolgyul_mark_deletion_provider_revoked")) {
      return response(true);
    }
    if (path.includes("/logout")) return response({});
    throw new Error("unexpected call " + path);
  }) as typeof fetch;
  const run = () =>
    handleAccountDeletion(
      req({
        proof: { access_token: "temporary" },
      }),
      env,
      fetcher,
    );
  return { run, calls };
}
Deno.test("a scheduled deletion answers with its state even when a login could not be unlinked", async () => {
  const cases: Array<[string, Record<string, () => Response>]> = [
    ["revocation refused", { "/revoke": () => response({}, 500) }],
    ["revocation timed out", {
      "/revoke": () => {
        throw new DOMException("signal timed out", "TimeoutError");
      },
    }],
    ["mark refused", {
      "/soolgyul_mark_deletion_provider_revoked": () => response(false),
    }],
    ["mark failed", {
      "/soolgyul_mark_deletion_provider_revoked": () => response({}, 503),
    }],
  ];
  for (const [label, answers] of cases) {
    const { run, calls } = googleDeletion(answers);
    const result = await run();
    assert(result.status === 200, `${label}: ${result.status}`);
    const body = await result.json();
    assert(
      body.deletion_state === "scheduled" && body.provider_revoked === false,
      `${label}: ${JSON.stringify(body)}`,
    );
    // The sessions still end: the account is scheduled.
    assert(calls.some((path) => path.includes("/logout")), label);
  }
  const { run } = googleDeletion();
  assert((await (await run()).json()).provider_revoked === true);
});
Deno.test("a database that is down answers 503, a refusal 409", async () => {
  for (
    const [status, expected, code] of [
      [500, 503, "account_service_unavailable"],
      [503, 503, "account_service_unavailable"],
      [400, 409, "account_action_failed"],
    ] as const
  ) {
    const { run, calls } = googleDeletion({
      "/soolgyul_request_account_deletion": () =>
        new Response("<html>down</html>", { status }),
    });
    const result = await run();
    assert(result.status === expected, `${status}: ${result.status}`);
    assert((await result.json()).error_code === code);
    assert(!calls.some((path) => path.endsWith("/revoke")), "nothing revoked");
  }
});
Deno.test("an Apple id_token that does not decode is an identity mismatch", async () => {
  const appleEnv = (name: string) => ({
    APPLE_NATIVE_CLIENT_ID: "app",
    APPLE_NATIVE_CLIENT_SECRET: "test-secret",
  }[name]);
  for (
    const idToken of [
      "not.a.jwt!",
      "e30.bm90IGpzb24.c2ln",
      "bnVsbA.bnVsbA.c2ln",
      undefined,
    ]
  ) {
    let code = "";
    try {
      await prepareProviderRevocation(
        { provider: "apple", id: "owner" },
        { apple_client: "native", authorization_code: "code" },
        appleEnv,
        (async () =>
          response({ id_token: idToken, refresh_token: "r" })) as typeof fetch,
      );
    } catch (error) {
      code = `${(error as { code?: string }).code}:${
        (error as { status?: number }).status
      }`;
    }
    assert(
      code === "provider_identity_mismatch:403",
      `${idToken}: ${code}`,
    );
  }
});
Deno.test("wrong provider owner/client and missing Apple configuration fail closed", async () => {
  for (
    const info of [{ sub: "other", aud: "client" }, {
      sub: "owner",
      aud: "unrelated-app",
    }]
  ) {
    let failed = false;
    try {
      await prepareProviderRevocation(
        { provider: "google", id: "owner" },
        { access_token: "secret" },
        env,
        (async () => response(info)) as typeof fetch,
      );
    } catch {
      failed = true;
    }
    assert(failed);
  }
  let appleCalled = false, failed = false;
  try {
    await prepareProviderRevocation(
      { provider: "apple", id: "owner" },
      { authorization_code: "code", apple_client: "native" },
      env,
      (async () => {
        appleCalled = true;
        return response({});
      }) as typeof fetch,
    );
  } catch {
    failed = true;
  }
  assert(failed && !appleCalled);
});
Deno.test("retention worker rejects user JWT without touching database", async () => {
  const result = await handleRetentionJob(
    req({}),
    (name) => name === "ACCOUNT_RETENTION_JOB_SECRET" ? "scheduler" : env(name),
    (() => {
      throw new Error("must not fetch");
    }) as typeof fetch,
  );
  assert(result.status === 401);
});
Deno.test("retention worker purges each due account and counts what failed", async () => {
  const deletedAuth: string[] = [];
  const tried: string[] = [];
  const fetcher = (async (url: string | URL | Request, init?: RequestInit) => {
    const path = String(url);
    if (path.includes("/rest/v1/users?select=id&")) {
      // The account waited on longest comes first, so one that keeps
      // failing does not hold the others back.
      assert(path.includes("order=purge_attempted_at.asc.nullsfirst,"));
      return response([{ id: "gone" }, { id: "stuck" }]);
    }
    if (init?.method === "PATCH") {
      assert("purge_attempted_at" in JSON.parse(String(init.body)));
      tried.push(path.split("id=eq.").pop()!);
      return response(null);
    }
    if (path.includes("/auth/v1/admin/users/")) {
      const id = path.split("/").pop()!;
      deletedAuth.push(id);
      return response({}, id === "stuck" ? 500 : 200);
    }
    // The support inbox has nothing due on this run.
    if (path.includes("/rpc/soolgyul_due_support_inquiries")) {
      return response([]);
    }
    if (path.includes("/rpc/soolgyul_stale_inquiry_uploads")) {
      return response([]);
    }
    if (path.endsWith("/rpc/soolgyul_expire_scan_photos")) {
      return Response.json([]);
    }
    if (path.endsWith("/rpc/soolgyul_due_label_read_photos")) {
      return response([]);
    }
    // Both accounts were cleared before; only their Auth users remain.
    return response([{
      account_status: "scheduled_deletion",
      deletion_requested_at: "2026-08-02T00:00:00Z",
      purged_at: "2026-09-02T00:00:00Z",
    }]);
  }) as typeof fetch;
  const result = await handleRetentionJob(
    new Request("https://edge.test", {
      method: "POST",
      headers: { Authorization: "Bearer scheduler" },
    }),
    (name) => name === "ACCOUNT_RETENTION_JOB_SECRET" ? "scheduler" : env(name),
    fetcher,
  );
  assert(result.status === 503);
  assert(
    JSON.stringify(await result.json()) ===
      '{"completed":1,"failed":1,"inquiries":{"closed":0,"failed":0,"stale_uploads":0},"label_reads":{"removed":0,"failed":0},"scan_photos":0}',
  );
  assert(deletedAuth.join() === "gone,stuck");
  assert(tried.join() === "gone,stuck");
});
Deno.test("retention worker removes an old inquiry's photos before closing it, and photos nobody sent", async () => {
  const photo = (inquiry: string, file: string) =>
    "a0000000-0000-4000-8000-000000000001/inquiries/" + inquiry + "/" + file;
  const done = "b0000000-0000-4000-8000-000000000001";
  const stuck = "b0000000-0000-4000-8000-000000000002";
  const left = photo("b0000000-0000-4000-8000-000000000003", "0-c.jpg");
  const steps: string[] = [];
  const fetcher = (async (url: string | URL | Request, init?: RequestInit) => {
    const path = String(url);
    const body = init?.body ? JSON.parse(String(init.body)) : null;
    if (path.includes("/rest/v1/users?select=id&")) return response([]);
    if (path.includes("/rpc/soolgyul_due_support_inquiries")) {
      return response([
        { id: done, attachment_paths: [photo(done, "0-a.jpg")] },
        { id: stuck, attachment_paths: [] },
      ]);
    }
    if (path.includes("/rpc/soolgyul_stale_inquiry_uploads")) {
      return response([left]);
    }
    if (path.endsWith("/rpc/soolgyul_expire_scan_photos")) {
      return Response.json([]);
    }
    if (path.endsWith("/rpc/soolgyul_due_label_read_photos")) {
      return response([]);
    }
    if (path.includes("/storage/v1/object/soolgyul-private")) {
      assert(init?.method === "DELETE");
      steps.push("files:" + body.prefixes.join());
      return response([]);
    }
    if (path.includes("/rpc/soolgyul_close_support_inquiry")) {
      steps.push("close:" + body.target_inquiry_id);
      return response(true, body.target_inquiry_id === stuck ? 500 : 200);
    }
    throw new Error("unexpected call " + path);
  }) as typeof fetch;
  const result = await handleRetentionJob(
    new Request("https://edge.test", {
      method: "POST",
      headers: { Authorization: "Bearer scheduler" },
    }),
    (name) => name === "ACCOUNT_RETENTION_JOB_SECRET" ? "scheduler" : env(name),
    fetcher,
  );
  // One inquiry could not be closed, so the run asks to be looked at.
  assert(result.status === 503);
  assert(
    JSON.stringify(await result.json()) ===
      '{"completed":0,"failed":0,"inquiries":{"closed":1,"failed":1,"stale_uploads":1},"label_reads":{"removed":0,"failed":0},"scan_photos":0}',
  );
  assert(
    steps.join(" ") ===
      "files:" + photo(done, "0-a.jpg") + " close:" + done + " close:" + stuck +
        " files:" + left,
  );
});
Deno.test("inquiry photo deletion refuses a path outside a member's inquiries folder", async () => {
  let called = false, failed = false;
  try {
    await new SupabaseWithdrawalPurgeStore(
      "https://db.test",
      "secret",
      (async () => {
        called = true;
        return response([]);
      }) as typeof fetch,
    ).deleteInquiryUploads(["editorial/cover.jpg"]);
  } catch {
    failed = true;
  }
  assert(failed && !called);
});
Deno.test("private storage deletion traverses folders, paginates, and deletes only exact user prefix", async () => {
  const deleted: string[] = [];
  const fetcher = (async (url: string | URL | Request, init?: RequestInit) => {
    const body = JSON.parse(String(init?.body));
    if (String(url).includes("/object/list/")) {
      // A second pass finds the folder empty.
      if (deleted.length > 0) return response([]);
      if (body.prefix === "u") {
        return response([{ id: null, name: "inquiries" }]);
      }
      if (body.offset === 0) {
        return response(
          Array.from(
            { length: 100 },
            (_, i) => ({ id: String(i), name: i + ".jpg" }),
          ),
        );
      }
      return response([{ id: "last", name: "last.jpg" }]);
    }
    deleted.push(...body.prefixes);
    return response([]);
  }) as typeof fetch;
  await new SupabaseWithdrawalPurgeStore("https://db.test", "secret", fetcher)
    .deletePrivateStorage("u");
  assert(
    deleted.length === 101 &&
      deleted.every((p) => p.startsWith("u/inquiries/")),
  );
});

// The purge worker over a fake store: order, failure stops, and what cannot be purged.
function purgeFixture(failure = "") {
  const calls: string[] = [];
  const account = {
    account_status: "scheduled_deletion",
    deletion_requested_at: "2026-08-02T00:00:00Z",
    purged_at: null as string | null,
  };
  const run = async (name: string) => {
    calls.push(name);
    if (name === failure) throw new Error(name);
  };
  const store: WithdrawalPurgeStore = {
    getAccount: async () => account,
    deletePrivateStorage: () => run("storage"),
    preserveRecordsAndClearAccount: async () => {
      await run("retain");
      account.purged_at = "2026-09-23T00:00:00Z";
      return 2;
    },
    deleteAuthAccount: () => run("auth"),
  };
  return { store, calls, account };
}
const purgeNow = new Date("2026-09-23T00:00:00Z");
Deno.test("withdrawal preserves records before Auth cascade and supports Auth retry", async () => {
  const f = purgeFixture("auth");
  try {
    await finalizeWithdrawnAccount(f.store, "u", purgeNow);
  } catch { /* Auth unavailable */ }
  assert(f.calls.join(",") === "storage,retain,auth");
  f.store.deleteAuthAccount = async () => {
    f.calls.push("retry_auth");
  };
  await finalizeWithdrawnAccount(f.store, "u", purgeNow);
  assert(f.calls.join(",") === "storage,retain,auth,retry_auth");
});
Deno.test("withdrawal failures never proceed to downstream destructive steps", async () => {
  for (
    const [failure, expected] of [["storage", "storage"], [
      "retain",
      "storage,retain",
    ]]
  ) {
    const f = purgeFixture(failure);
    let failed = false;
    try {
      await finalizeWithdrawnAccount(f.store, "u", purgeNow);
    } catch {
      failed = true;
    }
    assert(failed && f.calls.join(",") === expected);
  }
});
Deno.test("active, missing-deadline and not-due accounts cannot be purged", async () => {
  for (
    const change of [{ account_status: "active" }, {
      deletion_requested_at: null,
    }, { deletion_requested_at: "2026-12-02T00:00:00Z" }]
  ) {
    const f = purgeFixture();
    Object.assign(f.account, change);
    let failed = false;
    try {
      await finalizeWithdrawnAccount(f.store, "u", purgeNow);
    } catch {
      failed = true;
    }
    assert(failed && f.calls.length === 0);
  }
});
Deno.test("an account is due seven days after its request, not a day sooner", async () => {
  // purgeNow is 2026-09-23: asked on the 17th it has a day left, on the 16th none.
  const early = purgeFixture();
  early.account.deletion_requested_at = "2026-09-17T00:00:00Z";
  let failed = false;
  try {
    await finalizeWithdrawnAccount(early.store, "u", purgeNow);
  } catch (error) {
    failed = (error as Error).message === "account_purge_not_due";
  }
  assert(failed && early.calls.length === 0);

  const due = purgeFixture();
  due.account.deletion_requested_at = "2026-09-16T00:00:00Z";
  await finalizeWithdrawnAccount(due.store, "u", purgeNow);
  assert(due.calls.join(",") === "storage,retain,auth");
});
Deno.test("already absent account requires no further work", async () => {
  const f = purgeFixture();
  f.store.getAccount = async () => null;
  const result = await finalizeWithdrawnAccount(f.store, "u", purgeNow);
  assert(result.already_absent && f.calls.length === 0);
});
Deno.test("a phone signed out asks with its ended session whether the account is set to be deleted", async () => {
  const { publicKey, privateKey } = await generateKeyPair("ES256");
  const keys = (async () => publicKey) as unknown as JWTVerifyGetKey;
  const now = Math.floor(Date.now() / 1000);
  const token = (claims: Record<string, unknown>, expiredSecondsAgo: number) =>
    new SignJWT({ role: "authenticated", ...claims })
      .setProtectedHeader({ alg: "ES256" })
      .setAudience("authenticated")
      .setSubject("owner")
      .setIssuedAt(now - expiredSecondsAgo - 3600)
      .setExpirationTime(now - expiredSecondsAgo)
      .sign(privateKey);
  const asked: string[] = [];
  let row: unknown = { deletion_requested_at: "2026-12-01T00:00:00Z" };
  const fetcher = (async (url: string | URL | Request, init?: RequestInit) => {
    asked.push(String(url));
    assert(
      (init?.headers as Record<string, string>).Authorization ===
        "Bearer service",
    );
    return response(row === null ? [] : [row]);
  }) as typeof fetch;
  const ask = async (bearer: string) => {
    const result = await handleAccountDeletion(
      new Request("https://edge.test/account-deletion/after-sign-out", {
        method: "POST",
        headers: { Authorization: "Bearer anon" },
        body: JSON.stringify({ access_token: bearer }),
      }),
      env,
      fetcher,
      keys,
    );
    return { status: result.status, body: await result.json() };
  };

  // Expired an hour ago: Auth no longer takes it, but its owner is known.
  let answer = await ask(await token({}, 3600));
  assert(answer.status === 200 && answer.body.deletion_state === "scheduled");
  assert(
    asked[0].endsWith(
      "/rest/v1/users?select=deletion_requested_at,purged_at&id=eq.owner",
    ),
  );

  row = { deletion_requested_at: null };
  answer = await ask(await token({}, 60));
  assert(answer.body.deletion_state === "active");
  row = null;
  answer = await ask(await token({}, 60));
  assert(answer.body.deletion_state === "purged");

  // Past the restore window and a day, a forged signature, or a token that
  // is not a member's session tells nothing.
  const before = asked.length;
  assert((await ask(await token({}, 9 * 24 * 3600))).status === 401);
  assert((await ask(await token({ role: "anon" }, 60))).status === 401);
  const other = await generateKeyPair("ES256");
  const forged = await new SignJWT({ role: "authenticated" })
    .setProtectedHeader({ alg: "ES256" })
    .setAudience("authenticated")
    .setSubject("owner")
    .setExpirationTime(now + 60)
    .sign(other.privateKey);
  assert((await ask(forged)).status === 401);
  assert(asked.length === before, "nothing read for a refused token");
});

Deno.test("the scan worker deletes only expired scans in the private bucket", async () => {
  let path = `scan-photos/menu/${crypto.randomUUID()}.jpg`;
  let deletes = 0;
  const store = new SupabaseWithdrawalPurgeStore(
    "https://example.test",
    "service",
    (url, init) => {
      if (
        String(url).endsWith("/rpc/soolgyul_expire_scan_photos")
      ) return Promise.resolve(Response.json([path]));
      assert(String(url).endsWith("/storage/v1/object/soolgyul-private"));
      assert(init?.method === "DELETE");
      assert(init.body === JSON.stringify({ prefixes: [path] }));
      deletes++;
      return Promise.resolve(Response.json([]));
    },
  );
  assert(await store.expireScanPhotos() === 1);
  path = `label-reads/${crypto.randomUUID()}.jpg`;
  const refused = await store.expireScanPhotos().catch(() => "refused");
  assert(refused === "refused");
  assert(deletes === 1);
});
