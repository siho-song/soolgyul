// Parts of the friends endpoint that a test leaves empty.
import type { FriendStore } from "../../_shared/friends/store.ts";
import type { FriendParts } from "../../_shared/friends/notes.ts";

/** The note and sharing reads of a member with no friends' notes. */
export const QUIET_STORE: Omit<FriendStore, "of" | "end"> = {
  search: () => Promise.resolve(null),
  request: () => Promise.resolve({ status: "not_found" }),
  requestsOf: () => Promise.resolve([]),
  acceptRequest: () => Promise.resolve({ status: "not_found" }),
  declineRequest: () => Promise.resolve(),
  cancelRequest: () => Promise.resolve(),
  addNotice: () =>
    Promise.resolve({ id: "c0000000-0000-4000-8000-000000000001" }),
  notices: () => Promise.resolve({ items: [], unread: 0 }),
  unreadNotices: () => Promise.resolve(0),
  readNotices: () => Promise.resolve(),
  deleteNotice: () => Promise.resolve(),
  drinks: () => Promise.resolve([]),
  notes: () => Promise.resolve([]),
  ownNotes: () => Promise.resolve([]),
  toggleReaction: () => Promise.resolve(null),
  reactions: () => Promise.resolve(new Map()),
  sharing: () => Promise.resolve({ record_public: false }),
  tastingNotes: () => Promise.resolve(new Map()),
  cardIds: () => Promise.resolve(new Map()),
  cardNotes: () => Promise.resolve(new Map()),
  records: () => Promise.resolve([]),
  recordsById: () => Promise.resolve([]),
  ownRecordLine: () => Promise.resolve(null),
  photos: () => Promise.resolve(new Map()),
  photoOf: () => Promise.resolve(null),
  setPhoto: () => Promise.resolve(),
  photoStored: () => Promise.resolve(false),
  removePhoto: () => Promise.resolve(),
  createShare: () => Promise.resolve(null),
  suggestedPrice: () => Promise.resolve(null),
  shareOf: () => Promise.resolve(null),
  acceptShare: () => Promise.resolve({ status: "not_found" }),
  photoUrl: (path) => `https://example.test/${path}`,
};

/** A catalog with nothing in it. */
export const NO_CATALOG: Omit<FriendParts, "store"> = {
  fit: {
    loadProducts: () => Promise.resolve([]),
    loadReader: () => Promise.resolve({ active: true, display_name: null }),
  },
};
