/**
 * A visitor's first look at 내게 맞는 술 찾기, on the web and in the app
 * before the login: from the card just made, the visitor picks a price band
 * and is ranked five bottles by how well one record fits them, among the
 * popular bottles in that band of the record's 주종 or of another one. The lists are an editorial pick kept in the database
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

/** Every bottle under 10만원, one band (user, 2026-12-20); a few cost a little under 1만원. */
const UNDER_TEN: Band = { key: "lt10", label: "1~10만원" };

/**
 * The bands each 주종's lists are kept in, cheapest first, and the band
 * the visitor's ranking opens on. The
 * catalog's posted price puts a bottle in a band: the lower end is in it,
 * the upper end is in the next.
 */
export const PRICE_BANDS: Readonly<
  Record<string, { opening: string; bands: readonly Band[] }>
> = {
  wine: {
    opening: "lt10",
    bands: [
      UNDER_TEN,
      { key: "10to30", label: "10~30만원" },
      { key: "30to100", label: "30~100만원" },
      { key: "100plus", label: "100만원 이상" },
    ],
  },
  whisky: {
    opening: "lt10",
    bands: [
      UNDER_TEN,
      { key: "10to30", label: "10~30만원" },
      { key: "30to100", label: "30~100만원" },
      { key: "100plus", label: "100만원 이상" },
    ],
  },
  sake: {
    opening: "lt10",
    bands: [UNDER_TEN, { key: "10plus", label: "10만원 이상" }],
  },
  korean_traditional: {
    opening: "1to3",
    bands: [
      { key: "lt1", label: "1만원 미만" },
      { key: "1to3", label: "1~3만원" },
      // Too few bottles above 5만원 are named often to make lists of their own.
      { key: "3plus", label: "3만원 이상" },
    ],
  },
};

/** How many places are ranked. */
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
    !(fields.band == null || text(fields.band, 20)) ||
    !(fields.kind == null ||
      (typeof fields.kind === "string" &&
        Object.hasOwn(PRICE_BANDS, fields.kind)))
  ) {
    throw new SoolgyulHttpError(400, "visitor_ranking_request_invalid");
  }
  return {
    result_id: fields.result_id,
    anonymous_session_id: fields.anonymous_session_id as string,
    conversion_token: fields.conversion_token as string,
    band: (fields.band as string | null | undefined) ?? null,
    kind: (fields.kind as string | null | undefined) ?? null,
  };
}

/**
 * The bands the visitor may pick for the card's 주종, or for the [kind]
 * asked in its place, and with [band] five
 * bottles of its list (of every list for 상관없어요), so the web always has
 * five places to show (user, 2026-12-20). The card's record's 딱 맞음
 * bottles come first, then the rest by their badge and how close they
 * come; under each badge those judged from the record come before those it
 * can only guess at, and ties keep the list's order. A 주종 without lists
 * has no bands.
 */
export async function visitorBandRanking(
  dependencies: VisitorRankingDependencies,
  request: Pick<GetVisitorBandRankingRequest, "result_id" | "band" | "kind">,
): Promise<VisitorBandRanking> {
  const card = await dependencies.store.cardRecord(request.result_id);
  if (!card) throw new SoolgyulHttpError(404, "result_not_found");
  const kindKey = request.kind ?? card.kind;
  const kind = PRICE_BANDS[kindKey];
  const listed = kind ? await dependencies.store.bandDrinks(kindKey) : [];
  const listedBands = new Set(listed.map((row) => row.band));
  const bands = (kind?.bands ?? []).filter((band) => listedBands.has(band.key));
  const answer: VisitorBandRanking = {
    kind: kindKey,
    bands: bands.length ? [...bands, ANY_BAND] : [],
    opening_band: bands.length
      ? (bands.find((band) => band.key === kind?.opening) ?? bands[0]).key
      : null,
    band: null,
    rows: [],
  };
  if (request.band == null || !kind) return answer;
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
    if (!verdict) return [];
    const star = verdict.badge === "star" &&
      (verdict.shown || verdict.guessed);
    return [{ drink, verdict, place, star, judged: verdict.shown ? 0 : 1 }];
  });
  // 딱 맞음 first; the rest fill the places by their badge and how close
  // they come. Under one badge those judged from the record come before
  // those guessed: a guess is read from another side of the 주종 (a red for
  // a visitor who recorded a white), and how close it comes is counted on
  // less than a judged bottle's.
  return found
    .sort((a, b) =>
      Number(b.star) - Number(a.star) ||
      (a.verdict.badge === b.verdict.badge ? a.judged - b.judged : 0) ||
      a.verdict.rank - b.verdict.rank || a.place - b.place
    )
    .slice(0, VISITOR_RANKING_SIZE)
    .map(({ drink, verdict }) => ({ drink, verdict }));
}
