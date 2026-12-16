/**
 * The member's profile photo, the one friends see: where the app uploads it, pointing the profile at it,
 * and the photos of the people a screen lists.
 */
import { SoolgyulHttpError } from "../http.ts";
import type { ProfilePhoto, ProfilePhotoUpload } from "../contract/api.g.ts";
import type { Friend, FriendStore } from "./store.ts";
import { PROFILE_BUCKET, profilePhotoPath } from "../profile_photo.ts";

const FORMATS = ["jpg", "png", "webp"];

/** The member's photo now. */
export async function myPhoto(
  store: FriendStore,
  userId: string,
): Promise<ProfilePhoto> {
  const path = await store.photoOf(userId);
  return { photo_url: path ? store.photoUrl(path) : null };
}

/** Where the photo with [body.sha256] and [body.format] is uploaded, as the member. */
export function photoUpload(
  userId: string,
  body: Record<string, unknown>,
): ProfilePhotoUpload {
  const { sha256, format } = body;
  if (
    typeof sha256 !== "string" || !/^[0-9a-f]{64}$/.test(sha256) ||
    typeof format !== "string" || !FORMATS.includes(format)
  ) {
    throw new SoolgyulHttpError(400, "photo_invalid");
  }
  const photo = profilePhotoPath(userId, sha256, format);
  return { photo, upload_url: `/storage/v1/object/${PROFILE_BUCKET}/${photo}` };
}

/**
 * Points the profile at the uploaded [body.photo], or at none when it is
 * null, and removes the photo it replaces.
 */
export async function setMyPhoto(
  store: FriendStore,
  userId: string,
  body: Record<string, unknown>,
): Promise<ProfilePhoto> {
  const photo = body.photo ?? null;
  if (
    photo !== null &&
    (typeof photo !== "string" ||
      !new RegExp(`^${userId}/[0-9a-f]{64}[.](jpg|png|webp)$`).test(photo))
  ) {
    throw new SoolgyulHttpError(400, "photo_invalid");
  }
  if (photo !== null && !(await store.photoStored(photo))) {
    throw new SoolgyulHttpError(409, "photo_upload_not_found");
  }
  const before = await store.photoOf(userId);
  await store.setPhoto(userId, photo);
  if (before && before !== photo) {
    // The profile already shows the new one; an old file left behind is
    // only removed later, with the account's folder.
    try {
      await store.removePhoto(before);
    } catch (_) { /* kept */ }
  }
  return { photo_url: photo ? store.photoUrl(photo) : null };
}

/** [friends] with the photos of those who set one. */
export async function withPhotos<T extends Friend>(
  store: Pick<FriendStore, "photos">,
  friends: T[],
): Promise<T[]> {
  if (friends.length === 0) return friends;
  const photos = await store.photos(friends.map((friend) => friend.id));
  return friends.map((friend) => {
    const url = photos.get(friend.id);
    return url ? { ...friend, photo_url: url } : friend;
  });
}
