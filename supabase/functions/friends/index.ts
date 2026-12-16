// 친구: who a member's friends are and how two members become friends. Every route is a POST with a JSON body but the
// invitation, which a link opens:
//   POST /          the member's friends
//   POST /invite    the member's own invitation (a link's token)
//   GET  /invite    what an invitation link shows (anyone with the link)
//   POST /accept    take an invitation by its token
//   POST /remove    end a friendship
//   POST /feed      the notes friends show the member, the newest first
//   POST /feed/curious  나도 궁금해요 on a note, or taken back
//   POST /sharing   what the member shows friends
//   POST /sharing/set   change it
//   POST /photo         the member's profile photo
//   POST /photo/upload  where the app uploads a new one
//   POST /photo/set     point the profile at it, or at none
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
import {
  type FriendStore,
  SupabaseFriendStore,
} from "../_shared/friends/store.ts";
import { SupabaseTasteFitRepository } from "../_shared/taste_fit/repository.ts";
import {
  friendFeed,
  type FriendParts,
  noteSharing,
  toggleCurious,
} from "../_shared/friends/notes.ts";
import {
  myPhoto,
  photoUpload,
  setMyPhoto,
} from "../_shared/friends/profile.ts";
import {
  acceptFriendInvite,
  endFriendship,
  friendInvitation,
  myFriendInvite,
  myFriends,
} from "../_shared/friends/service.ts";

/** What the endpoint works with; the live ones by default. `active` tells whether a member's account is. */
export type FriendsEndpointParts = FriendParts & {
  store: FriendStore;
  active: (userId: string) => Promise<boolean>;
};

function partsFromEnv(): FriendsEndpointParts {
  const { url, key } = serviceRoleEnv();
  const rest = serviceRest(url, key);
  return {
    store: new SupabaseFriendStore(url, key),
    fit: new SupabaseTasteFitRepository(url, key),
    active: async (userId) => (await readAccount(rest, userId)).active,
  };
}

/** The route after the function's name: "" or "/invite", "/accept" …. */
function routeOf(request: Request): string {
  const path = new URL(request.url).pathname;
  const at = path.indexOf("/friends");
  return at < 0 ? "" : path.slice(at + "/friends".length).replace(/\/$/, "");
}

const ROUTES = [
  "",
  "/invite",
  "/accept",
  "/remove",
  "/feed",
  "/feed/curious",
  "/sharing",
  "/sharing/set",
  "/photo",
  "/photo/upload",
  "/photo/set",
];

export async function handleFriendsRequest(
  request: Request,
  given?: FriendsEndpointParts,
  resolveAuth: (request: Request) => Promise<TasteCardAuthContext | null> =
    resolveCaller,
): Promise<Response> {
  const route = routeOf(request);
  const early = answerBeforeWork(
    request,
    route === "/invite" ? ["GET", "POST"] : ["POST"],
  );
  if (early !== null) return early;
  try {
    if (!ROUTES.includes(route)) throw new SoolgyulHttpError(404, "not_found");
    const parts = given ?? partsFromEnv();
    const { store, active } = parts;
    if (request.method === "GET") {
      const token = new URL(request.url).searchParams.get("token");
      return jsonResponse(request, 200, await friendInvitation(store, token));
    }
    const userId = requireSignedIn(await resolveAuth(request)).user_id;
    // Like every signed-in endpoint, only an active account is answered.
    if (!(await active(userId))) {
      throw new SoolgyulHttpError(403, "active_account_required");
    }
    const read = await readJsonBody(request);
    const body = (read && typeof read === "object" ? read : {}) as Record<
      string,
      unknown
    >;
    switch (route) {
      case "":
        return jsonResponse(request, 200, await myFriends(store, userId));
      case "/invite":
        return jsonResponse(request, 200, await myFriendInvite(store, userId));
      case "/accept":
        return jsonResponse(
          request,
          200,
          await acceptFriendInvite(store, userId, body),
        );
      case "/feed":
        return jsonResponse(
          request,
          200,
          await friendFeed(parts, userId, body),
        );
      case "/feed/curious":
        return jsonResponse(
          request,
          200,
          await toggleCurious(store, userId, body),
        );
      case "/sharing":
      case "/sharing/set":
        return jsonResponse(
          request,
          200,
          await noteSharing(store, userId, body, route === "/sharing/set"),
        );
      case "/photo":
        return jsonResponse(request, 200, await myPhoto(store, userId));
      case "/photo/upload":
        return jsonResponse(request, 200, photoUpload(userId, body));
      case "/photo/set":
        return jsonResponse(
          request,
          200,
          await setMyPhoto(store, userId, body),
        );
      default:
        await endFriendship(store, userId, body);
        return jsonResponse(request, 200, { ok: true });
    }
  } catch (error) {
    return errorResponse(request, error);
  }
}

if (import.meta.main) {
  Deno.serve((request) => handleFriendsRequest(request));
}
