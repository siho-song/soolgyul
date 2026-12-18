// The GA screen of the admin web's 데이터 page: what Google Analytics counted
// for the app and the web, read with a service account that can only view
// the property. The numbers come as one screen of the same tables the
// database's screens use, so the page draws them the same way.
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
type Row = { label: string; cells: Cell[] };
type Table = {
  key: string;
  title: string;
  note: string | null;
  columns: string[];
  rows: Row[];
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

/** The events the page counts, by table, with what each one means. */
const INSTALL_EVENTS: Array<[string, string]> = [
  ["first_open", "앱 처음 실행"],
  ["first_visit", "웹 첫 방문"],
  ["app_remove", "앱 삭제 (Android만)"],
];
const ACTION_EVENTS: Array<[string, string]> = [
  ["sign_up", "가입"],
  ["login", "로그인"],
  ["card_created", "입맛 카드 생성"],
  ["photo_find_left", "사진으로 찾기를 나감"],
  ["app_link_opened", "웹 결과에서 앱 열기 누름"],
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

function eventTable(
  key: string,
  title: string,
  note: string | null,
  events: Array<[string, string]>,
  report: GaReport,
): Table {
  const byName = new Map(
    (report.rows ?? []).map((row) => [dimension(row, 0), row]),
  );
  return {
    key,
    title,
    note,
    columns: ["사람", "횟수"],
    rows: events.map(([name, label]) => {
      const row = byName.get(name);
      return { label, cells: [count(metric(row, 0)), count(metric(row, 1))] };
    }),
  };
}

/** The GA reports as one screen of the 데이터 page. */
export function gaSection(reports: GaReport[]) {
  const [platforms, events, sources, screens] = reports;
  const totalUsers = metric(platforms.totals?.[0], 0);
  return {
    key: "ga",
    title: "GA 기준",
    note:
      "Google Analytics가 기기와 브라우저 단위로 센 숫자예요. 앱이 회원을 " +
      "알려 주지 않아서 위 화면들의 회원 숫자와 맞지 않아요.",
    tables: [
      {
        key: "platforms",
        title: "플랫폼별 사용자",
        note: "한 사람이 웹과 앱을 둘 다 쓰면 양쪽에서 한 번씩 세요.",
        columns: ["사용자", "신규"],
        rows: [
          {
            label: "전체",
            cells: [count(totalUsers), count(metric(platforms.totals?.[0], 1))],
          },
          ...(platforms.rows ?? []).map((row) => ({
            label: PLATFORMS[dimension(row, 0)] ?? dimension(row, 0),
            cells: [count(metric(row, 0), totalUsers), count(metric(row, 1))],
          })),
        ],
      },
      eventTable(
        "installs",
        "설치와 삭제",
        "앱 삭제는 Android만 GA에 알려 줘요.",
        INSTALL_EVENTS,
        events,
      ),
      eventTable("actions", "앱과 웹에서 한 일", null, ACTION_EVENTS, events),
      {
        key: "sources",
        title: "처음 들어온 곳",
        note:
          "(direct)는 주소를 직접 열었거나 어디서 왔는지 모르는 경우예요. " +
          "많은 순으로 15곳까지 보여요.",
        columns: ["신규"],
        rows: (sources.rows ?? []).map((row) => ({
          label: `${PLATFORMS[dimension(row, 0)] ?? dimension(row, 0)} · ${
            dimension(row, 1)
          }`,
          cells: [count(metric(row, 0))],
        })),
      },
      {
        key: "screens",
        title: "많이 본 화면",
        note:
          "앱은 화면의 코드 이름, 웹은 페이지 제목으로 나와요. 많은 순으로 " +
          "15개까지 보여요.",
        columns: ["조회", "사람"],
        rows: (screens.rows ?? []).map((row) => ({
          label: dimension(row, 0),
          cells: [count(metric(row, 0)), count(metric(row, 1))],
        })),
      },
    ],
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
    return jsonResponse(request, 200, gaSection(reports));
  } catch (error) {
    return errorResponse(request, error);
  }
}

if (import.meta.main) {
  Deno.serve((request) => handleAdminGaInsights(request));
}
