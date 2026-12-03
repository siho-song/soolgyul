import { handleAdminArticlePhotos } from "../../admin-article-photos/index.ts";
import { handleAdminInquiryPhotos } from "../../admin-inquiry-photos/index.ts";
import { same } from "../helpers/assert.ts";

// The administrator web's photo functions against a pretend database and
// Storage: the database is asked as the caller, Storage with the service
// key, and a refusal reaches the page by its code.

const ARTICLE = "d0000000-0000-4000-8000-000000000001";
const PHOTO = "e0000000-0000-4000-8000-000000000001";
const INQUIRY = "b0000000-0000-4000-8000-000000000001";
const KEY = `${ARTICLE}/f0000000-0000-4000-8000-000000000001.jpg`;

const env = (name: string) =>
  ({
    SUPABASE_URL: "https://project.test",
    SUPABASE_ANON_KEY: "sb_publishable_test",
    SUPABASE_SERVICE_ROLE_KEY: "sb_secret_test",
  } as Record<string, string>)[name];

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });

type Call = { method: string; url: string; headers: Headers; body: string };

function backend(answer: (call: Call) => Response) {
  const calls: Call[] = [];
  const fetcher = ((input: string | URL | Request, init?: RequestInit) => {
    const call = {
      method: init?.method ?? "GET",
      url: String(input),
      headers: new Headers(init?.headers),
      body: String(init?.body ?? ""),
    };
    calls.push(call);
    return Promise.resolve(answer(call));
  }) as typeof fetch;
  return { fetcher, calls };
}

const ask = (method: string, path: string, body?: unknown) =>
  new Request(`https://edge.test/functions/v1/${path}`, {
    method,
    headers: {
      Authorization: "Bearer admin-session",
      "Content-Type": "application/json",
      Origin: "https://admin.soolgyul.com",
    },
    body: body === undefined ? undefined : JSON.stringify(body),
  });

Deno.test("a new photo gets a signed upload for the key the database gave", async () => {
  const server = backend((call) =>
    call.url.endsWith("/rpc/soolgyul_admin_new_editorial_photo_key")
      ? json(200, KEY)
      : json(200, {
        url: `/object/upload/sign/soolgyul-editorial/${KEY}?token=t`,
      })
  );
  const response = await handleAdminArticlePhotos(
    ask("POST", "admin-article-photos", {
      article_id: ARTICLE,
      format: "jpeg",
    }),
    env,
    server.fetcher,
  );
  same(response.status, 200);
  same(await response.json(), {
    upload_url:
      `/storage/v1/object/upload/sign/soolgyul-editorial/${KEY}?token=t`,
    upload_key: KEY,
  });
  const [key, sign] = server.calls;
  same(key.headers.get("Authorization"), "Bearer admin-session");
  same(JSON.parse(key.body), { p_article_id: ARTICLE, p_format: "jpeg" });
  same(
    sign.url,
    `https://project.test/storage/v1/object/upload/sign/soolgyul-editorial/${KEY}`,
  );
  same(sign.headers.get("Authorization"), "Bearer sb_secret_test");
});

Deno.test("a caller the database refuses gets its code and no upload", async () => {
  const server = backend(() =>
    json(403, { code: "42501", message: "article_not_editable" })
  );
  const response = await handleAdminArticlePhotos(
    ask("POST", "admin-article-photos", { article_id: ARTICLE, format: "png" }),
    env,
    server.fetcher,
  );
  same(response.status, 403);
  same(await response.json(), { error_code: "article_not_editable" });
  same(server.calls.length, 1);
});

Deno.test("a format the bucket does not take is refused before any call", async () => {
  const server = backend(() => json(500, {}));
  const response = await handleAdminArticlePhotos(
    ask("POST", "admin-article-photos", { article_id: ARTICLE, format: "gif" }),
    env,
    server.fetcher,
  );
  same(response.status, 400);
  same(await response.json(), { error_code: "photo_format_invalid" });
  same(server.calls.length, 0);
});

Deno.test("a deleted photo's file is removed; a shipped photo has none", async () => {
  for (const [key, removals] of [[KEY, 1], [null, 0]] as const) {
    const server = backend((call) =>
      call.url.includes("/rpc/") ? json(200, key) : json(200, [])
    );
    const response = await handleAdminArticlePhotos(
      ask("DELETE", `admin-article-photos?photo_id=${PHOTO}`),
      env,
      server.fetcher,
    );
    same(response.status, 204);
    same(JSON.parse(server.calls[0].body), { p_photo_id: PHOTO });
    const removed = server.calls.filter((call) => call.method === "DELETE");
    same(removed.length, removals);
    if (removals) {
      same(
        removed[0].url,
        "https://project.test/storage/v1/object/soolgyul-editorial",
      );
      same(JSON.parse(removed[0].body), { prefixes: [KEY] });
    }
  }
});

Deno.test("an upload never added is removed once the database frees it", async () => {
  for (const [key, removals] of [[KEY, 1], [null, 0]] as const) {
    const server = backend((call) =>
      call.url.includes("/rpc/") ? json(200, key) : json(200, [])
    );
    const response = await handleAdminArticlePhotos(
      ask(
        "DELETE",
        `admin-article-photos/upload?upload_key=${encodeURIComponent(KEY)}`,
      ),
      env,
      server.fetcher,
    );
    same(response.status, 204);
    same(
      server.calls[0].url,
      "https://project.test/rest/v1/rpc/soolgyul_admin_discard_editorial_photo_upload",
    );
    same(server.calls[0].headers.get("Authorization"), "Bearer admin-session");
    same(JSON.parse(server.calls[0].body), { p_upload_key: KEY });
    const removed = server.calls.filter((call) => call.method === "DELETE");
    same(removed.length, removals);
    if (removals) same(JSON.parse(removed[0].body), { prefixes: [KEY] });
  }
});

Deno.test("a file that will not go leaves the photo deleted", async () => {
  const server = backend((call) =>
    call.url.includes("/rpc/") ? json(200, KEY) : json(500, {})
  );
  const response = await handleAdminArticlePhotos(
    ask("DELETE", `admin-article-photos?photo_id=${PHOTO}`),
    env,
    server.fetcher,
  );
  same(response.status, 204);
});

Deno.test("an inquiry's photos are signed for ten minutes, a missing one left out", async () => {
  const server = backend((call) =>
    call.url.includes("/rpc/")
      ? json(200, ["m/inquiries/i/0-a.jpg", "m/inquiries/i/1-b.jpg"])
      : json(200, [
        {
          path: "m/inquiries/i/0-a.jpg",
          signedURL:
            "/object/sign/soolgyul-private/m/inquiries/i/0-a.jpg?token=t",
          error: null,
        },
        {
          path: "m/inquiries/i/1-b.jpg",
          signedURL: null,
          error:
            "Either the object does not exist or you do not have access to it",
        },
      ])
  );
  const response = await handleAdminInquiryPhotos(
    ask("POST", "admin-inquiry-photos", { inquiry_id: INQUIRY }),
    env,
    server.fetcher,
  );
  same(response.status, 200);
  same(await response.json(), {
    urls: [
      "/storage/v1/object/sign/soolgyul-private/m/inquiries/i/0-a.jpg?token=t",
    ],
  });
  const [keys, sign] = server.calls;
  same(keys.headers.get("Authorization"), "Bearer admin-session");
  same(JSON.parse(keys.body), { p_inquiry_id: INQUIRY });
  same(
    sign.url,
    "https://project.test/storage/v1/object/sign/soolgyul-private",
  );
  same(JSON.parse(sign.body).expiresIn, 600);
});

Deno.test("an editor opens no inquiry photo", async () => {
  const server = backend(() =>
    json(403, { code: "42501", message: "admin_role_required" })
  );
  const response = await handleAdminInquiryPhotos(
    ask("POST", "admin-inquiry-photos", { inquiry_id: INQUIRY }),
    env,
    server.fetcher,
  );
  same(response.status, 403);
  same(await response.json(), { error_code: "admin_role_required" });
  same(server.calls.length, 1);
});

Deno.test("the photo functions want a session and the console's origin", async () => {
  const server = backend(() => json(500, {}));
  const unsigned = await handleAdminInquiryPhotos(
    new Request("https://edge.test/functions/v1/admin-inquiry-photos", {
      method: "POST",
      body: JSON.stringify({ inquiry_id: INQUIRY }),
    }),
    env,
    server.fetcher,
  );
  same(unsigned.status, 401);
  const foreign = await handleAdminArticlePhotos(
    new Request("https://edge.test/functions/v1/admin-article-photos", {
      method: "POST",
      headers: { Origin: "https://evil.test", Authorization: "Bearer x" },
    }),
    env,
    server.fetcher,
  );
  same(foreign.status, 403);
  const wrongMethod = await handleAdminArticlePhotos(
    ask("GET", "admin-article-photos"),
    env,
    server.fetcher,
  );
  same(wrongMethod.status, 405);
  same(server.calls.length, 0);
});
