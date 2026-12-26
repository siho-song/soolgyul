import {
  answerBeforeWork,
  jsonResponse,
  readJsonBody,
  SoolgyulHttpError,
} from "../_shared/http.ts";
import { errorResponse } from "../_shared/errors.ts";
import { UUID_PATTERN } from "../_shared/contract.ts";
import {
  requireSignedIn,
  resolveCaller,
  type TasteCardAuthContext,
} from "../_shared/auth.ts";
import { serviceRest } from "../_shared/database/service_rest.ts";
import {
  SupabaseVisitorSearchStore,
  visitorSearch,
  type VisitorSearchStore,
} from "../_shared/taste_fit/visitor_search.ts";
import { serviceRoleEnv } from "../_shared/supabase.ts";
import {
  SupabaseTasteFitRepository,
  type TasteFitRepository,
} from "../_shared/taste_fit/repository.ts";
import {
  fitJudgeForUser,
  TASTE_FIT_MAX_PRODUCTS,
} from "../_shared/taste_fit/service.ts";
import {
  DRINK_KINDS,
  type FitRowsCatalog,
  lineupWithFit,
  savedWithFit,
  searchWithFit,
  suggestedWithFit,
  SupabaseFitRowsCatalog,
} from "../_shared/taste_fit/rows.ts";
import {
  favoriteRecordChoices,
  type FavoritesStore,
  myFavoriteDrinks,
  setFavoriteRecord,
  SupabaseFavoritesStore,
} from "../_shared/taste_fit/favorites.ts";
import {
  myTaste,
  type MyTasteStore,
  SupabaseMyTasteStore,
} from "../_shared/taste_fit/my_taste/service.ts";
import {
  SupabaseVisitorRankingStore,
  visitorBandRanking,
  type VisitorRankingStore,
  visitorRequestFrom,
} from "../_shared/taste_fit/visitor_ranking.ts";
import {
  assertVisitorTicket,
  type ConversionTokenSigner,
  conversionTokenSignerFromEnv,
} from "../_shared/taste_card/service/conversion_token.ts";
import { serveWithLiveDictionary } from "../_shared/record_reading/dictionary/help_live.ts";
import type {
  GetHomeLineupWithFitRequest,
  JudgeTasteFitRequest,
  SearchDrinksWithFitRequest,
} from "../_shared/contract/api.g.ts";

/** The contract's limit on the words searched. */
const MAX_QUERY_LENGTH = 200;

function drinkIdsFrom(body: unknown): string[] {
  const ids = body && typeof body === "object"
    ? (body as Partial<JudgeTasteFitRequest>).drink_ids
    : undefined;
  if (
    !Array.isArray(ids) || ids.length === 0 ||
    ids.length > TASTE_FIT_MAX_PRODUCTS ||
    !ids.every((id) => typeof id === "string" && UUID_PATTERN.test(id))
  ) {
    throw new SoolgyulHttpError(400, "drink_ids_invalid");
  }
  return [...new Set(ids)];
}

function repositoryFromEnv(): TasteFitRepository {
  const { url, key } = serviceRoleEnv();
  return new SupabaseTasteFitRepository(url, key);
}

function catalogFromEnv(): FitRowsCatalog {
  const { url, key } = serviceRoleEnv();
  return new SupabaseFitRowsCatalog(url, key);
}

function favoritesFromEnv(): FavoritesStore {
  const { url, key } = serviceRoleEnv();
  return new SupabaseFavoritesStore(url, key);
}

function tasteFromEnv(): MyTasteStore {
  const { url, key } = serviceRoleEnv();
  return new SupabaseMyTasteStore(url, key);
}

function offsetOf(value: unknown): number {
  const offset = typeof value === "string" ? Number(value) : value;
  return typeof offset === "number" && Number.isInteger(offset) && offset > 0
    ? offset
    : 0;
}

function searchFrom(
  body: unknown,
): { query: string; offset: number; kind: string | null } {
  const fields = (body && typeof body === "object" ? body : {}) as Partial<
    Record<keyof SearchDrinksWithFitRequest, unknown>
  >;
  if (
    typeof fields.query !== "string" ||
    fields.query.length > MAX_QUERY_LENGTH
  ) {
    throw new SoolgyulHttpError(400, "query_invalid");
  }
  return {
    query: fields.query,
    offset: offsetOf(fields.offset),
    kind: kindOf(fields.kind),
  };
}

/** The 주종 asked for, null for all; another value is refused. */
function kindOf(value: unknown): string | null {
  if (value === undefined || value === null || value === "") return null;
  if (typeof value !== "string" || !DRINK_KINDS.includes(value)) {
    throw new SoolgyulHttpError(400, "kind_invalid");
  }
  return value;
}

/**
 * The 주종 of a 자주 찾는 술 request, null for all. The list was asked for
 * without reading the body before the 주종 chips, so a body that cannot be
 * read is not refused; a 주종 that is not one is.
 */
async function suggestedKindFrom(request: Request): Promise<string | null> {
  let body: unknown;
  try {
    body = await readJsonBody(request);
  } catch {
    return null;
  }
  return body && typeof body === "object"
    ? kindOf((body as Record<string, unknown>).kind)
    : null;
}

/** The contract's limit on a lineup's key. */
const MAX_LINEUP_KEY_LENGTH = 40;

/** The contract's limit on a price band's key. */
const MAX_BAND_LENGTH = 20;

function lineupRequestFrom(
  body: unknown,
): { key: string; band: string | null } {
  const fields = (body && typeof body === "object" ? body : {}) as Partial<
    Record<keyof GetHomeLineupWithFitRequest, unknown>
  >;
  const { key, band } = fields;
  if (
    typeof key !== "string" || key === "" || key.length > MAX_LINEUP_KEY_LENGTH
  ) {
    throw new SoolgyulHttpError(400, "lineup_key_invalid");
  }
  if (
    !(band == null ||
      (typeof band === "string" && band.length <= MAX_BAND_LENGTH))
  ) {
    throw new SoolgyulHttpError(400, "lineup_band_invalid");
  }
  return { key, band: (band as string | null | undefined) ?? null };
}

/** The route after the function's name: "", "/search", "/suggested", "/lineup", "/saved", "/favorites", "/favorites/records", "/taste" or "/visitor". */
function routeOf(request: Request): string {
  const path = new URL(request.url).pathname;
  const at = path.indexOf("/taste-fit");
  return at < 0 ? "" : path.slice(at + "/taste-fit".length).replace(/\/$/, "");
}

/** What the visitor's ranking reads besides the fit: the card's record and the band lists, and the ticket's signer. */
export type VisitorRankingParts = {
  store: VisitorRankingStore;
  search?: VisitorSearchStore;
  signer: Pick<ConversionTokenSigner, "verify">;
};

function visitorPartsFromEnv(): VisitorRankingParts {
  const { url, key } = serviceRoleEnv();
  return {
    store: new SupabaseVisitorRankingStore(url, key),
    search: new SupabaseVisitorSearchStore(serviceRest(url, key)),
    signer: conversionTokenSignerFromEnv(),
  };
}

/**
 * A web visitor's ranking under their card (contract getVisitorBandRanking):
 * no sign-in, the card's conversion ticket instead.
 */
async function visitorRanking(
  request: Request,
  repository: TasteFitRepository | undefined,
  visitor: VisitorRankingParts | undefined,
): Promise<Response> {
  const body = await readJsonBody(request);
  const asked = visitorRequestFrom(body);
  const parts = visitor ?? visitorPartsFromEnv();
  await assertVisitorTicket(parts.signer, {
    resultId: asked.result_id,
    sessionId: asked.anonymous_session_id,
    ticket: asked.conversion_token,
  });
  const dependencies = {
    store: parts.store,
    fit: repository ?? repositoryFromEnv(),
  };
  if (routeOf(request) === "/visitor-search") {
    if (!parts.search) {
      throw new SoolgyulHttpError(503, "visitor_search_unavailable");
    }
    return jsonResponse(
      request,
      200,
      await visitorSearch(dependencies, parts.search, asked.result_id, body),
    );
  }
  return jsonResponse(
    request,
    200,
    await visitorBandRanking(dependencies, asked),
  );
}

export async function handleTasteFitRequest(
  request: Request,
  repository?: TasteFitRepository,
  resolveAuth: (request: Request) => Promise<TasteCardAuthContext | null> =
    resolveCaller,
  catalog?: FitRowsCatalog,
  favorites?: FavoritesStore,
  visitor?: VisitorRankingParts,
  taste?: MyTasteStore,
): Promise<Response> {
  const route = routeOf(request);
  const early = answerBeforeWork(
    request,
    route === "/favorites"
      ? ["GET", "POST"]
      : route === "/favorites/records" || route === "/taste"
      ? ["GET"]
      : [route === "/saved" ? "GET" : "POST"],
  );
  if (early !== null) return early;
  try {
    if (route === "/visitor" || route === "/visitor-search") {
      return await visitorRanking(request, repository, visitor);
    }
    const auth = requireSignedIn(await resolveAuth(request));
    if (route === "/favorites" || route === "/favorites/records") {
      const store = favorites ?? favoritesFromEnv();
      return jsonResponse(
        request,
        200,
        route === "/favorites/records"
          ? await favoriteRecordChoices(store, auth.user_id)
          : request.method === "GET"
          ? await myFavoriteDrinks(store, auth.user_id)
          : await setFavoriteRecord(
            store,
            auth.user_id,
            await readJsonBody(request),
          ),
      );
    }
    if (route === "/taste") {
      return jsonResponse(
        request,
        200,
        await myTaste(taste ?? tasteFromEnv(), auth.user_id),
      );
    }
    const judge = fitJudgeForUser(
      repository ?? repositoryFromEnv(),
      auth.user_id,
    );
    switch (route) {
      case "": {
        const drinkIds = drinkIdsFrom(await readJsonBody(request));
        return jsonResponse(request, 200, await judge(drinkIds));
      }
      case "/search": {
        const { query, offset, kind } = searchFrom(
          await readJsonBody(request),
        );
        return jsonResponse(
          request,
          200,
          await searchWithFit(
            catalog ?? catalogFromEnv(),
            judge,
            query,
            offset,
            kind,
          ),
        );
      }
      case "/suggested": {
        const kind = await suggestedKindFrom(request);
        return jsonResponse(
          request,
          200,
          await suggestedWithFit(
            catalog ?? catalogFromEnv(),
            judge,
            auth.user_id,
            kind,
          ),
        );
      }
      case "/lineup": {
        const { key, band } = lineupRequestFrom(await readJsonBody(request));
        return jsonResponse(
          request,
          200,
          await lineupWithFit(catalog ?? catalogFromEnv(), judge, key, band),
        );
      }
      case "/saved": {
        const params = new URL(request.url).searchParams;
        return jsonResponse(
          request,
          200,
          await savedWithFit(
            catalog ?? catalogFromEnv(),
            judge,
            auth.user_id,
            offsetOf(params.get("offset")),
            kindOf(params.get("kind")),
          ),
        );
      }
      default:
        throw new SoolgyulHttpError(404, "not_found");
    }
  } catch (error) {
    return errorResponse(request, error);
  }
}

if (import.meta.main) {
  serveWithLiveDictionary((request) => handleTasteFitRequest(request));
}
