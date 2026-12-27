import { handleAdminGaInsights } from "../../admin-ga-insights/index.ts";
import { assert, same } from "../helpers/assert.ts";

// The GA screen of the 데이터 page against a pretend database and Google:
// who may read it, what Google is asked, and how its answer is shown.

const keyPair = await crypto.subtle.generateKey(
  {
    name: "RSASSA-PKCS1-v1_5",
    modulusLength: 2048,
    publicExponent: new Uint8Array([1, 0, 1]),
    hash: "SHA-256",
  },
  true,
  ["sign", "verify"],
);
const pkcs8 = new Uint8Array(
  await crypto.subtle.exportKey("pkcs8", keyPair.privateKey),
);
const serviceAccount = JSON.stringify({
  project_id: "soolgyul-test",
  client_email: "reader@soolgyul-test.iam.gserviceaccount.com",
  private_key: `-----BEGIN PRIVATE KEY-----\n${
    btoa(String.fromCharCode(...pkcs8)).replace(/(.{64})/g, "$1\n")
  }\n-----END PRIVATE KEY-----\n`,
});

const env = (overrides: Record<string, string | undefined> = {}) => {
  const values: Record<string, string | undefined> = {
    SUPABASE_URL: "https://project.test",
    SUPABASE_ANON_KEY: "sb_publishable_test",
    GA_SERVICE_ACCOUNT: serviceAccount,
    GA_PROPERTY_ID: "123456",
    ...overrides,
  };
  return (name: string) => values[name];
};

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });

const row = (dimensions: string[], metrics: number[]) => ({
  dimensionValues: dimensions.map((value) => ({ value })),
  metricValues: metrics.map((value) => ({ value: String(value) })),
});

const REPORTS = [
  {
    rows: [row(["web"], [183, 180]), row(["iOS"], [62, 62])],
    totals: [row([], [245, 242])],
  },
  { rows: [row(["first_open"], [93, 95]), row(["sign_up"], [52, 54])] },
  {
    rows: [row(["web", "news.hada.io"], [76]), row(["iOS", "(direct)"], [50])],
  },
  {
    rows: [
      row(["home"], [903, 59]),
      row(["recordQuestions_nose"], [40, 12]),
      row(["술결"], [460, 160]),
      row(["oldScreen"], [3, 1]),
    ],
  },
  {
    rows: [
      row(["web", "meta / paid", "web_welcome"], [14]),
      row(["web", "meta / paid", "card_created"], [8]),
      row(["web", "(direct) / (none)", "card_created"], [2]),
      row(["web", "meta / paid", "save_sheet_open"], [4]),
      row(["Android", "meta / paid", "first_open"], [6, 7]),
      row(["Android", "(direct) / (none)", "android_referrer_valid"], [2, 3]),
      row(["Android", "meta / paid", "web_card_save_failed"], [1, 2]),
      row(["iOS", "meta / paid", "web_card_save_failed"], [1, 4]),
      row(["Android", "meta / paid", "sign_up"], [3]),
      row(["Android", "meta / paid", "card_created"], [2]),
      row(["iOS", "(direct) / (none)", "record_saved"], [2, 3]),
      row(["web", "meta / paid", "web_ios_copy_ok"], [2, 4]),
      row(["web", "other", "web_ios_copy_ok"], [1, 1]),
      row(["iOS", "(direct) / (none)", "ios_clip_link_valid"], [1, 2]),
    ],
  },
];

type Call = { url: string; headers: Headers; body: string };

/** The database and Google; [admin] is what the role check answers. */
function backend(
  admin: () => Response = () => json(200, true),
  ga: () => Response = () => json(200, { reports: REPORTS }),
  realtime: () => Response = () =>
    json(200, {
      metricHeaders: [{ name: "eventCount" }],
      rows: [
        row(["iOS", "first_open"], [4]),
        row(["Android", "first_open"], [20]),
        row(["Android", "web_card_save_failed"], [2]),
        row(["web", "web_ios_copy_ok"], [3]),
        row(["iOS", "ios_clip_link_valid"], [1]),
      ],
    }),
) {
  const calls: Call[] = [];
  const fetcher = ((input: string | URL | Request, init?: RequestInit) => {
    const url = String(input);
    calls.push({
      url,
      headers: new Headers(init?.headers),
      body: String(init?.body ?? ""),
    });
    if (url.endsWith("/rpc/soolgyul_admin_has_role")) {
      return Promise.resolve(admin());
    }
    if (url === "https://oauth2.googleapis.com/token") {
      return Promise.resolve(json(200, { access_token: "google-access" }));
    }
    if (url.endsWith(":runFunnelReport")) {
      return Promise.resolve(json(200, {
        funnelTable: {
          metricHeaders: [{ name: "activeUsers" }],
          rows: [
            row(["3. card_created"], [12]),
            row(["2. web_drink_selected"], [15]),
            row(["1. web_welcome"], [40]),
            row(["4. save_sheet_open"], [6]),
          ],
        },
      }));
    }
    if (url.endsWith(":runRealtimeReport")) return Promise.resolve(realtime());
    if (url.includes("analyticsdata.googleapis.com")) {
      return Promise.resolve(ga());
    }
    return Promise.resolve(json(500, {}));
  }) as typeof fetch;
  const named = (part: string) => calls.filter((c) => c.url.includes(part));
  return { fetcher, calls, named };
}

const ask = (
  body: unknown = { days: 30 },
  origin = "https://admin.soolgyul.com",
) =>
  new Request("https://edge.test/admin-ga-insights", {
    method: "POST",
    headers: {
      Authorization: "Bearer admin-session",
      "Content-Type": "application/json",
      Origin: origin,
    },
    body: JSON.stringify(body),
  });

const lines = (table: {
  rows: Array<{ label: string; cells: Array<{ value: number; of: number }> }>;
}) =>
  table.rows.map((r) =>
    [
      r.label,
      ...r.cells.map((c) => c.of === null ? c.value : `${c.value}/${c.of}`),
    ]
      .join(" ")
  );

Deno.test("an admin gets GA's numbers as one screen of the page", async () => {
  const server = backend();
  const response = await handleAdminGaInsights(ask(), env(), server.fetcher);
  same(response.status, 200);
  const section = await response.json();
  same([section.key, section.title], ["ga", "앱·웹 방문 (GA)"]);
  const tables = Object.fromEntries(
    section.tables.map((t: { key: string }) => [t.key, t]),
  );
  same(
    section.tables.map((t: { form: string; period: string }) =>
      `${t.form} ${t.period}`
    ),
    [
      "tiles 최근 30일",
      "bars 최근 30일",
      "table 최근 30일",
      "table null",
      "table null",
      "table 최근 30일",
      "table 최근 30일",
      "table 최근 30일",
      "bars 최근 30일",
      "table 최근 30일",
    ],
  );
  // An event GA did not see is counted as none.
  same(lines(tables.visitors), [
    "방문자 245",
    "처음 온 방문자 242",
    "앱 처음 실행 93",
    "웹 첫 방문 0",
    "앱 삭제 (Android만) 0",
  ]);
  same(lines(tables.platforms), ["웹 183/245", "iOS 62/245"]);
  same(lines(tables.actions)[0], "가입 52 54");
  same(lines(tables.app_sources), [
    "Android · meta / paid 6 3 0",
    "iOS · 미확인 0 0 2",
  ]);
  const [funnel] = server.named(":runFunnelReport");
  assert(funnel.url.includes("/v1alpha/"));
  const request = JSON.parse(funnel.body);
  same(
    request.dimensionFilter.andGroup.expressions[1].filter.stringFilter.value,
    "meta / paid",
  );
  same(request.funnel.steps.at(-1).name, "web_store_tap");
  same(lines(tables.paid_web_steps), [
    "첫 화면 40 ",
    "술 선택 15 25/40",
    "카드 생성 12 3/15",
    "앱 안내 열기 6 6/12",
    "휴대폰 앱 이동 클릭  ",
  ]);
  same(lines(tables.web_steps).slice(-4), [
    "카드 생성 10",
    "앱 안내 열기 4",
    "앱 이동 버튼 클릭 ",
    "휴대폰 앱 이동 클릭 ",
  ]);
  same(lines(tables.sources), [
    "웹 · news.hada.io 76",
    "iOS · 직접 또는 알 수 없음 50",
  ]);
  // Screens read as the names members see; a name the app no longer logs
  // stays as it came.
  same(lines(tables.screens), [
    "홈 탭 903 59",
    "기록 · 향 질문 40 12",
    "웹 페이지 (술결) 460 160",
    "oldScreen 3 1",
  ]);

  same(tables.ios_handoff.columns, ["최근 30분", "최근 30일"]);
  const diagnostic = lines(tables.ios_handoff);
  assert(diagnostic.includes("웹 · 카드 링크 복사 성공 3 5"));
  assert(diagnostic.includes("웹 · 카드 링크 복사 실패 0 0"));
  assert(diagnostic.includes("iOS · 앱 첫 실행 전체 4 0"));
  assert(diagnostic.includes("링크 · 카드 정보 인식 1 2"));
  assert(diagnostic.includes("앱 · 웹 카드 저장 오류 0 4"));
  const android = lines(tables.android_handoff);
  assert(android.includes("안드로이드 · 앱 첫 실행 전체 20 7"));
  assert(android.includes("안드로이드 · 설치 시 카드 정보 인식 0 3"));
  assert(android.includes("앱 · 웹 카드 저장 오류 2 2"));
  const [live] = server.named(":runRealtimeReport");
  same(live.headers.get("Authorization"), "Bearer google-access");
  const query = JSON.parse(live.body);
  same(query.metrics, [{ name: "eventCount" }]);
  const names = query.dimensionFilter.filter.inListFilter.values;
  assert(names.includes("ios_clip_no_url"));
  assert(names.includes("android_referrer_valid"));
  assert(names.includes("web_card_save_failed"));
  assert(names.includes("ios_clip_link_no_fragment"));
  assert(names.includes("web_ios_copy_failed"));

  // The role is checked with the caller's own session.
  const [role] = server.named("soolgyul_admin_has_role");
  same(role.headers.get("Authorization"), "Bearer admin-session");
  same(JSON.parse(role.body), { required_roles: ["admin"] });

  const [report] = server.named("analyticsdata.googleapis.com");
  same(
    report.url,
    "https://analyticsdata.googleapis.com/v1beta/properties/123456:batchRunReports",
  );
  same(report.headers.get("Authorization"), "Bearer google-access");
  const requests = JSON.parse(report.body).requests;
  same(requests.length, 5);
  same(requests[0].dateRanges, [{ startDate: "29daysAgo", endDate: "today" }]);
});

Deno.test("all time is asked from GA's first day, and the claim asks only to read", async () => {
  const server = backend();
  const response = await handleAdminGaInsights(
    ask({ days: null }),
    env(),
    server.fetcher,
  );
  same((await response.json()).tables[0].period, "전체 기간");
  const [report] = server.named("analyticsdata.googleapis.com");
  same(JSON.parse(report.body).requests[1].dateRanges, [
    { startDate: "2015-08-14", endDate: "today" },
  ]);
  const [asked] = server.named("oauth2.googleapis.com");
  const assertion = new URLSearchParams(asked.body).get("assertion") ?? "";
  const [header, claims, signature] = assertion.split(".");
  const bytes = (part: string) =>
    Uint8Array.from(
      atob(part.replaceAll("-", "+").replaceAll("_", "/")),
      (char) => char.charCodeAt(0),
    );
  assert(
    await crypto.subtle.verify(
      "RSASSA-PKCS1-v1_5",
      keyPair.publicKey,
      bytes(signature),
      new TextEncoder().encode(`${header}.${claims}`),
    ),
    "the claim is signed with the account's key",
  );
  const claim = JSON.parse(new TextDecoder().decode(bytes(claims)));
  same(
    [claim.iss, claim.scope],
    [
      "reader@soolgyul-test.iam.gserviceaccount.com",
      "https://www.googleapis.com/auth/analytics.readonly",
    ],
  );
});

Deno.test("Google is not asked for anyone but an admin", async () => {
  for (
    const [answer, status, error] of [
      [() => json(200, false), 403, "admin_role_required"],
      [
        () => json(401, { code: "PGRST301", message: "x" }),
        401,
        "authorization_rejected",
      ],
      [
        () => json(500, { code: "XX000", message: "x" }),
        503,
        "ga_insights_unavailable",
      ],
    ] as const
  ) {
    const server = backend(answer);
    const response = await handleAdminGaInsights(ask(), env(), server.fetcher);
    same([response.status, await response.json()], [status, {
      error_code: error,
    }]);
    same(server.named("googleapis.com").length, 0, `${error} asks Google`);
  }
});

Deno.test("realtime failure leaves history visible and recent counts unknown", async () => {
  const server = backend(undefined, undefined, () => json(429, {}));
  const response = await handleAdminGaInsights(ask(), env(), server.fetcher);
  same(response.status, 200);
  const table = (await response.json()).tables.find((t: { key: string }) =>
    t.key === "ios_handoff"
  );
  same(
    table.rows[0].cells.map((cell: { value: number | null }) => cell.value),
    [null, 5],
  );
  assert(table.note.includes("조회할 수 없어요"));
});

Deno.test("missing funnel report leaves every other table available", async () => {
  const server = backend();
  const response = await handleAdminGaInsights(
    ask(),
    env(),
    ((input, init) =>
      String(input).endsWith(":runFunnelReport")
        ? Promise.resolve(json(403, {}))
        : server.fetcher(input, init)) as typeof fetch,
  );
  same(response.status, 200);
  const tables = (await response.json()).tables;
  const table = tables.find((t: { key: string }) => t.key === "paid_web_steps");
  same(table.rows[0].cells[0].value, null);
  assert(table.note.includes("조회할 수 없어요"));
});

Deno.test("GA refusing is told as unavailable", async () => {
  for (
    const answer of [
      () => json(403, { error: { status: "PERMISSION_DENIED" } }),
      () => json(200, { reports: REPORTS.slice(0, 2) }),
    ]
  ) {
    const server = backend(undefined, answer);
    const response = await handleAdminGaInsights(ask(), env(), server.fetcher);
    same([response.status, await response.json()], [503, {
      error_code: "ga_insights_unavailable",
    }]);
  }
});

Deno.test("a request that cannot be answered is turned away before any work", async () => {
  const cases: Array<
    [Request, Record<string, string | undefined>, number, string]
  > = [
    [ask({ days: 14 }), {}, 400, "insights_days_invalid"],
    [ask({}), {}, 400, "insights_days_invalid"],
    [ask(), { GA_SERVICE_ACCOUNT: undefined }, 503, "ga_insights_unavailable"],
    [ask(), { GA_SERVICE_ACCOUNT: "{}" }, 503, "ga_insights_unavailable"],
    [ask(), { GA_PROPERTY_ID: "properties/1" }, 503, "ga_insights_unavailable"],
    [
      new Request("https://edge.test/admin-ga-insights", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: "{}",
      }),
      {},
      401,
      "authorization_required",
    ],
    [
      ask({ days: 30 }, "https://elsewhere.example"),
      {},
      403,
      "origin_rejected",
    ],
  ];
  const server = backend();
  for (const [request, overrides, status, error] of cases) {
    const response = await handleAdminGaInsights(
      request,
      env(overrides),
      server.fetcher,
    );
    same([response.status, await response.json()], [status, {
      error_code: error,
    }], error);
  }
  same(server.calls.length, 0, "calls");
});
