/**
 * 알림함: the notices friends send are kept per member besides the push, so a
 * member with pushes off (or who missed one) still sees them in the app.
 */
import { SoolgyulHttpError } from "../http.ts";
import { UUID_PATTERN } from "../contract.ts";
import type {
  FriendNotice,
  FriendNoticeList,
  FriendNoticeUnread,
} from "../contract/api.g.ts";
import type { FcmNotice } from "../push/fcm.ts";
import type { Notifier } from "../push/notify.ts";
import type { FriendStore, NoticeKind } from "./store.ts";

/** How many notices one page of the inbox holds. */
export const NOTICE_PAGE = 30;

/** The notice as kept: its id. */
export type KeptNotice = { id: string };

/**
 * Tells [to]: the notice is kept in their inbox (also with no phone to push
 * to), then pushed; [push] builds the push from the kept notice (none when it
 * could not be kept). Neither failing fails what the member did; both are logged.
 */
export async function tell(
  store: FriendStore,
  notify: Notifier,
  to: string,
  { kind, actorId, push }: {
    kind: NoticeKind;
    actorId: string;
    push: (kept?: KeptNotice) => FcmNotice;
  },
): Promise<void> {
  let kept: KeptNotice | undefined;
  try {
    kept = await store.addNotice(to, kind, actorId);
  } catch (error) {
    console.error("notice_inbox_write_failed", error);
  }
  try {
    await notify(to, push(kept));
  } catch (error) {
    console.error("notice_push_failed", error);
  }
}

/** The inbox page before [before] (a time), the newest first, with the unread count. */
export async function myNotices(
  store: FriendStore,
  userId: string,
  before: string | null,
): Promise<FriendNoticeList> {
  if (before !== null && Number.isNaN(Date.parse(before))) {
    throw new SoolgyulHttpError(400, "notices_before_invalid");
  }
  const page = await store.notices(userId, before, NOTICE_PAGE + 1);
  const shown = page.items.slice(0, NOTICE_PAGE);
  const photos = await store.photos(shown.map((row) => row.actor_id));
  const notices: FriendNotice[] = shown.map((row) => ({
    id: row.id,
    kind: row.kind,
    created_at: row.created_at,
    read: row.read,
    actor: {
      id: row.actor_id,
      name: row.actor_name,
      ...(photos.has(row.actor_id)
        ? { photo_url: photos.get(row.actor_id) }
        : {}),
    },
    ...(row.kind === "friend_request" && row.request_state
      ? { request_state: row.request_state }
      : {}),
  }));
  return {
    notices,
    has_more: page.items.length > NOTICE_PAGE,
    unread: page.unread,
  };
}

export async function unreadNotices(
  store: FriendStore,
  userId: string,
): Promise<FriendNoticeUnread> {
  return { unread: await store.unreadNotices(userId) };
}

/** Marks the member's notice [body.id] read, or the whole inbox when there is none. */
export async function readNotices(
  store: FriendStore,
  userId: string,
  body: Record<string, unknown>,
): Promise<void> {
  const id = body.id;
  if (id === undefined || id === null) {
    await store.readNotices(userId);
    return;
  }
  if (typeof id !== "string" || !UUID_PATTERN.test(id)) {
    throw new SoolgyulHttpError(400, "notice_invalid");
  }
  await store.readNotices(userId, id);
}

/** Deletes the member's notice [body.id]. */
export async function deleteNotice(
  store: FriendStore,
  userId: string,
  body: Record<string, unknown>,
): Promise<void> {
  const id = body.id;
  if (typeof id !== "string" || !UUID_PATTERN.test(id)) {
    throw new SoolgyulHttpError(400, "notice_invalid");
  }
  await store.deleteNotice(userId, id);
}
