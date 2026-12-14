// 같이 마실 술: a member makes a gathering, friends join as members or as web
// guests, and everyone sees what their tastes pick together. Every route is a
// POST with a JSON body but the invitation, which a link opens:
//   POST /          make a gathering (member)
//   GET  /invite    what a link's invitation shows (anyone with the link)
//   POST /join      join by link or code
//   POST /view      the gathering as its screen shows it
//   POST /picks     the bottles a person liked and minded, or a taste direction
//   POST /mine      the member's gatherings
//   POST /remove    the host takes someone out
//   POST /leave, /report, /block
// A web guest has no session: they send the project's public key as the
// bearer and the key of their seat in the body (`seat`).
import {
  answerBeforeWork,
  jsonResponse,
  readJsonBody,
  SoolgyulHttpError,
} from "../_shared/http.ts";
import { errorResponse } from "../_shared/errors.ts";
import {
  requireSignedIn,
  resolveCaller,
  type TasteCardAuthContext,
} from "../_shared/auth.ts";
import { serviceRoleEnv } from "../_shared/supabase.ts";
import { readAccount } from "../_shared/database/accounts.ts";
import { serviceRest } from "../_shared/database/service_rest.ts";
import { SupabaseTasteFitRepository } from "../_shared/taste_fit/repository.ts";
import { serveWithLiveDictionary } from "../_shared/record_reading/dictionary/help_live.ts";
import { SupabaseGatheringStore } from "../_shared/gathering/store.ts";
import {
  blockInGathering,
  type Caller,
  createGathering,
  gatheringInvite,
  type GatheringParts,
  gatheringView,
  joinGathering,
  leaveGathering,
  myGatherings,
  removeFromGathering,
  reportInGathering,
  setGatheringPicks,
} from "../_shared/gathering/service.ts";

/** What the endpoint works with; the live ones by default. `active` tells whether a member's account is. */
export type GatheringEndpointParts = GatheringParts & {
  active: (userId: string) => Promise<boolean>;
};

function partsFromEnv(): GatheringEndpointParts {
  const { url, key } = serviceRoleEnv();
  const rest = serviceRest(url, key);
  return {
    store: new SupabaseGatheringStore(url, key),
    fit: new SupabaseTasteFitRepository(url, key),
    active: async (userId) => (await readAccount(rest, userId)).active,
  };
}

/** The route after the function's name: "" or "/join", "/view" …. */
function routeOf(request: Request): string {
  const path = new URL(request.url).pathname;
  const at = path.indexOf("/gathering");
  return at < 0 ? "" : path.slice(at + "/gathering".length).replace(/\/$/, "");
}

const ROUTES = [
  "",
  "/invite",
  "/join",
  "/view",
  "/picks",
  "/mine",
  "/remove",
  "/leave",
  "/report",
  "/block",
];

export async function handleGatheringRequest(
  request: Request,
  given?: GatheringEndpointParts,
  resolveAuth: (request: Request) => Promise<TasteCardAuthContext | null> =
    resolveCaller,
): Promise<Response> {
  const route = routeOf(request);
  const early = answerBeforeWork(request, [
    route === "/invite" ? "GET" : "POST",
  ]);
  if (early !== null) return early;
  try {
    if (!ROUTES.includes(route)) throw new SoolgyulHttpError(404, "not_found");
    const auth = await resolveAuth(request);
    const parts = given ?? partsFromEnv();
    if (route === "/invite") {
      const token = new URL(request.url).searchParams.get("token");
      return jsonResponse(request, 200, await gatheringInvite(parts, token));
    }
    // Like every signed-in endpoint, only an active account is answered.
    if (auth && !(await parts.active(auth.user_id))) {
      throw new SoolgyulHttpError(403, "active_account_required");
    }
    const read = await readJsonBody(request);
    const body = (read && typeof read === "object" ? read : {}) as Record<
      string,
      unknown
    >;
    /** The member, or the guest whose seat key the body carries. */
    const caller = (): Caller => {
      if (auth) return { userId: auth.user_id };
      if (typeof body.seat === "string" && body.seat) {
        return { seat: body.seat };
      }
      throw new SoolgyulHttpError(401, "authorization_required");
    };
    const member = () => requireSignedIn(auth).user_id;
    const done = { ok: true };
    switch (route) {
      case "":
        return jsonResponse(
          request,
          200,
          await createGathering(parts, member(), body),
        );
      case "/join":
        return jsonResponse(
          request,
          200,
          await joinGathering(parts, auth?.user_id ?? null, body),
        );
      case "/view":
        return jsonResponse(
          request,
          200,
          await gatheringView(parts, caller(), body),
        );
      case "/picks":
        await setGatheringPicks(parts, caller(), body);
        return jsonResponse(request, 200, done);
      case "/mine":
        return jsonResponse(request, 200, await myGatherings(parts, member()));
      case "/remove":
        await removeFromGathering(parts, member(), body);
        return jsonResponse(request, 200, done);
      case "/leave":
        await leaveGathering(parts, caller(), body);
        return jsonResponse(request, 200, done);
      case "/report":
        await reportInGathering(parts, caller(), body);
        return jsonResponse(request, 200, done);
      default:
        await blockInGathering(parts, member(), body);
        return jsonResponse(request, 200, done);
    }
  } catch (error) {
    return errorResponse(request, error);
  }
}

if (import.meta.main) {
  serveWithLiveDictionary((request) => handleGatheringRequest(request));
}
