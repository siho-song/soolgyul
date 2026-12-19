/**
 * The web visitor's first look at 내게 맞는 술 찾기: under the card just
 * made, the visitor picks a price band and is ranked up to five bottles
 * that one record fits (딱 맞음), among the popular bottles of the record's
 * 주종 in that band. The lists are an editorial pick kept in the database
 * (price_band_drinks); the bands and their words are here.
 *
 * A visitor has no account: the function checks the card's conversion
 * ticket before asking here, and the card names the one record judged by.
 */
import {
  callRpc,
  type ServiceRest,
  serviceRest,
} from "../database/service_rest.ts";
import { boundedFetch } from "../supabase.ts";
import { SoolgyulHttpError } from "../http.ts";
import { UUID_PATTERN } from "../contract.ts";
import { loadRecordReadingsById } from "../record_reading/load_record_readings.ts";
import { fitJudgeForVisitor } from "./service.ts";
import type { RecordForFit } from "./preferences_from_records.ts";
import type { TasteFitRepository } from "./repository.ts";
import type {
  Drink,
  FitListRow,
  GetVisitorBandRankingRequest,
  VisitorBandRanking,
} from "../contract/api.g.ts";

type Band = { key: string; label: string };

/** The band that takes every list of the 주종. */
export const ANY_BAND: Band = { key: "any", label: "상관없어요" };

/**
 * The bands each 주종's lists are kept in, cheapest first, the 주종's name
 * in the heading, and the band the visitor's ranking opens on. The
 * catalog's posted price puts a bottle in a band: the lower end is in it,
 * the upper end is in the next.
 */
export const PRICE_BANDS: Readonly<
  Record<string, { name: string; opening: string; bands: readonly Band[] }>
> = {
  wine: {
    name: "와인",
    opening: "5to10",
    bands: [
      { key: "lt3", label: "3만원 미만" },
      { key: "3to5", label: "3~5만원" },
      { key: "5to10", label: "5~10만원" },
      { key: "10to30", label: "10~30만원" },
      { key: "30to100", label: "30~100만원" },
      { key: "100plus", label: "100만원 이상" },
    ],
  },
  whisky: {
    name: "위스키",
    opening: "5to10",
    bands: [
      { key: "lt5", label: "5만원 미만" },
      { key: "5to10", label: "5~10만원" },
      { key: "10to30", label: "10~30만원" },
      { key: "30to100", label: "30~100만원" },
      { key: "100plus", label: "100만원 이상" },
    ],
  },
  sake: {
    name: "사케",
    opening: "5to10",
    bands: [
      { key: "lt3", label: "3만원 미만" },
      { key: "3to5", label: "3~5만원" },
      { key: "5to10", label: "5~10만원" },
      { key: "10plus", label: "10만원 이상" },
    ],
  },
  korean_traditional: {
    name: "전통주",
    opening: "1to3",
    bands: [
      { key: "lt1", label: "1만원 미만" },
      { key: "1to3", label: "1~3만원" },
      // Too few bottles above 5만원 are named often to make lists of their own.
      { key: "3plus", label: "3만원 이상" },
    ],
  },
};

/** How many places the web ranks; the web hides the first two, which the app shows. */
export const VISITOR_RANKING_SIZE = 5;

/** One bottle of a band's list, as the database gives it in the list's order. */
export type BandDrink = { band: string; drink: Drink };

export interface VisitorRankingStore {
  /**
   * The record behind the card [resultId], read as the fit reads records,
   * and the 주종 of its drink; null when the card has no record that reads.
   */
  cardRecord(
    resultId: string,
  ): Promise<{ kind: string; record: RecordForFit } | null>;
  /** Every published bottle of the 주종's lists, with its band, in list order. */
  bandDrinks(kind: string): Promise<BandDrink[]>;
}

export class SupabaseVisitorRankingStore implements VisitorRankingStore {
  private readonly rest: ServiceRest;

  constructor(
    supabaseUrl: string,
    serviceRoleKey: string,
    fetchImpl: typeof fetch = boundedFetch,
  ) {
    this.rest = serviceRest(supabaseUrl, serviceRoleKey, fetchImpl);
  }

  async cardRecord(resultId: string) {
    const cards = await this.rest<{ drink_record_id?: unknown }[]>(
      `taste_cards?id=eq.${encodeURIComponent(resultId)}` +
        "&select=drink_record_id&limit=1",
    );
    const recordId = cards[0]?.drink_record_id;
    if (typeof recordId !== "string") return null;
    const [loaded] = await loadRecordReadingsById(this.rest, [recordId]);
    const kind = loaded?.reading?.bottle.category;
    return loaded?.reading && kind ? { kind, record: loaded.reading } : null;
  }

  async bandDrinks(kind: string): Promise<BandDrink[]> {
    return await callRpc<BandDrink[] | null>(
      this.rest,
      "soolgyul_get_price_band_drinks",
      { p_kind: kind },
    ) ?? [];
  }
}

export type VisitorRankingDependencies = {
  store: VisitorRankingStore;
  fit: TasteFitRepository;
};

/** The request's fields, refused when one is not what the contract says. */
export function visitorRequestFrom(
  body: unknown,
): GetVisitorBandRankingRequest {
  const fields = (body && typeof body === "object" ? body : {}) as Partial<
    Record<keyof GetVisitorBandRankingRequest, unknown>
  >;
  const text = (value: unknown, max: number) =>
    typeof value === "string" && value.trim() !== "" && value.length <= max;
  if (
    typeof fields.result_id !== "string" ||
    !UUID_PATTERN.test(fields.result_id) ||
    !text(fields.anonymous_session_id, 512) ||
    !text(fields.conversion_token, 4096) ||
    !(fields.band == null || text(fields.band, 20))
  ) {
    throw new SoolgyulHttpError(400, "visitor_ranking_request_invalid");
  }
  return {
    result_id: fields.result_id,
    anonymous_session_id: fields.anonymous_session_id as string,
    conversion_token: fields.conversion_token as string,
    band: (fields.band as string | null | undefined) ?? null,
  };
}

/**
 * The bands the visitor may pick for the card's 주종, and with [band] up to
 * five bottles of its list (of every list for 상관없어요) that the card's
 * record fits (딱 맞음; a 무난함 or anything below is left out): those
 * judged from it first, then those it can only guess at, each by how close
 * it comes, then by the list's order. A 주종 without lists has no bands.
 */
export async function visitorBandRanking(
  dependencies: VisitorRankingDependencies,
  request: Pick<GetVisitorBandRankingRequest, "result_id" | "band">,
): Promise<VisitorBandRanking> {
  const card = await dependencies.store.cardRecord(request.result_id);
  if (!card) throw new SoolgyulHttpError(404, "result_not_found");
  const kind = PRICE_BANDS[card.kind];
  const listed = kind ? await dependencies.store.bandDrinks(card.kind) : [];
  const listedBands = new Set(listed.map((row) => row.band));
  const bands = (kind?.bands ?? []).filter((band) => listedBands.has(band.key));
  const answer: VisitorBandRanking = {
    kind: card.kind,
    bands: bands.length ? [...bands, ANY_BAND] : [],
    opening_band: bands.length
      ? (bands.find((band) => band.key === kind?.opening) ?? bands[0]).key
      : null,
    band: null,
    heading: null,
    rows: [],
  };
  if (request.band === null || !kind) return answer;
  const band = request.band === ANY_BAND.key
    ? ANY_BAND
    : bands.find((each) => each.key === request.band);
  if (!band) throw new SoolgyulHttpError(400, "band_invalid");
  const drinks = band === ANY_BAND
    ? interleaved(bands, listed)
    : listed.filter((row) => row.band === band.key).map((row) => row.drink);
  return {
    ...answer,
    band: band.key,
    heading: band === ANY_BAND
      ? `인기 ${kind.name} 중 내 입맛 순위예요`
      : `${band.label} 인기 ${kind.name} 중 내 입맛 순위예요`,
    rows: await topRows(
      fitJudgeForVisitor(dependencies.fit, [card.record]),
      drinks,
    ),
  };
}

/** Every list's bottles taken in turn, so no band crowds out the others where ranks tie. */
function interleaved(
  bands: readonly Band[],
  listed: readonly BandDrink[],
): Drink[] {
  const lists = bands.map((band) =>
    listed.filter((row) => row.band === band.key).map((row) => row.drink)
  );
  const longest = Math.max(0, ...lists.map((list) => list.length));
  const seen = new Set<string>();
  const drinks: Drink[] = [];
  for (let place = 0; place < longest; place++) {
    for (const list of lists) {
      const drink = list[place];
      if (drink && !seen.has(drink.id)) {
        seen.add(drink.id);
        drinks.push(drink);
      }
    }
  }
  return drinks;
}

async function topRows(
  judge: ReturnType<typeof fitJudgeForVisitor>,
  drinks: readonly Drink[],
): Promise<FitListRow[]> {
  if (!drinks.length) return [];
  const answer = await judge(drinks.map((drink) => drink.id));
  const verdicts = new Map(
    answer.verdicts.map((verdict) => [verdict.drink_id, verdict]),
  );
  const found = drinks.flatMap((drink, place) => {
    const verdict = verdicts.get(drink.id);
    return verdict && (verdict.shown || verdict.guessed) &&
        verdict.badge === "star"
      ? [{ drink, verdict, place, judged: verdict.shown ? 0 : 1 }]
      : [];
  });
  return found
    .sort((a, b) =>
      a.judged - b.judged || a.verdict.rank - b.verdict.rank ||
      a.place - b.place
    )
    .slice(0, VISITOR_RANKING_SIZE)
    .map(({ drink, verdict }) => ({ drink, verdict }));
}
