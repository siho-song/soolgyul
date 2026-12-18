// 친구: who a member's friends are and how two members become friends. Every route is a POST with a JSON body but the
// reads a link or a search opens:
//   POST /          the member's friends
//   GET  /search?nickname=   the member whose nickname is exactly that, and how they stand to the member
//   POST /request            ask a member to be friends (friends at once when they had asked first)
//   GET  /requests           the requests made to the member
//   POST /request/accept     accept one
//   POST /request/decline    decline one
//   POST /request/cancel     take back the member's own
//   GET  /notices?before=    the member's inbox, the newest first (30 a page), with the unread count
//   GET  /notices/unread     how many notices are unread (the bell)
//   POST /notices/read       mark one notice read (with id), or the whole inbox
//   POST /notices/delete     delete one notice (with id)
//   POST /share     a link to one bottle (a bottle or the member's own record, and a short line)
//   GET  /share     what a share link shows (anyone with the link)
//   GET  /share/card?record_id= | drink_id=   the share card of the member's own record, or of a drink they recommend
//   POST /share/accept  take a share link by its token
//   POST /remove    end a friendship
//   POST /feed      the notes friends show the member, the newest first (one friend's with friend_id; the member's own with mine)
//   POST /feed/react    a light reaction on a note (건배, 맛있겠다, 나도 마셔봤어, 같이 마시자), or taken back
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
import { serveWithLiveDictionary } from "../_shared/record_reading/dictionary/help_live.ts";
import { memberNotifier, type Notifier } from "../_shared/push/notify.ts";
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
} from "../_shared/friends/notes.ts";
import { reactToNote } from "../_shared/friends/reactions.ts";
import {
  myPhoto,
  photoUpload,
  setMyPhoto,
} from "../_shared/friends/profile.ts";
import {
  acceptBottleShare,
  bottleShare,
  createBottleShare,
} from "../_shared/friends/shares.ts";
import { shareCard } from "../_shared/friends/share_card.ts";
import {
  deleteNotice,
  myNotices,
  readNotices,
  unreadNotices,
} from "../_shared/friends/inbox.ts";
import {
  acceptFriendRequest,
  cancelFriendRequest,
  declineFriendRequest,
  endFriendship,
  myFriendRequests,
  myFriends,
  requestFriend,
  searchFriend,
} from "../_shared/friends/service.ts";

/**
 * What the endpoint works with; the live ones by default. `active` tells whether a member's account is.
 * `notify` sends a notice to a member's phones; left out, none is sent.
 */
export type FriendsEndpointParts = FriendParts & {
  store: FriendStore;
  active: (userId: string) => Promise<boolean>;
  notify?: Notifier;
};

function partsFromEnv(): FriendsEndpointParts {
  const { url, key } = serviceRoleEnv();
  const rest = serviceRest(url, key);
  const fit = new SupabaseTasteFitRepository(url, key);
  return {
    store: new SupabaseFriendStore(url, key),
    fit,
    active: async (userId) => (await readAccount(rest, userId)).active,
    notify: memberNotifier(rest),
  };
}

/** The route after the function's name: "" or "/search", "/request/accept" …. */
function routeOf(request: Request): string {
  const path = new URL(request.url).pathname;
  const at = path.indexOf("/friends");
  return at < 0 ? "" : path.slice(at + "/friends".length).replace(/\/$/, "");
}

const ROUTES = [
  "",
  "/search",
  "/request",
  "/requests",
  "/request/accept",
  "/request/decline",
  "/request/cancel",
  "/notices",
  "/notices/unread",
  "/notices/read",
  "/notices/delete",
  "/share",
  "/share/accept",
  "/share/card",
  "/remove",
  "/feed",
  "/feed/react",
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
    route === "/share"
      ? ["GET", "POST"]
      : route === "/search" || route === "/requests" ||
          route === "/notices" || route === "/notices/unread" ||
          route === "/share/card"
      ? ["GET"]
      : ["POST"],
  );
  if (early !== null) return early;
  try {
    if (!ROUTES.includes(route)) throw new SoolgyulHttpError(404, "not_found");
    const parts = given ?? partsFromEnv();
    const { store, active } = parts;
    const notify = parts.notify ?? (() => Promise.resolve());
    const url = new URL(request.url);
    if (request.method === "GET" && route === "/share") {
      // A signed-in member's read says how the bottle fits them; any other is public.
      let viewer: string | null = null;
      try {
        const caller = await resolveAuth(request);
        if (caller && (await active(caller.user_id))) viewer = caller.user_id;
      } catch {
        viewer = null;
      }
      return jsonResponse(
        request,
        200,
        await bottleShare(parts, url.searchParams.get("token"), viewer),
      );
    }
    const userId = requireSignedIn(await resolveAuth(request)).user_id;
    // Like every signed-in endpoint, only an active account is answered.
    if (!(await active(userId))) {
      throw new SoolgyulHttpError(403, "active_account_required");
    }
    if (request.method === "GET") {
      return jsonResponse(
        request,
        200,
        route === "/search"
          ? await searchFriend(
            store,
            userId,
            url.searchParams.get("nickname"),
          )
          : route === "/notices"
          ? await myNotices(store, userId, url.searchParams.get("before"))
          : route === "/notices/unread"
          ? await unreadNotices(store, userId)
          : route === "/share/card"
          ? await shareCard(
            parts,
            userId,
            url.searchParams.get("record_id"),
            url.searchParams.get("drink_id"),
          )
          : await myFriendRequests(store, userId),
      );
    }
    const read = await readJsonBody(request);
    const body = (read && typeof read === "object" ? read : {}) as Record<
      string,
      unknown
    >;
    switch (route) {
      case "":
        return jsonResponse(request, 200, await myFriends(store, userId));
      case "/request":
        return jsonResponse(
          request,
          200,
          await requestFriend(store, userId, body, notify),
        );
      case "/request/accept":
        return jsonResponse(
          request,
          200,
          await acceptFriendRequest(store, userId, body, notify),
        );
      case "/request/decline":
        await declineFriendRequest(store, userId, body);
        return jsonResponse(request, 200, { ok: true });
      case "/request/cancel":
        await cancelFriendRequest(store, userId, body);
        return jsonResponse(request, 200, { ok: true });
      case "/notices/read":
        await readNotices(store, userId, body);
        return jsonResponse(request, 200, { ok: true });
      case "/notices/delete":
        await deleteNotice(store, userId, body);
        return jsonResponse(request, 200, { ok: true });
      case "/share":
        return jsonResponse(
          request,
          200,
          await createBottleShare(parts, userId, body),
        );
      case "/share/accept":
        return jsonResponse(
          request,
          200,
          await acceptBottleShare(parts, userId, body, notify),
        );
      case "/feed":
        return jsonResponse(
          request,
          200,
          await friendFeed(parts, userId, body),
        );
      case "/feed/react":
        return jsonResponse(
          request,
          200,
          await reactToNote(store, userId, body),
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
      case "/remove":
        await endFriendship(store, userId, body);
        return jsonResponse(request, 200, { ok: true });
      default:
        throw new SoolgyulHttpError(404, "not_found");
    }
  } catch (error) {
    return errorResponse(request, error);
  }
}

if (import.meta.main) {
  serveWithLiveDictionary((request) => handleFriendsRequest(request));
}
