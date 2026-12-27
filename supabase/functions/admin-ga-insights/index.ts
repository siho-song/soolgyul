// The GA screen of the admin web's 데이터 page: what Google Analytics counted
// for the app and the web, read with a service account that can only view
// the property. The numbers come as one screen of the same tables the
// database's screens use, saying how each is drawn, so the page draws them
// the same way.
import {
  allowedOrigin,
  answerBeforeWork,
  jsonResponse,
  readJsonBody,
  SoolgyulHttpError,
} from "../_shared/http.ts";
import { errorResponse } from "../_shared/errors.ts";
import {
  boundedFetch,
  callerHeaders,
  postgrestJson,
} from "../_shared/supabase.ts";
import {
  googleAccessToken,
  googleAccountFrom,
} from "../_shared/google_account.ts";

type Environment = (name: string) => string | undefined;

const GA_SCOPE = "https://www.googleapis.com/auth/analytics.readonly";

/** The earliest day the GA Data API reads; "all time" starts here. */
const GA_FIRST_DAY = "2015-08-14";

type Cell = { value: number | null; of: number | null };
type Row = { label: string; cells: Cell[]; note?: string | null };
type Table = {
  key: string;
  title: string;
  note: string | null;
  columns: string[];
  rows: Row[];
  form: "table" | "tiles" | "bars" | "chart";
  period: string | null;
  unit: string | null;
};

type GaRow = {
  dimensionValues?: Array<{ value?: string }>;
  metricValues?: Array<{ value?: string }>;
};
type GaReport = { rows?: GaRow[]; totals?: GaRow[] };

const PLATFORMS: Record<string, string> = {
  web: "웹",
  Android: "Android",
  iOS: "iOS",
};

/** How GA names where a first visit came from when it cannot tell. */
const SOURCES: Record<string, string> = {
  "(direct)": "직접 또는 알 수 없음",
  "(not set)": "알 수 없음",
};

/**
 * The app logs a screen by its route's code name; the admin reads the name
 * a member sees on that screen. The web's own page views carry the page
 * title instead.
 */
const SCREENS: Record<string, string> = {
  onboardingWelcome: "첫 소개",
  onboardingSearch: "첫 기록 · 술 고르기",
  onboardingQuestions: "첫 기록 · 질문",
  onboardingResult: "첫 입맛 카드",
  profileSetup: "프로필 만들기",
  home: "홈 탭",
  preference: "기록 탭",
  explore: "피드 탭",
  profile: "내 정보 탭",
  policy: "설정",
  recordQuestions: "기록 · 질문",
  recordSearch: "기록 · 술 고르기",
  supportInquiry: "문의하기",
  editorialArticle: "매거진 글",
  appLoading: "앱 여는 중",
  appLogin: "로그인",
  tasteFitSearch: "내게 맞는 술 찾기",
  tasteFitDetail: "술 판정 결과",
  savedDrinks: "내 술 저장고",
  savedTerms: "나의 용어 사전",
  historySearch: "기록 검색",
  fitJudgments: "최근 스캔한 술",
  profileEdit: "프로필",
  "술결": "웹 페이지 (술결)",
};

/** The questionnaire's pages, logged as `<route>_<page>`. */
const QUESTION_PAGES: Record<string, string> = {
  revisit: "다시 마실지",
  nose: "향",
  palate: "맛과 질감",
  finish: "여운",
  review: "아쉬운 점",
};

/** A screen as the admin reads it; a name the app no longer logs stays. */
export function screenLabel(name: string): string {
  const [route, page] = name.split("_");
  if (page !== undefined && route in SCREENS && page in QUESTION_PAGES) {
    return `${SCREENS[route].replace(" · 질문", "")} · ${
      QUESTION_PAGES[page]
    } 질문`;
  }
  return SCREENS[name] ?? name;
}

/** The events the page counts, with what each one means. */
const INSTALL_EVENTS: Array<[string, string]> = [
  ["first_open", "앱 처음 실행"],
  ["first_visit", "웹 첫 방문"],
  ["app_remove", "앱 삭제 (Android만)"],
];
const ACTION_EVENTS: Array<[string, string]> = [
  ["sign_up", "가입"],
  ["login", "로그인"],
  ["card_created", "입맛 카드 만듦"],
  ["photo_find_left", "사진으로 찾기를 나감"],
  ["app_link_opened", "웹 결과에서 '앱에서 열기' 누름"],
];

// These are independent event counts. No identity joins across the store.
const CARD_EVENTS: Array<[string, string]> = [
  ["web_card_preview_rejected", "앱 · 웹 카드 미리보기 거절"],
  ["web_card_preview_failed", "앱 · 웹 카드 미리보기 오류"],
  ["web_card_displayed", "앱 · 전체 웹 카드 표시"],
  ["web_card_saved", "앱 · 웹 카드 저장 성공"],
  ["web_card_save_rejected", "앱 · 웹 카드 저장 거절"],
  ["web_card_save_failed", "앱 · 웹 카드 저장 오류"],
];
const ANDROID_HANDOFF: Array<[string, string]> = [
  ["first_open", "안드로이드 · 앱 첫 실행 전체"],
  ["android_referrer_valid", "안드로이드 · 설치 시 카드 정보 인식"],
  ["android_referrer_empty", "안드로이드 · 설치 출처 없음"],
  ["android_referrer_incomplete", "안드로이드 · 카드 정보 불완전"],
  ["android_referrer_invalid", "안드로이드 · 설치 정보 형식 오류"],
  [
    "android_referrer_meta_paid",
    "안드로이드 · 웹 카드 없이 메타 유료 태그 감지",
  ],
  ["android_referrer_other", "안드로이드 · 카드 외 설치 정보"],
  ["android_referrer_skipped", "안드로이드 · 다른 카드가 먼저 도착"],
  ["android_referrer_error", "안드로이드 · 설치 정보 읽기 오류"],
  ...CARD_EVENTS,
  ["sign_up", "안드로이드 · 가입 전체"],
];

const IOS_HANDOFF: Array<[string, string]> = [
  ["web_ios_copy_ok", "웹 · 카드 링크 복사 성공"],
  ["web_ios_copy_failed", "웹 · 카드 링크 복사 실패"],
  ["first_open", "iOS · 앱 첫 실행 전체"],
  ["ios_clip_check_started", "앱 · 클립보드 확인 시작"],
  ["ios_clip_not_fresh", "앱 · 기존 설치로 건너뜀"],
  ["ios_clip_no_url", "앱 · 웹 주소 미감지"],
  ["ios_clip_check_error", "앱 · 주소 감지 오류"],
  ["ios_clip_read_error", "앱 · 읽기 오류"],
  ["ios_clip_empty", "앱 · 읽은 주소 없음"],
  ["ios_clip_unavailable", "앱 · 확인 기능 오류"],
  ["ios_clip_read", "앱 · 주소 읽기 성공"],
  ["ios_clip_link_valid", "링크 · 카드 정보 인식"],
  ["ios_clip_link_no_fragment", "링크 · 카드 정보 누락 (# 뒤)"],
  ["ios_clip_link_invalid", "링크 · 카드 정보 불완전"],
  ["ios_clip_link_other", "링크 · 다른 주소"],
  ["ios_clip_link_skipped", "링크 · 다른 카드가 먼저 도착"],
  ...CARD_EVENTS,
  ["sign_up", "iOS · 가입 전체"],
];

const handoffNames = [
  ...new Set([...IOS_HANDOFF, ...ANDROID_HANDOFF].map(([name]) => name)),
];

export const realtimeRequest = {
  dimensions: [{ name: "platform" }, { name: "eventName" }],
  metrics: [{ name: "eventCount" }],
  dimensionFilter: {
    filter: { fieldName: "eventName", inListFilter: { values: handoffNames } },
  },
};

function handoffCounts(report: GaReport, live: boolean, device: string) {
  const counts = new Map<string, number>();
  for (const row of report.rows ?? []) {
    const name = dimension(row, live ? 1 : 2);
    const platform = dimension(row, 0).toLowerCase();
    if (platform !== (name.startsWith("web_ios_") ? "web" : device)) continue;
    counts.set(name, (counts.get(name) ?? 0) + metric(row, live ? 0 : 1));
  }
  return counts;
}

function daysFrom(body: unknown): number | null {
  const days = body !== null && typeof body === "object"
    ? (body as Record<string, unknown>).days
    : undefined;
  if (days === null || days === 7 || days === 30) return days;
  throw new SoolgyulHttpError(400, "insights_days_invalid");
}

const WEB_STEPS: Array<[string, string]> = [
  ["web_welcome", "첫 화면"],
  ["web_start_tap", "시작하기 클릭"],
  ["web_drink_search", "술 선택 화면"],
  ["web_drink_selected", "첫 질문 진입"],
  ["web_nose", "향"],
  ["web_palate", "맛과 질감"],
  ["web_finish", "여운"],
  ["web_review", "아쉬운 점"],
  ["card_created", "카드 생성"],
  ["save_sheet_open", "앱 안내 열기"],
  ["app_link_opened", "앱 이동 버튼 클릭"],
  ["web_store_tap", "휴대폰 앱 이동 클릭"],
];

// Optional sensory questions are deliberately omitted. The last step
// excludes QR displays and people returning from the store.
const PAID_WEB_STEPS = [
  ["web_welcome", "첫 화면"],
  ["web_drink_selected", "술 선택"],
  ["card_created", "카드 생성"],
  ["save_sheet_open", "앱 안내 열기"],
  ["web_store_tap", "휴대폰 앱 이동 클릭"],
];

function ranges(days: number | null) {
  return [{
    startDate: days === null ? GA_FIRST_DAY : `${days - 1}daysAgo`,
    endDate: "today",
  }];
}

export function paidWebRequest(days: number | null) {
  return {
    dateRanges: ranges(days),
    dimensionFilter: {
      andGroup: {
        expressions: [["platform", "web"], [
          "sessionSourceMedium",
          "meta / paid",
        ]].map(([fieldName, value]) => ({
          filter: { fieldName, stringFilter: { matchType: "EXACT", value } },
        })),
      },
    },
    funnel: {
      steps: PAID_WEB_STEPS.map(([eventName]) => ({
        name: eventName,
        filterExpression: { funnelEventFilter: { eventName } },
      })),
    },
  };
}

function paidWebTable(funnel: GaReport | null, period: string): Table {
  const reached = new Map<string, number>();
  for (const row of funnel?.rows ?? []) {
    const name = dimension(row, 0).replace(/^\d+\.\s*/, "");
    if (row.metricValues?.[0]?.value) reached.set(name, metric(row, 0));
  }
  return {
    key: "paid_web_steps",
    title: "메타 웹 광고 · 단계별 이탈",
    note: funnel
      ? "meta / paid 방문 중 첫 화면부터 순서대로 확인된 사람이에요. 중간 기록이 빠지면 이후 단계도 제외돼요. 휴대폰 클릭은 새 웹 버전부터 세며 QR과 다시 열기는 제외해요. —는 기록이 없어요."
      : "지금은 메타 웹 광고의 단계별 기록을 조회할 수 없어요.",
    columns: ["도달", "직전 단계에서 빠진 인원"],
    rows: PAID_WEB_STEPS.map(([event, label], i) => {
      const current = reached.get(event);
      const previous = i > 0
        ? reached.get(PAID_WEB_STEPS[i - 1][0])
        : undefined;
      return {
        label,
        cells: [
          count(current ?? null),
          previous !== undefined && current !== undefined && previous >= current
            ? count(previous - current, previous)
            : count(null),
        ],
      };
    }),
    form: "table",
    period,
    unit: "명",
  };
}

/** The reports, asked in one call; their order is the order read back. */
export function gaRequests(days: number | null) {
  const dateRanges = ranges(days);
  const events = [...INSTALL_EVENTS, ...ACTION_EVENTS].map(([name]) => name);
  return [
    {
      dateRanges,
      dimensions: [{ name: "platform" }],
      metrics: [{ name: "activeUsers" }, { name: "newUsers" }],
      metricAggregations: ["TOTAL"],
    },
    {
      dateRanges,
      dimensions: [{ name: "eventName" }],
      metrics: [{ name: "totalUsers" }, { name: "eventCount" }],
      dimensionFilter: {
        filter: { fieldName: "eventName", inListFilter: { values: events } },
      },
    },
    {
      dateRanges,
      dimensions: [{ name: "platform" }, { name: "firstUserSource" }],
      metrics: [{ name: "newUsers" }],
      orderBys: [{ metric: { metricName: "newUsers" }, desc: true }],
      limit: 15,
    },
    {
      dateRanges,
      dimensions: [{ name: "unifiedScreenName" }],
      metrics: [{ name: "screenPageViews" }, { name: "activeUsers" }],
      orderBys: [{ metric: { metricName: "screenPageViews" }, desc: true }],
      limit: 15,
    },
    {
      dateRanges,
      dimensions: [{ name: "platform" }, { name: "firstUserSourceMedium" }, {
        name: "eventName",
      }],
      metrics: [{ name: "totalUsers" }, { name: "eventCount" }],
      dimensionFilter: {
        filter: {
          fieldName: "eventName",
          inListFilter: {
            values: [
              ...WEB_STEPS.map(([name]) => name),
              ...handoffNames,
              "record_saved",
            ],
          },
        },
      },
    },
  ];
}

const dimension = (row: GaRow, index: number) =>
  row.dimensionValues?.[index]?.value ?? "";
const metric = (row: GaRow | undefined, index: number) =>
  Number(row?.metricValues?.[index]?.value ?? 0) || 0;
const count = (value: number | null, of: number | null = null): Cell => ({
  value,
  of,
});
const platformLabel = (row: GaRow) =>
  PLATFORMS[dimension(row, 0)] ?? dimension(row, 0);

/** The GA reports as one screen of the 데이터 page. */
export function gaSection(
  reports: GaReport[],
  days: number | null,
  realtime: GaReport | null = null,
  paidWeb: GaReport | null = null,
) {
  const [platforms, events, sources, screens, acquisition] = reports;
  const period = days === null ? "전체 기간" : `최근 ${days}일`;
  const visitors = metric(platforms.totals?.[0], 0);
  const event = new Map(
    (events.rows ?? []).map((row) => [dimension(row, 0), row]),
  );
  const webCounts = new Map<string, number>();
  const appSources = new Map<string, Map<string, number>>();
  for (const row of acquisition.rows ?? []) {
    const platform = dimension(row, 0);
    const source = dimension(row, 1);
    const event = dimension(row, 2);
    if (platform === "web") {
      webCounts.set(event, (webCounts.get(event) ?? 0) + metric(row, 0));
    } else if (["first_open", "sign_up", "record_saved"].includes(event)) {
      const label = platformLabel(row) + " · " +
        (source.startsWith("(direct)") || source === "(not set)" || !source
          ? "미확인"
          : source);
      const counts = appSources.get(label) ?? new Map<string, number>();
      counts.set(event, (counts.get(event) ?? 0) + metric(row, 0));
      appSources.set(label, counts);
    }
  }
  function diagnostic(
    device: string,
    title: string,
    steps: Array<[string, string]>,
  ): Table {
    const liveCounts = realtime && handoffCounts(realtime, true, device);
    const history = handoffCounts(acquisition, false, device);
    return {
      key: device + "_handoff",
      title,
      note:
        "일반 설치를 포함한 단계별 발생 횟수예요. 같은 사람의 전환율로 볼 수 없어요. " +
        (device === "ios"
          ? "읽기 오류만으로 붙여넣기 거부 여부를 알 수 없어요. "
          : "메타 유료 태그는 설치 정보에 meta / paid가 명시된 경우만 세며 메타의 광고 성과와 다를 수 있어요. ") +
        "새 앱 버전부터 수집하며 GA 반영이 늦을 수 있어요." +
        (liveCounts ? "" : " 최근 30분은 조회할 수 없어요."),
      columns: ["최근 30분", period],
      rows: steps.map(([name, label]) => ({
        label,
        cells: [
          count(liveCounts ? liveCounts.get(name) ?? 0 : null),
          count(history.get(name) ?? 0),
        ],
      })),
      form: "table",
      period: null,
      unit: "건",
    };
  }
  const tables: Table[] = [
    {
      key: "visitors",
      title: "방문과 설치",
      note:
        "방문자는 기기·브라우저 하나를 한 명으로 셉니다. 앱 삭제는 Android만 GA에 " +
        "알려 줘요.",
      columns: ["사람"],
      rows: [
        { label: "방문자", cells: [count(visitors)] },
        {
          label: "처음 온 방문자",
          cells: [count(metric(platforms.totals?.[0], 1))],
        },
        ...INSTALL_EVENTS.map(([name, label]) => ({
          label,
          cells: [count(metric(event.get(name), 0))],
        })),
      ],
      form: "tiles",
      period,
      unit: null,
    },
    {
      key: "platforms",
      title: "어떤 기기로 썼나",
      note:
        "한 사람이 웹과 앱을 둘 다 쓰면 양쪽에서 세서, 다 더하면 100%를 넘을 수 " +
        "있어요.",
      columns: ["방문자"],
      rows: (platforms.rows ?? []).map((row) => ({
        label: platformLabel(row),
        cells: [count(metric(row, 0), visitors)],
      })),
      form: "bars",
      period,
      unit: "명",
    },
    {
      key: "actions",
      title: "앱과 웹에서 한 일",
      note: null,
      columns: ["사람", "횟수"],
      rows: ACTION_EVENTS.map(([name, label]) => ({
        label,
        cells: [
          count(metric(event.get(name), 0)),
          count(metric(event.get(name), 1)),
        ],
      })),
      form: "table",
      period,
      unit: null,
    },
    diagnostic("ios", "iPhone 웹 카드 연결 진단", IOS_HANDOFF),
    diagnostic("android", "안드로이드 웹 카드 연결 진단", ANDROID_HANDOFF),
    {
      key: "app_sources",
      title: "앱 첫 유입 경로별 활동",
      note:
        "GA가 기록한 첫 출처와 매체예요. 각 열은 기간 중 해당 행동을 한 사람 수로, 기존 회원도 포함돼요. 미확인에도 광고 유입이 있을 수 있어요.",
      columns: ["첫 실행", "가입", "기록 저장"],
      rows: [...appSources].map(([label, counts]) => ({
        label,
        cells: ["first_open", "sign_up", "record_saved"].map((name) =>
          count(counts.get(name) ?? 0)
        ),
      })),
      form: "table",
      period,
      unit: "명",
    },
    paidWebTable(paidWeb, period),
    {
      key: "web_steps",
      title: "웹에서 어디까지 봤나요?",
      note:
        "단계별 방문자 수예요. 순서와 관계없이 세며 일부 술은 여운 질문이 없어요. 기록이 없는 단계는 —로 표시해요. 앱 이동 버튼 클릭에는 다시 열기와 QR 표시도 포함돼요. 시작하기 클릭과 휴대폰 앱 이동 클릭은 새 웹 버전부터 집계해요.",
      columns: ["방문자"],
      rows: WEB_STEPS.map(([name, label]) => ({
        label,
        cells: [count(webCounts.get(name) ?? null)],
      })),
      form: "table",
      period,
      unit: "명",
    },
    {
      key: "sources",
      title: "처음 들어온 곳",
      note: "처음 온 방문자가 어디서 왔는지예요. 많은 순으로 15곳까지예요.",
      columns: ["처음 온 방문자"],
      rows: (sources.rows ?? []).map((row) => ({
        label: `${platformLabel(row)} · ${
          SOURCES[dimension(row, 1)] ?? dimension(row, 1)
        }`,
        cells: [count(metric(row, 0))],
      })),
      form: "bars",
      period,
      unit: "명",
    },
    {
      key: "screens",
      title: "많이 본 화면",
      note: "많이 본 순으로 15개까지예요.",
      columns: ["조회", "사람"],
      rows: (screens.rows ?? []).map((row) => ({
        label: screenLabel(dimension(row, 0)),
        cells: [count(metric(row, 0)), count(metric(row, 1))],
      })),
      form: "table",
      period,
      unit: null,
    },
  ];
  return {
    key: "ga",
    title: "앱·웹 방문 (GA)",
    note:
      "Google Analytics가 기기·브라우저 단위로 센 숫자예요. 가입하지 않은 방문자도 " +
      "세고, 한 사람이 휴대폰과 웹을 둘 다 쓰면 두 번 세요. 그래서 다른 탭의 회원 수와 " +
      "맞지 않아요.",
    tables,
  };
}

/** A refusal by the database as the answer the admin page gets. */
function refusal(code: string): SoolgyulHttpError {
  if (code === "42501") {
    return new SoolgyulHttpError(403, "admin_role_required");
  }
  if (code === "http_401" || code.startsWith("PGRST3")) {
    return new SoolgyulHttpError(401, "authorization_rejected");
  }
  return new SoolgyulHttpError(503, "ga_insights_unavailable");
}

export async function handleAdminGaInsights(
  request: Request,
  env: Environment = Deno.env.get,
  fetcher: typeof fetch = boundedFetch,
  now: () => Date = () => new Date(),
): Promise<Response> {
  if (request.headers.has("Origin") && allowedOrigin(request) === null) {
    return jsonResponse(request, 403, { error_code: "origin_rejected" });
  }
  const early = answerBeforeWork(request, ["POST"]);
  if (early !== null) return early;
  try {
    const authorization = request.headers.get("Authorization");
    if (!authorization?.startsWith("Bearer ")) {
      throw new SoolgyulHttpError(401, "authorization_required");
    }
    const days = daysFrom(await readJsonBody(request));
    const url = env("SUPABASE_URL") ?? "";
    const anonKey = env("SUPABASE_ANON_KEY") ?? "";
    const account = googleAccountFrom(env("GA_SERVICE_ACCOUNT"));
    const property = env("GA_PROPERTY_ID") ?? "";
    if (!url || !anonKey || account === null || !/^\d+$/.test(property)) {
      throw new SoolgyulHttpError(503, "ga_insights_unavailable");
    }

    // The database says whether the caller is an admin; Google is asked
    // only for one.
    const admin = await postgrestJson<boolean>(
      fetcher,
      `${url}/rest/v1/rpc/soolgyul_admin_has_role`,
      {
        method: "POST",
        headers: callerHeaders(anonKey, authorization),
        body: JSON.stringify({ required_roles: ["admin"] }),
      },
      refusal,
    );
    if (admin !== true) {
      throw new SoolgyulHttpError(403, "admin_role_required");
    }

    let reports: GaReport[];
    let realtime: GaReport | null;
    let paidWeb: GaReport | null;
    try {
      const token = await googleAccessToken(account, GA_SCOPE, fetcher, now());
      const query = async (
        method: string,
        body: unknown,
        version = "v1beta",
      ) => {
        const response = await fetcher(
          `https://analyticsdata.googleapis.com/${version}/properties/${property}:${method}`,
          {
            method: "POST",
            headers: {
              Authorization: `Bearer ${token}`,
              "Content-Type": "application/json",
            },
            body: JSON.stringify(body),
          },
        );
        if (!response.ok) {
          console.error(`ga insights: GA answered ${response.status}`);
          await response.body?.cancel();
          throw new Error("ga_refused");
        }
        return await response.json();
      };
      // A realtime quota failure must not hide the standard reports.
      const [batch, recent, funnel] = await Promise.all([
        query("batchRunReports", { requests: gaRequests(days) }),
        query("runRealtimeReport", realtimeRequest).catch(() => null),
        query("runFunnelReport", paidWebRequest(days), "v1alpha").catch(() =>
          null
        ),
      ]);
      realtime = recent?.metricHeaders?.[0]?.name === "eventCount"
        ? recent
        : null;
      paidWeb =
        funnel?.funnelTable?.metricHeaders?.[0]?.name === "activeUsers" &&
          Array.isArray(funnel.funnelTable.rows)
          ? funnel.funnelTable
          : null;
      reports = batch.reports;
      if (!Array.isArray(reports) || reports.length !== 5) {
        throw new Error("ga_reports_missing");
      }
    } catch {
      throw new SoolgyulHttpError(503, "ga_insights_unavailable");
    }
    return jsonResponse(
      request,
      200,
      gaSection(reports, days, realtime, paidWeb),
    );
  } catch (error) {
    return errorResponse(request, error);
  }
}

if (import.meta.main) {
  Deno.serve((request) => handleAdminGaInsights(request));
}
