/**
 * What friends keep and read, with the service role: who is a friend of
 * whom, the requests between members, and the notes friends show.
 */
import {
  callRpc,
  DatabaseError,
  type ServiceRest,
  serviceRest,
} from "../database/service_rest.ts";
import { boundedFetch, serviceRoleHeaders } from "../supabase.ts";
import {
  type LoadedRecord,
  loadRecordReadings,
  loadRecordReadingsById,
} from "../record_reading/load_record_readings.ts";
import type { Drink, NoteSharing, TasteCardNote } from "../contract/api.g.ts";
import { PROFILE_BUCKET, profilePhotoUrl } from "../profile_photo.ts";
import type { RawReaction } from "./reactions.ts";
import { readPhotoPaths, writePhotoPath } from "../database/accounts.ts";

export type Friend = {
  id: string;
  name: string | null;
  photo_url?: string;
};

/** How taking a share link or a request ended (the database function's statuses). */
export type AcceptAnswer =
  | { status: "friends"; friend: Friend; by: string | null }
  | { status: "already"; friend: Friend }
  | { status: "self" | "not_found" };

/** How a member stands to a member found by nickname. */
export type SearchStanding =
  | "self"
  | "friends"
  | "requested"
  | "incoming"
  | "none";

/** How asking ended; `by` (the asker's name) is there when the one asked is to be told, and `friend` for friends and already. */
export type RequestAnswer =
  | { status: "requested"; by?: string | null }
  | { status: "friends"; friend: Friend; by: string | null }
  | { status: "already"; friend: Friend }
  | { status: "self" | "not_found" };

/** A request made to a member. */
export type IncomingRequest = {
  id: string;
  name: string | null;
  requested_at: string;
};

/** A share link as the database answers it, before its bottle and the sender's photo are added. */
export type ShareRow = {
  sender_id: string;
  sender_name: string | null;
  drink_id: string;
  message: string | null;
  record_id: string | null;
  note: string | null;
  /** The colour the sender chose for the card, if any. */
  tone?: string | null;
};

/** What a member asks a share link for: a bottle or their own record of one, and a short line. */
export type ShareTarget = {
  drinkId: string | null;
  recordId: string | null;
  message: string | null;
  tone: string | null;
};

/** A friend's note as the database answers it, before its bottle and fit are added. */
export type FriendNoteRow = {
  id: string;
  friend_id: string;
  friend_name: string | null;
  drink_id: string;
  recorded_at: string;
  note: string | null;
};

export type NoticeKind = "friend_request" | "friend_made";

/** One inbox notice as the database answers it, before the actor's photo is added. */
export type NoticeRow = {
  id: string;
  kind: NoticeKind;
  created_at: string;
  read: boolean;
  actor_id: string;
  actor_name: string | null;
  /** Only for a friend_request: pending, or friends once accepted. */
  request_state: "pending" | "friends" | null;
};

/**
 * What the member wrote on a record's 테이스팅 노트 that friends may read: the
 * look, the serving, the aromas, the stars, the pairing and the year. The
 * price, the place bought, who they drank with and where are never read.
 */
export type SharedTastingNote = {
  appearance: string | null;
  appearance_texture: string | null;
  serving: string[];
  palate_aromas: string[];
  finish_aromas: string[];
  rating: number | null;
  pairing: string | null;
  vintage_year: number | null;
};

/** A record's final card as stored: its tasting note and the engine that wrote it. */
export type StoredCardNote = {
  note: TasteCardNote;
  engine_version: string;
};

export interface FriendStore {
  /** The member's friends, the newest first. */
  of(userId: string): Promise<Friend[]>;
  /** The active member whose nickname is exactly [nickname] (any case, outer spaces ignored), with how they stand to the member; null when none. */
  search(
    userId: string,
    nickname: string,
  ): Promise<
    { id: string; name: string | null; status: SearchStanding } | null
  >;
  /** Asks [target] to be friends; they are friends at once when they had asked first. */
  request(userId: string, target: string): Promise<RequestAnswer>;
  /** The requests made to the member, the newest first. */
  requestsOf(userId: string): Promise<IncomingRequest[]>;
  /** Accepts the request [requester] made to the member. */
  acceptRequest(userId: string, requester: string): Promise<AcceptAnswer>;
  /** Declines the request [requester] made to the member. */
  declineRequest(userId: string, requester: string): Promise<void>;
  /** Takes back the member's request to [target]. */
  cancelRequest(userId: string, target: string): Promise<void>;
  /** Keeps a notice in [userId]'s inbox (nothing new for a repeated request notice); its id. */
  addNotice(
    userId: string,
    kind: NoticeKind,
    actorId: string,
  ): Promise<{ id: string }>;
  /** At most [limit] inbox notices created before [before], the newest first, and the member's unread count. */
  notices(
    userId: string,
    before: string | null,
    limit: number,
  ): Promise<{ items: NoticeRow[]; unread: number }>;
  /** How many notices of the member are unread. */
  unreadNotices(userId: string): Promise<number>;
  /** Marks the member's notice [id] read, or every notice of theirs when none is given. */
  readNotices(userId: string, id?: string): Promise<void>;
  /** Deletes the member's notice [id]; another's or none is no error. */
  deleteNotice(userId: string, id: string): Promise<void>;
  /** The member's link to the bottle; null when the record is not theirs or the bottle is not published. */
  createShare(
    userId: string,
    target: ShareTarget,
  ): Promise<{ token: string } | null>;
  /** The drink's suggested price in won; null when none is set. */
  suggestedPrice(drinkId: string): Promise<number | null>;
  /** What a share link holds; null when it is gone. */
  shareOf(token: string): Promise<ShareRow | null>;
  /** Takes a share link: the two are friends at once. */
  acceptShare(userId: string, token: string): Promise<AcceptAnswer>;
  /** Ends the friendship. */
  end(userId: string, other: string): Promise<void>;
  /** The published drinks of [ids] as lists show them, each once. */
  drinks(ids: readonly string[]): Promise<Drink[]>;
  /** At most [limit] notes of the member's friends (only [friendId]'s when given) recorded before [before], the newest first. */
  notes(
    userId: string,
    before: string | null,
    limit: number,
    friendId?: string,
  ): Promise<FriendNoteRow[]>;
  /** At most [limit] of the member's own notes that friends can see, recorded before [before], the newest first, in the shape of friends' notes (the member is the "friend"). */
  ownNotes(
    userId: string,
    before: string | null,
    limit: number,
  ): Promise<FriendNoteRow[]>;
  /** Sets reaction [kind] on the note, or clears it when set; the note's reactions now, null when the member cannot see the note. */
  toggleReaction(
    userId: string,
    recordId: string,
    kind: string,
  ): Promise<RawReaction[] | null>;
  /** The reactions of the notes of [recordIds], by record; a note nobody reacted to is left out. */
  reactions(
    userId: string,
    recordIds: readonly string[],
  ): Promise<Map<string, RawReaction[]>>;
  /** Whether the member's record is shown to friends, after [shown] sets it when given; null when the record is not theirs. */
  sharing(
    userId: string,
    recordId: string,
    shown: boolean | null,
  ): Promise<NoteSharing | null>;
  /** What friends may read of the tasting notes of [recordIds], by record. */
  tastingNotes(
    recordIds: readonly string[],
  ): Promise<Map<string, SharedTastingNote>>;
  /** The newest final card of each of [recordIds], which opens the record, by record. */
  cardIds(recordIds: readonly string[]): Promise<Map<string, string>>;
  /** The tasting note of the newest final card of each of [recordIds], as it is stored, by record. */
  cardNotes(
    recordIds: readonly string[],
  ): Promise<Map<string, StoredCardNote>>;
  /** The member's records with a card; with [shownOnly] only those shown to friends. */
  records(userId: string, shownOnly: boolean): Promise<LoadedRecord[]>;
  /** The records of [recordIds], read as the fit reads them. */
  recordsById(recordIds: readonly string[]): Promise<LoadedRecord[]>;
  /** The member's own record's drink and one-line note; null when the record is not theirs. */
  ownRecordLine(
    userId: string,
    recordId: string,
  ): Promise<{ drink_id: string; note: string | null } | null>;
  /** The profile photo addresses of those of [userIds] who set one. */
  photos(userIds: readonly string[]): Promise<Map<string, string>>;
  /** Where the member's profile photo is kept; null without one. */
  photoOf(userId: string): Promise<string | null>;
  /** Points the member's profile at [path], or at none. */
  setPhoto(userId: string, path: string | null): Promise<void>;
  /** Whether a photo was uploaded at [path]. */
  photoStored(path: string): Promise<boolean>;
  /** Removes the photo at [path]. */
  removePhoto(path: string): Promise<void>;
  /** The address the photo at [path] is shown from. */
  photoUrl(path: string): string;
}

const SHARED_NOTE_COLUMNS = "drink_record_id,appearance,appearance_texture," +
  "serving,palate_aromas,finish_aromas,rating,pairing,vintage_year";

export class SupabaseFriendStore implements FriendStore {
  private readonly rest: ServiceRest;

  constructor(
    private readonly supabaseUrl: string,
    private readonly serviceRoleKey: string,
    private readonly fetchImpl: typeof fetch = boundedFetch,
  ) {
    this.rest = serviceRest(supabaseUrl, serviceRoleKey, fetchImpl);
  }

  async of(userId: string): Promise<Friend[]> {
    return await callRpc<Friend[] | null>(this.rest, "soolgyul_friends_of", {
      p_user_id: userId,
    }) ?? [];
  }

  search(userId: string, nickname: string) {
    return callRpc<
      { id: string; name: string | null; status: SearchStanding } | null
    >(this.rest, "soolgyul_friend_search", {
      p_user_id: userId,
      p_nickname: nickname,
    });
  }

  request(userId: string, target: string): Promise<RequestAnswer> {
    return callRpc<RequestAnswer>(this.rest, "soolgyul_request_friend", {
      p_user_id: userId,
      p_target_id: target,
    });
  }

  async requestsOf(userId: string): Promise<IncomingRequest[]> {
    return await callRpc<IncomingRequest[] | null>(
      this.rest,
      "soolgyul_friend_requests_of",
      { p_user_id: userId },
    ) ?? [];
  }

  acceptRequest(userId: string, requester: string): Promise<AcceptAnswer> {
    return callRpc<AcceptAnswer>(this.rest, "soolgyul_accept_friend_request", {
      p_user_id: userId,
      p_requester_id: requester,
    });
  }

  async declineRequest(userId: string, requester: string): Promise<void> {
    await callRpc(this.rest, "soolgyul_drop_friend_request", {
      p_user_id: userId,
      p_other: requester,
      p_cancel: false,
    });
  }

  async cancelRequest(userId: string, target: string): Promise<void> {
    await callRpc(this.rest, "soolgyul_drop_friend_request", {
      p_user_id: userId,
      p_other: target,
      p_cancel: true,
    });
  }

  async addNotice(
    userId: string,
    kind: NoticeKind,
    actorId: string,
  ): Promise<{ id: string }> {
    return await callRpc(this.rest, "soolgyul_add_notice", {
      p_user_id: userId,
      p_kind: kind,
      p_actor_id: actorId,
    });
  }

  async notices(userId: string, before: string | null, limit: number) {
    const page = await callRpc<
      { items: NoticeRow[]; unread: number } | null
    >(this.rest, "soolgyul_notices_of", {
      p_user_id: userId,
      p_before: before,
      p_limit: limit,
    });
    return page ?? { items: [], unread: 0 };
  }

  async unreadNotices(userId: string): Promise<number> {
    return await callRpc<number | null>(this.rest, "soolgyul_notices_unread", {
      p_user_id: userId,
    }) ?? 0;
  }

  async readNotices(userId: string, id?: string): Promise<void> {
    await callRpc(this.rest, "soolgyul_notices_read", {
      p_user_id: userId,
      p_id: id ?? null,
    });
  }

  async deleteNotice(userId: string, id: string): Promise<void> {
    await callRpc(this.rest, "soolgyul_delete_notice", {
      p_user_id: userId,
      p_id: id,
    });
  }

  createShare(
    userId: string,
    { drinkId, recordId, message, tone }: ShareTarget,
  ): Promise<{ token: string } | null> {
    return callRpc<{ token: string } | null>(
      this.rest,
      "soolgyul_create_bottle_share",
      {
        p_user_id: userId,
        p_item_id: drinkId,
        p_record_id: recordId,
        p_message: message,
        p_tone: tone,
      },
    );
  }

  suggestedPrice(drinkId: string): Promise<number | null> {
    return callRpc<number | null>(this.rest, "soolgyul_drink_price", {
      p_id: drinkId,
    });
  }

  shareOf(token: string): Promise<ShareRow | null> {
    return callRpc<ShareRow | null>(this.rest, "soolgyul_bottle_share_of", {
      p_token: token,
    });
  }

  acceptShare(userId: string, token: string): Promise<AcceptAnswer> {
    return callRpc<AcceptAnswer>(this.rest, "soolgyul_accept_bottle_share", {
      p_user_id: userId,
      p_token: token,
    });
  }

  async end(userId: string, other: string): Promise<void> {
    await callRpc(this.rest, "soolgyul_end_friendship", {
      p_user_id: userId,
      p_other: other,
    });
  }

  async drinks(drinkIds: readonly string[]): Promise<Drink[]> {
    if (!drinkIds.length) return [];
    return await callRpc<Drink[] | null>(
      this.rest,
      "soolgyul_friend_note_drinks",
      { p_ids: drinkIds },
    ) ?? [];
  }

  async notes(
    userId: string,
    before: string | null,
    limit: number,
    friendId?: string,
  ): Promise<FriendNoteRow[]> {
    return await callRpc<FriendNoteRow[] | null>(
      this.rest,
      "soolgyul_friend_notes",
      {
        p_user_id: userId,
        p_before: before,
        p_limit: limit,
        p_friend_id: friendId ?? null,
      },
    ) ?? [];
  }

  async ownNotes(
    userId: string,
    before: string | null,
    limit: number,
  ): Promise<FriendNoteRow[]> {
    return await callRpc<FriendNoteRow[] | null>(
      this.rest,
      "soolgyul_own_notes",
      { p_user_id: userId, p_before: before, p_limit: limit },
    ) ?? [];
  }

  toggleReaction(
    userId: string,
    recordId: string,
    kind: string,
  ): Promise<RawReaction[] | null> {
    return callRpc(this.rest, "soolgyul_toggle_note_reaction", {
      p_user_id: userId,
      p_record_id: recordId,
      p_kind: kind,
    });
  }

  async reactions(
    userId: string,
    recordIds: readonly string[],
  ): Promise<Map<string, RawReaction[]>> {
    if (!recordIds.length) return new Map();
    const said = await callRpc<Record<string, RawReaction[]> | null>(
      this.rest,
      "soolgyul_note_reactions",
      { p_user_id: userId, p_ids: recordIds },
    );
    return new Map(Object.entries(said ?? {}));
  }

  sharing(
    userId: string,
    recordId: string,
    shown: boolean | null,
  ): Promise<NoteSharing | null> {
    return callRpc<NoteSharing | null>(this.rest, "soolgyul_note_sharing", {
      p_user_id: userId,
      p_record_id: recordId,
      p_public: shown,
    });
  }

  async tastingNotes(
    recordIds: readonly string[],
  ): Promise<Map<string, SharedTastingNote>> {
    const notes = new Map<string, SharedTastingNote>();
    if (!recordIds.length) return notes;
    const rows = await this.rest<
      (SharedTastingNote & { drink_record_id: string })[]
    >(
      `tasting_notes?drink_record_id=in.(${
        recordIds.map(encodeURIComponent).join(",")
      })` +
        `&select=${SHARED_NOTE_COLUMNS}`,
    );
    for (const { drink_record_id, ...note } of rows) {
      notes.set(drink_record_id, {
        ...note,
        serving: note.serving ?? [],
        palate_aromas: note.palate_aromas ?? [],
        finish_aromas: note.finish_aromas ?? [],
      });
    }
    return notes;
  }

  async cardIds(recordIds: readonly string[]): Promise<Map<string, string>> {
    const ids = new Map<string, string>();
    if (!recordIds.length) return ids;
    const rows = await this.rest<{ id: string; drink_record_id: string }[]>(
      `taste_cards?drink_record_id=in.(${
        recordIds.map(encodeURIComponent).join(",")
      })&lifecycle=eq.final&order=snapshot_created_at.desc` +
        `&select=id,drink_record_id`,
    );
    // The newest card of a record comes first.
    for (const row of rows) {
      if (!ids.has(row.drink_record_id)) ids.set(row.drink_record_id, row.id);
    }
    return ids;
  }

  async cardNotes(
    recordIds: readonly string[],
  ): Promise<Map<string, StoredCardNote>> {
    const notes = new Map<string, StoredCardNote>();
    if (!recordIds.length) return notes;
    const rows = await this.rest<
      {
        drink_record_id: string;
        note: TasteCardNote | null;
        engine_version: string | null;
      }[]
    >(
      `taste_cards?drink_record_id=in.(${
        recordIds.map(encodeURIComponent).join(",")
      })&lifecycle=eq.final&order=snapshot_created_at.desc` +
        `&select=drink_record_id,note:rendered_snapshot->note,` +
        `engine_version:rendered_snapshot->metadata->>engine_version`,
    );
    // The newest card of a record comes first.
    for (const row of rows) {
      if (!row.note || notes.has(row.drink_record_id)) continue;
      notes.set(row.drink_record_id, {
        note: row.note,
        engine_version: row.engine_version ?? "",
      });
    }
    return notes;
  }

  records(userId: string, shownOnly: boolean): Promise<LoadedRecord[]> {
    return loadRecordReadings(this.rest, userId, { shownOnly });
  }

  recordsById(recordIds: readonly string[]): Promise<LoadedRecord[]> {
    return loadRecordReadingsById(this.rest, recordIds);
  }

  ownRecordLine(userId: string, recordId: string) {
    return callRpc<{ drink_id: string; note: string | null } | null>(
      this.rest,
      "soolgyul_own_record_line",
      { p_user_id: userId, p_record_id: recordId },
    );
  }

  async photos(userIds: readonly string[]): Promise<Map<string, string>> {
    const paths = await readPhotoPaths(this.rest, userIds);
    return new Map([...paths].map(([id, path]) => [id, this.photoUrl(path)]));
  }

  async photoOf(userId: string): Promise<string | null> {
    return (await readPhotoPaths(this.rest, [userId])).get(userId) ?? null;
  }

  setPhoto(userId: string, path: string | null): Promise<void> {
    return writePhotoPath(this.rest, userId, path);
  }

  async photoStored(path: string): Promise<boolean> {
    const response = await this.fetchImpl(
      `${this.supabaseUrl}/storage/v1/object/info/${PROFILE_BUCKET}/${path}`,
      { headers: serviceRoleHeaders(this.serviceRoleKey) },
    );
    await response.body?.cancel();
    if (response.ok) return true;
    if (response.status === 400 || response.status === 404) return false;
    throw new DatabaseError(`storage_${response.status}`, undefined, true);
  }

  async removePhoto(path: string): Promise<void> {
    const response = await this.fetchImpl(
      `${this.supabaseUrl}/storage/v1/object/${PROFILE_BUCKET}`,
      {
        method: "DELETE",
        headers: serviceRoleHeaders(this.serviceRoleKey),
        body: JSON.stringify({ prefixes: [path] }),
      },
    );
    await response.body?.cancel();
    if (!response.ok) {
      throw new DatabaseError(`storage_${response.status}`, undefined, true);
    }
  }

  photoUrl(path: string): string {
    return profilePhotoUrl(this.supabaseUrl, path);
  }
}
