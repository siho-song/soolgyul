/**
 * 친구: a member's friends, finding someone by nickname, asking and answering
 * friend requests, and ending a friendship.
 */
import { SoolgyulHttpError } from "../http.ts";
import { UUID_PATTERN } from "../contract.ts";
import type {
  FriendAccepted,
  FriendList,
  FriendRequestList,
  FriendRequestResult,
  FriendSearch,
} from "../contract/api.g.ts";
import type { Notifier } from "../push/notify.ts";
import type { AcceptAnswer, FriendStore } from "./store.ts";
import { friendRequested, friendsMade } from "./notices.ts";
import { withPhotos } from "./profile.ts";
import { tell } from "./inbox.ts";

const refuse = (status: number, code: string) =>
  new SoolgyulHttpError(status, code);

/** The longest nickname that is searched for (a nickname is at most 12 letters). */
const NICKNAME_SEARCH_MAX = 40;

function otherOf(userId: string, body: Record<string, unknown>): string {
  const other = body.user_id;
  if (
    typeof other !== "string" || !UUID_PATTERN.test(other) || other === userId
  ) {
    throw refuse(400, "friend_invalid");
  }
  return other;
}

export async function myFriends(
  store: FriendStore,
  userId: string,
): Promise<FriendList> {
  return { friends: await withPhotos(store, await store.of(userId)) };
}

/**
 * The member whose nickname is exactly [nickname] (any case, outer spaces
 * ignored; never part of one), with how they stand to the member. Nobody
 * found gives no person.
 */
export async function searchFriend(
  store: FriendStore,
  userId: string,
  nickname: string | null,
): Promise<FriendSearch> {
  const wanted = nickname?.trim() ?? "";
  if (!wanted || [...wanted].length > NICKNAME_SEARCH_MAX) return {};
  const found = await store.search(userId, wanted);
  if (!found) return {};
  const photo = (await store.photos([found.id])).get(found.id);
  return {
    person: {
      id: found.id,
      name: found.name,
      ...(photo ? { photo_url: photo } : {}),
      status: found.status,
    },
  };
}

/**
 * Asks [body.user_id] to be friends. They get a notice; when they had asked
 * first the two are friends now and they are told that instead.
 */
export async function requestFriend(
  store: FriendStore,
  userId: string,
  body: Record<string, unknown>,
  notify: Notifier,
): Promise<FriendRequestResult> {
  const answer = await store.request(userId, otherOf(userId, body));
  if (answer.status === "friends") {
    await tell(store, notify, answer.friend.id, {
      kind: "friend_made",
      actorId: userId,
      push: (kept) => friendsMade(answer.by, userId, kept?.id),
    });
  } else if (answer.status === "requested" && answer.by !== undefined) {
    // `by` is there only for a request made now: asking again tells nobody again.
    await tell(store, notify, otherOf(userId, body), {
      kind: "friend_request",
      actorId: userId,
      push: (kept) => friendRequested(answer.by ?? null, userId, kept?.id),
    });
  }
  return { status: answer.status };
}

/** The requests made to the member, the newest first. */
export async function myFriendRequests(
  store: FriendStore,
  userId: string,
): Promise<FriendRequestList> {
  return { incoming: await withPhotos(store, await store.requestsOf(userId)) };
}

/**
 * What taking a share link or a request answers. A friendship made now also
 * tells the other one (a notice in their inbox and a push).
 */
export async function acceptedAnswer(
  store: FriendStore,
  userId: string,
  answer: AcceptAnswer,
  notify: Notifier,
): Promise<FriendAccepted> {
  if (answer.status === "friends") {
    await tell(store, notify, answer.friend.id, {
      kind: "friend_made",
      actorId: userId,
      push: (kept) => friendsMade(answer.by, userId, kept?.id),
    });
    return { status: "friends", friend: answer.friend };
  }
  return answer;
}

/** Accepts the request [body.user_id] made: the two are friends. */
export async function acceptFriendRequest(
  store: FriendStore,
  userId: string,
  body: Record<string, unknown>,
  notify: Notifier,
): Promise<FriendAccepted> {
  return acceptedAnswer(
    store,
    userId,
    await store.acceptRequest(userId, otherOf(userId, body)),
    notify,
  );
}

/** Declines the request [body.user_id] made. */
export async function declineFriendRequest(
  store: FriendStore,
  userId: string,
  body: Record<string, unknown>,
): Promise<void> {
  await store.declineRequest(userId, otherOf(userId, body));
}

/** Takes back the member's request to [body.user_id]. */
export async function cancelFriendRequest(
  store: FriendStore,
  userId: string,
  body: Record<string, unknown>,
): Promise<void> {
  await store.cancelRequest(userId, otherOf(userId, body));
}

/** Ends the friendship with [body.user_id]. */
export async function endFriendship(
  store: FriendStore,
  userId: string,
  body: Record<string, unknown>,
): Promise<void> {
  await store.end(userId, otherOf(userId, body));
}
