// Parts of the friends endpoint that a test leaves empty.
import type { FriendStore } from "../../_shared/friends/store.ts";
import type { FriendParts } from "../../_shared/friends/notes.ts";

/** The note and sharing reads of a member with no friends' notes. */
export const QUIET_STORE: Omit<
  FriendStore,
  "of" | "inviteFor" | "inviter" | "accept" | "end"
> = {
  drinks: () => Promise.resolve([]),
  notes: () => Promise.resolve([]),
  toggleCurious: () => Promise.resolve(null),
  sharing: () => Promise.resolve({ share_new: null }),
  records: () => Promise.resolve([]),
  recordsById: () => Promise.resolve([]),
  photos: () => Promise.resolve(new Map()),
  photoOf: () => Promise.resolve(null),
  setPhoto: () => Promise.resolve(),
  photoStored: () => Promise.resolve(false),
  removePhoto: () => Promise.resolve(),
  photoUrl: (path) => `https://example.test/${path}`,
};

/** A catalog with nothing in it. */
export const NO_CATALOG: Omit<FriendParts, "store"> = {
  fit: { loadProducts: () => Promise.resolve([]) },
};
