/**
 * 친구: a member's friends, their standing invitation (a link), taking someone's invitation, and ending a friendship.
 */
import { SoolgyulHttpError } from "../http.ts";
import { UUID_PATTERN } from "../contract.ts";
import type {
  FriendAccepted,
  FriendInvitation,
  FriendInvite,
  FriendList,
} from "../contract/api.g.ts";
import type { FriendStore } from "./store.ts";
import { withPhotos } from "./profile.ts";

const refuse = (status: number, code: string) =>
  new SoolgyulHttpError(status, code);

export async function myFriends(
  store: FriendStore,
  userId: string,
): Promise<FriendList> {
  return { friends: await withPhotos(store, await store.of(userId)) };
}

/** The member's own invitation, to send as a link. */
export function myFriendInvite(
  store: FriendStore,
  userId: string,
): Promise<FriendInvite> {
  return store.inviteFor(userId);
}

/** What an invitation link shows before the app is opened: who invites. */
export async function friendInvitation(
  store: FriendStore,
  token: string | null,
): Promise<FriendInvitation> {
  const inviter = token && token.length <= 100
    ? await store.inviter(token)
    : null;
  return inviter
    ? { open: true, name: inviter.name }
    : { open: false, name: null };
}

/** Takes an invitation by its link's token: the two are friends at once. */
export function acceptFriendInvite(
  store: FriendStore,
  userId: string,
  body: Record<string, unknown>,
): Promise<FriendAccepted> {
  if (typeof body.token === "string" && body.token) {
    return store.accept(userId, body.token);
  }
  throw refuse(400, "friend_invitation_invalid");
}

/** Ends the friendship with [body.user_id]. */
export async function endFriendship(
  store: FriendStore,
  userId: string,
  body: Record<string, unknown>,
): Promise<void> {
  const other = body.user_id;
  if (
    typeof other !== "string" || !UUID_PATTERN.test(other) || other === userId
  ) {
    throw refuse(400, "friend_invalid");
  }
  await store.end(userId, other);
}
