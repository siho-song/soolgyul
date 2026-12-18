/**
 * The words of the notices friends send each other (placeholders until the
 * wording is settled). Every one says `open: notices` and carries what the app
 * needs to go further: `kind` (the app decides by it: a request opens the
 * inbox), and `friend_id` (the one who acted). Each is built once the notice
 * is kept, so it also carries `notice_id` (to mark that one notice read).
 * [name] is the one who acted; without a name the notice says it without.
 */
import type { FcmNotice } from "../push/fcm.ts";

const TITLE = "술결";
const OPEN_NOTICES = { open: "notices" };

/** To the one asked: someone asked to be friends. */
export const friendRequested = (
  name: string | null,
  friendId: string,
  noticeId?: string,
): FcmNotice => ({
  title: TITLE,
  body: name ? `${name}님이 친구 요청을 보냈어요` : "친구 요청이 왔어요",
  data: {
    ...OPEN_NOTICES,
    kind: "friend_request",
    friend_id: friendId,
    ...(noticeId ? { notice_id: noticeId } : {}),
  },
});

/** To the one who asked, or who owns a share link: they are friends now. */
export const friendsMade = (
  name: string | null,
  friendId: string,
  noticeId?: string,
): FcmNotice => ({
  title: TITLE,
  body: name ? `${name}님과 친구가 되었어요` : "새 친구가 생겼어요",
  data: {
    ...OPEN_NOTICES,
    kind: "friend_made",
    friend_id: friendId,
    ...(noticeId ? { notice_id: noticeId } : {}),
  },
});
