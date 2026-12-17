/**
 * 친구 노트: the notes a member's friends show them, each with how its
 * drink fits the member; and
 * 나도 궁금해요; and what the member shows friends. Friends see a note's bottle, its one-line
 * note and whether they would drink it again, nothing else.
 */
import { SoolgyulHttpError } from "../http.ts";
import { UUID_PATTERN } from "../contract.ts";
import type {
  FriendFeed,
  FriendNote,
  FriendNoteCurious,
  NoteSharing,
} from "../contract/api.g.ts";
import type { TasteFitRepository } from "../taste_fit/repository.ts";
import { verdictReader } from "../taste_fit/service.ts";
import type { FriendStore } from "./store.ts";

/** How many notes one page of the feed holds. */
export const FEED_PAGE = 20;

export type FriendParts = {
  store: FriendStore;
  fit: Pick<TasteFitRepository, "loadProducts">;
};

const refuse = (status: number, code: string) =>
  new SoolgyulHttpError(status, code);

const REVISITS = new Set([
  "want_again",
  "would_accept_again",
  "do_not_want_again",
]);

function recordIdOf(body: Record<string, unknown>): string {
  const id = body.record_id;
  if (typeof id !== "string" || !UUID_PATTERN.test(id)) {
    throw refuse(400, "note_invalid");
  }
  return id;
}

function beforeOf(value: unknown): string | null {
  if (value === undefined || value === null) return null;
  if (typeof value !== "string" || Number.isNaN(Date.parse(value))) {
    throw refuse(400, "feed_before_invalid");
  }
  return value;
}

/** The friends' notes before [body.before], the newest first. */
export async function friendFeed(
  { store, fit }: FriendParts,
  userId: string,
  body: Record<string, unknown>,
): Promise<FriendFeed> {
  const rows = await store.notes(userId, beforeOf(body.before), FEED_PAGE + 1);
  const page = rows.slice(0, FEED_PAGE);
  const drinkIds = [...new Set(page.map((row) => row.drink_id))];
  const [drinks, products, mine, theirs, photos] = await Promise.all([
    store.drinks(drinkIds),
    fit.loadProducts(drinkIds),
    store.records(userId, false),
    store.recordsById(page.map((row) => row.id)),
    store.photos(page.map((row) => row.friend_id)),
  ]);
  const drinkOf = new Map(drinks.map((drink) => [drink.id, drink]));
  const productOf = new Map(products.map((row) => [row.id, row]));
  const readings = mine.flatMap(({ reading }) => reading ? [reading] : []);
  // Without a record of their own the member has nothing to compare with.
  const verdictOf = readings.length ? verdictReader(readings) : null;
  const revisitOf = new Map(
    theirs.map((record) => [record.record_id, record.reading?.answers.revisit]),
  );
  const notes: FriendNote[] = page.flatMap((row) => {
    const drink = drinkOf.get(row.drink_id);
    // A bottle taken out of the catalog since has no page to show.
    if (!drink) return [];
    const product = productOf.get(row.drink_id);
    const revisit = revisitOf.get(row.id);
    return [{
      id: row.id,
      friend: {
        id: row.friend_id,
        name: row.friend_name,
        ...(photos.has(row.friend_id)
          ? { photo_url: photos.get(row.friend_id) }
          : {}),
      },
      recorded_at: row.recorded_at,
      drink,
      note: row.note,
      revisit: revisit && REVISITS.has(revisit)
        ? revisit as FriendNote["revisit"]
        : null,
      badge: verdictOf && product ? verdictOf(product).badge : "no_info",
      curious: { count: row.curious, mine: row.curious_mine },
    }];
  });
  return { notes, has_more: rows.length > FEED_PAGE };
}

export async function toggleCurious(
  store: FriendStore,
  userId: string,
  body: Record<string, unknown>,
): Promise<FriendNoteCurious> {
  const said = await store.toggleCurious(userId, recordIdOf(body));
  if (!said) throw refuse(404, "note_not_found");
  return said;
}

function flagOf(value: unknown, code: string): boolean | null {
  if (value === undefined || value === null) return null;
  if (typeof value !== "boolean") throw refuse(400, code);
  return value;
}

/** What the member shows friends; [change] sets it first (POST /sharing/set). */
export async function noteSharing(
  store: FriendStore,
  userId: string,
  body: Record<string, unknown>,
  change: boolean,
): Promise<NoteSharing> {
  const recordId = body.record_id == null ? null : recordIdOf(body);
  const shown = change ? flagOf(body.public, "sharing_invalid") : null;
  const shareNew = change ? flagOf(body.share_new, "sharing_invalid") : null;
  if (shown !== null && recordId === null) throw refuse(400, "sharing_invalid");
  const sharing = await store.sharing(userId, { recordId, shareNew, shown });
  if (!sharing) throw refuse(404, "record_not_found");
  return sharing;
}
