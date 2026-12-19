/**
 * 친구 노트: the notes a member's friends show them, each with how its
 * drink fits the member and what the friend felt of it (note_detail.ts);
 * and whether a record is shown to friends. Never the price,
 * the place bought, who they drank with or where.
 */
import { SoolgyulHttpError } from "../http.ts";
import { UUID_PATTERN } from "../contract.ts";
import type { FriendFeed, FriendNote, NoteSharing } from "../contract/api.g.ts";
import type { TasteFitRepository } from "../taste_fit/repository.ts";
import { verdictReader } from "../taste_fit/service.ts";
import { fitLine } from "../taste_fit/copy.ts";
import type { FriendStore } from "./store.ts";
import { noteDetail } from "./note_detail.ts";
import { revisitOf } from "./revisit.ts";
import { allReactions } from "./reactions.ts";

/** How many notes one page of the feed holds. */
export const FEED_PAGE = 20;

export type FriendParts = {
  store: FriendStore;
  fit: Pick<TasteFitRepository, "loadProducts" | "loadReader">;
};

const refuse = (status: number, code: string) =>
  new SoolgyulHttpError(status, code);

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

function friendIdOf(value: unknown): string | undefined {
  if (value === undefined || value === null) return undefined;
  if (typeof value !== "string" || !UUID_PATTERN.test(value)) {
    throw refuse(400, "feed_friend_invalid");
  }
  return value;
}

/** How one bottle fits the viewer: the badge and the sentence that starts with their name. */
export type ViewerFit = (
  drinkId: string,
) => Pick<FriendNote, "badge" | "fit_line">;

/** No fit on one's own note: the member drank it. */
const ownFit: ViewerFit = () => ({ badge: "no_info", fit_line: null });

/**
 * How the bottles of [drinkIds] fit the member, from their own records.
 * Without a record of their own the member has nothing to compare with.
 */
export async function viewerFit(
  { store, fit }: FriendParts,
  userId: string,
  drinkIds: readonly string[],
): Promise<ViewerFit> {
  const [products, mine, reader] = await Promise.all([
    fit.loadProducts(drinkIds),
    store.records(userId, false),
    fit.loadReader(userId),
  ]);
  const productOf = new Map(products.map((row) => [row.id, row]));
  const readings = mine.flatMap(({ reading }) => reading ? [reading] : []);
  const verdictOf = readings.length ? verdictReader(readings) : null;
  const name = reader.display_name?.trim() || null;
  return (drinkId) => {
    const product = productOf.get(drinkId);
    const verdict = verdictOf && product ? verdictOf(product) : null;
    return {
      badge: verdict?.badge ?? "no_info",
      fit_line: verdict ? fitLine(verdict, name) : null,
    };
  };
}

/**
 * The friends' notes before [body.before], the newest first; with [body.friend_id], only that friend's.
 * With [body.mine] the member's own notes that friends can see (friend_id ignored), with no fit (they drank it)
 * and with each record's card, which opens it.
 */
export async function friendFeed(
  parts: FriendParts,
  userId: string,
  body: Record<string, unknown>,
): Promise<FriendFeed> {
  const { store } = parts;
  const before = beforeOf(body.before);
  const mine = body.mine === true;
  const friendId = mine ? undefined : friendIdOf(body.friend_id);
  if (
    friendId &&
    !(await store.of(userId)).some((friend) => friend.id === friendId)
  ) {
    throw refuse(404, "friend_not_found");
  }
  const rows = mine
    ? await store.ownNotes(userId, before, FEED_PAGE + 1)
    : await store.notes(userId, before, FEED_PAGE + 1, friendId);
  const page = rows.slice(0, FEED_PAGE);
  const drinkIds = [...new Set(page.map((row) => row.drink_id))];
  const recordIds = page.map((row) => row.id);
  const [drinks, fitOf, theirs, photos, written, reacted, cards, cardIds] =
    await Promise.all([
      store.drinks(drinkIds),
      mine ? ownFit : viewerFit(parts, userId, drinkIds),
      store.recordsById(recordIds),
      store.photos(page.map((row) => row.friend_id)),
      store.tastingNotes(recordIds),
      store.reactions(userId, recordIds),
      store.cardNotes(recordIds),
      mine ? store.cardIds(recordIds) : new Map<string, string>(),
    ]);
  const drinkOf = new Map(drinks.map((drink) => [drink.id, drink]));
  const readingOf = new Map(
    theirs.map((record) => [record.record_id, record.reading]),
  );
  const notes: FriendNote[] = page.flatMap((row) => {
    const drink = drinkOf.get(row.drink_id);
    // A bottle taken out of the catalog since has no page to show.
    if (!drink) return [];
    const reading = readingOf.get(row.id) ?? null;
    const cardId = cardIds.get(row.id);
    return [{
      id: row.id,
      ...(cardId ? { card_id: cardId } : {}),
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
      ...revisitOf(reading?.answers.revisit),
      reactions: allReactions(reacted.get(row.id)),
      ...fitOf(row.drink_id),
      ...noteDetail(drink, {
        reading,
        written: written.get(row.id),
        card: cards.get(row.id),
        memo: row.note,
      }),
    }];
  });
  return { notes, has_more: rows.length > FEED_PAGE };
}

/** Whether one of the member's records is shown to friends; [change] sets it first (POST /sharing/set). */
export async function noteSharing(
  store: FriendStore,
  userId: string,
  body: Record<string, unknown>,
  change: boolean,
): Promise<NoteSharing> {
  const recordId = recordIdOf(body);
  if (change && typeof body.public !== "boolean") {
    throw refuse(400, "sharing_invalid");
  }
  const sharing = await store.sharing(
    userId,
    recordId,
    change ? body.public as boolean : null,
  );
  if (!sharing) throw refuse(404, "record_not_found");
  return sharing;
}
