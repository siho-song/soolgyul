/** A member's account row, as every signed-in endpoint asks of it. */
import type { ServiceRest } from "./service_rest.ts";

export type Account = {
  /** False for a withdrawn or unknown account: only an active account is answered. */
  active: boolean;
  /** Null before the profile is complete. */
  display_name: string | null;
};

export async function readAccount(
  rest: ServiceRest,
  userId: string,
): Promise<Account> {
  const rows = await rest<Record<string, unknown>[]>(
    `users?id=eq.${encodeURIComponent(userId)}` +
      "&select=display_name,account_status&limit=1",
  );
  const name = rows[0]?.display_name;
  return {
    active: rows[0]?.account_status === "active",
    display_name: typeof name === "string" && name.trim() ? name.trim() : null,
  };
}

/** Where those of [userIds] who set a profile photo keep it. */
export async function readPhotoPaths(
  rest: ServiceRest,
  userIds: readonly string[],
): Promise<Map<string, string>> {
  const found = new Map<string, string>();
  if (userIds.length === 0) return found;
  const rows = await rest<{ id: string; photo_path: string | null }[]>(
    `users?id=in.(${[...new Set(userIds)].join(",")})` +
      "&photo_path=not.is.null&select=id,photo_path",
  );
  for (const row of rows) {
    if (row.photo_path) found.set(row.id, row.photo_path);
  }
  return found;
}

/** Points the member's profile photo at [path], or at none. */
export async function writePhotoPath(
  rest: ServiceRest,
  userId: string,
  path: string | null,
): Promise<void> {
  await rest(`users?id=eq.${encodeURIComponent(userId)}`, {
    method: "PATCH",
    headers: { Prefer: "return=minimal" },
    body: JSON.stringify({ photo_path: path }),
  });
}
