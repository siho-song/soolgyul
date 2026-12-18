// The notice to one member: sent to each phone they turned notifications on
// for, a gone phone forgotten, a failure never thrown.
import { same as equal } from "../helpers/assert.ts";
import { memberNotifier } from "../../_shared/push/notify.ts";

const KEY = await crypto.subtle.generateKey(
  {
    name: "RSASSA-PKCS1-v1_5",
    modulusLength: 2048,
    publicExponent: new Uint8Array([1, 0, 1]),
    hash: "SHA-256",
  },
  true,
  ["sign"],
);
const PEM = btoa(
  String.fromCharCode(
    ...new Uint8Array(await crypto.subtle.exportKey("pkcs8", KEY.privateKey)),
  ),
);
const ACCOUNT = JSON.stringify({
  project_id: "p",
  client_email: "a@p.test",
  private_key: `-----BEGIN PRIVATE KEY-----\n${PEM}\n-----END PRIVATE KEY-----`,
});

Deno.test("member notice: every phone is sent to, and a gone phone is forgotten", async () => {
  const sent: Array<{ token: string; message: Record<string, unknown> }> = [];
  const rested: string[] = [];
  const fetcher = ((url: string, init?: RequestInit) => {
    if (url.includes("oauth2")) {
      return Promise.resolve(Response.json({ access_token: "at" }));
    }
    const message = JSON.parse(String(init?.body)).message;
    sent.push({ token: message.token, message });
    return Promise.resolve(
      new Response("{}", { status: message.token === "gone" ? 404 : 200 }),
    );
  }) as unknown as typeof fetch;
  const notify = memberNotifier(
    // deno-lint-ignore no-explicit-any
    ((path: string, init?: RequestInit) => {
      rested.push(`${init?.method ?? "GET"} ${path}`);
      return Promise.resolve([{ token: "ok" }, { token: "gone" }]);
      // deno-lint-ignore no-explicit-any
    }) as any,
    (name) => name === "FIREBASE_SERVICE_ACCOUNT" ? ACCOUNT : undefined,
    fetcher,
  );
  await notify("u1", { title: "술결", body: "b", data: { open: "x" } });
  equal(sent.map((one) => one.token), ["ok", "gone"]);
  equal(sent[0].message.data, { open: "x" });
  equal(sent[0].message.notification, { title: "술결", body: "b" });
  equal(rested, [
    "GET user_push_devices?user_id=eq.u1&select=token",
    "DELETE user_push_devices?token=eq.gone",
  ]);
});

Deno.test("member notice: without the Firebase account, or when the database fails, nothing throws", async () => {
  // deno-lint-ignore no-explicit-any
  const failing = (() => Promise.reject(new Error("down"))) as any;
  await memberNotifier(failing, () => undefined)("u1", {
    title: "t",
    body: "b",
  });
  await memberNotifier(failing, () => ACCOUNT)("u1", { title: "t", body: "b" });
});
