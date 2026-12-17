/**
 * What friends keep and read, with the service role: who is a friend of
 * whom, a member's standing invitation, and taking one.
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
import type { Drink, NoteSharing } from "../contract/api.g.ts";
import { PROFILE_BUCKET, profilePhotoUrl } from "../profile_photo.ts";
import { readPhotoPaths, writePhotoPath } from "../database/accounts.ts";

/** How long an invitation lasts from when it was made. */
export const FRIEND_INVITE_HOURS = 24;

export type Friend = {
  id: string;
  name: string | null;
  photo_url?: string;
};

export type FriendInviteKeys = {
  token: string;
  expires_at: string;
};

/** Whose invitation a link is: the inviting member. */
export type FriendInviter = Friend;

/** How taking an invitation ended (the database function's statuses). */
export type AcceptAnswer =
  | { status: "friends" | "already"; friend: Friend }
  | { status: "self" | "not_found" };

/** A friend's note as the database answers it, before its bottle and fit are added. */
export type FriendNoteRow = {
  id: string;
  friend_id: string;
  friend_name: string | null;
  drink_id: string;
  recorded_at: string;
  note: string | null;
  curious: number;
  curious_mine: boolean;
};

/** What to change of what the member shows friends; null leaves it. */
export type SharingChange = {
  recordId: string | null;
  shareNew: boolean | null;
  shown: boolean | null;
};

export interface FriendStore {
  /** The member's friends, the newest first. */
  of(userId: string): Promise<Friend[]>;
  /** The member's invitation: the one that still lasts, or a new one. */
  inviteFor(userId: string): Promise<FriendInviteKeys>;
  /** Whose invitation the link's token is; null when it is gone. */
  inviter(token: string): Promise<FriendInviter | null>;
  accept(userId: string, token: string): Promise<AcceptAnswer>;
  /** Ends the friendship. */
  end(userId: string, other: string): Promise<void>;
  /** The published drinks of [ids] as lists show them, each once. */
  drinks(ids: readonly string[]): Promise<Drink[]>;
  /** At most [limit] notes of the member's friends recorded before [before], the newest first. */
  notes(
    userId: string,
    before: string | null,
    limit: number,
  ): Promise<FriendNoteRow[]>;
  /** Says 나도 궁금해요 or takes it back; null when the member cannot see the note. */
  toggleCurious(
    userId: string,
    recordId: string,
  ): Promise<{ count: number; mine: boolean } | null>;
  /** What the member shows friends, after [change]; null when the record is not theirs. */
  sharing(userId: string, change: SharingChange): Promise<NoteSharing | null>;
  /** The member's records with a card; with [shownOnly] only those shown to friends. */
  records(userId: string, shownOnly: boolean): Promise<LoadedRecord[]>;
  /** The records of [recordIds], read as the fit reads them. */
  recordsById(recordIds: readonly string[]): Promise<LoadedRecord[]>;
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

  inviteFor(userId: string): Promise<FriendInviteKeys> {
    return callRpc<FriendInviteKeys>(this.rest, "soolgyul_friend_invite_for", {
      p_user_id: userId,
      p_valid_hours: FRIEND_INVITE_HOURS,
    });
  }

  async inviter(token: string): Promise<FriendInviter | null> {
    const found = await callRpc<
      { user_id: string; name: string | null } | null
    >(this.rest, "soolgyul_friend_invite_of", { p_token: token });
    return found ? { id: found.user_id, name: found.name } : null;
  }

  accept(userId: string, token: string): Promise<AcceptAnswer> {
    return callRpc<AcceptAnswer>(this.rest, "soolgyul_accept_friend_invite", {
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
  ): Promise<FriendNoteRow[]> {
    return await callRpc<FriendNoteRow[] | null>(
      this.rest,
      "soolgyul_friend_notes",
      { p_user_id: userId, p_before: before, p_limit: limit },
    ) ?? [];
  }

  toggleCurious(
    userId: string,
    recordId: string,
  ): Promise<{ count: number; mine: boolean } | null> {
    return callRpc(this.rest, "soolgyul_toggle_note_curious", {
      p_user_id: userId,
      p_record_id: recordId,
    });
  }

  sharing(
    userId: string,
    { recordId, shareNew, shown }: SharingChange,
  ): Promise<NoteSharing | null> {
    return callRpc<NoteSharing | null>(this.rest, "soolgyul_note_sharing", {
      p_user_id: userId,
      p_record_id: recordId,
      p_share_new: shareNew,
      p_public: shown,
    });
  }

  records(userId: string, shownOnly: boolean): Promise<LoadedRecord[]> {
    return loadRecordReadings(this.rest, userId, { shownOnly });
  }

  recordsById(recordIds: readonly string[]): Promise<LoadedRecord[]> {
    return loadRecordReadingsById(this.rest, recordIds);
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
