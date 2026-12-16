/** Where members' profile photos are kept and shown from. */

/** The public bucket profile photos sit in, under each member's folder. */
export const PROFILE_BUCKET = "soolgyul-profile";

/** Where a member's own profile photo is uploaded: <id>/<sha256>.<format>. */
export const profilePhotoPath = (
  userId: string,
  sha256: string,
  format: string,
) => `${userId}/${sha256}.${format}`;

/** The address a profile photo kept at [path] is shown from. */
export const profilePhotoUrl = (supabaseUrl: string, path: string) =>
  `${supabaseUrl}/storage/v1/object/public/${PROFILE_BUCKET}/${path}`;
