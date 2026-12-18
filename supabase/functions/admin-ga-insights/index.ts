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

function daysFrom(body: unknown): number | null {
  const days = body !== null && typeof body === "object"
    ? (body as Record<string, unknown>).days
    : undefined;
  if (days === null || days === 7 || days === 30) return days;
  throw new SoolgyulHttpError(400, "insights_days_invalid");
}

/** The four reports, asked in one call; their order is the order read back. */
export function gaRequests(days: number | null) {
  const dateRanges = [{
    startDate: days === null ? GA_FIRST_DAY : `${days - 1}daysAgo`,
    endDate: "today",
  }];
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
  ];
}

const dimension = (row: GaRow, index: number) =>
  row.dimensionValues?.[index]?.value ?? "";
const metric = (row: GaRow | undefined, index: number) =>
  Number(row?.metricValues?.[index]?.value ?? 0) || 0;
const count = (value: number, of: number | null = null): Cell => ({
  value,
  of,
});
const platformLabel = (row: GaRow) =>
  PLATFORMS[dimension(row, 0)] ?? dimension(row, 0);

/** The GA reports as one screen of the 데이터 page. */
export function gaSection(reports: GaReport[], days: number | null) {
  const [platforms, events, sources, screens] = reports;
  const period = days === null ? "전체 기간" : `최근 ${days}일`;
  const visitors = metric(platforms.totals?.[0], 0);
  const event = new Map(
    (events.rows ?? []).map((row) => [dimension(row, 0), row]),
  );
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
    try {
      const token = await googleAccessToken(account, GA_SCOPE, fetcher, now());
      const response = await fetcher(
        `https://analyticsdata.googleapis.com/v1beta/properties/${property}:batchRunReports`,
        {
          method: "POST",
          headers: {
            Authorization: `Bearer ${token}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({ requests: gaRequests(days) }),
        },
      );
      if (!response.ok) {
        console.error(`ga insights: GA answered ${response.status}`);
        await response.body?.cancel();
        throw new Error("ga_refused");
      }
      reports = (await response.json()).reports;
      if (!Array.isArray(reports) || reports.length !== 4) {
        throw new Error("ga_reports_missing");
      }
    } catch {
      throw new SoolgyulHttpError(503, "ga_insights_unavailable");
    }
    return jsonResponse(request, 200, gaSection(reports, days));
  } catch (error) {
    return errorResponse(request, error);
  }
}

if (import.meta.main) {
  Deno.serve((request) => handleAdminGaInsights(request));
}
