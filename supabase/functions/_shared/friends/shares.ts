/**
 * 한 병 공유: a member sends one bottle as a link (with their own note of it
 * and a short line, when they have them). The link's token belongs to the
 * sender and never ends. Opening it only shows it; taking it (accept) makes the two friends.
 */
import { SoolgyulHttpError } from "../http.ts";
import { UUID_PATTERN } from "../contract.ts";
import type {
  BottleShare,
  BottleShareAccepted,
  BottleShareLink,
  Drink,
} from "../contract/api.g.ts";
import type { Notifier } from "../push/notify.ts";
import { type FriendParts, viewerFit } from "./notes.ts";
import { acceptedAnswer } from "./service.ts";
import { noteDetail, placeOf, placeShortOf } from "./note_detail.ts";
import { revisitOf } from "./revisit.ts";
import { allReactions } from "./reactions.ts";
import {
  bottleCard,
  drinkCatalog,
  recordCard,
  shareCard,
} from "./share_card.ts";

/** The longest line that goes with a shared bottle. */
export const SHARE_MESSAGE_MAX = 300;

const refuse = (status: number, code: string) =>
  new SoolgyulHttpError(status, code);

function idOf(value: unknown): string | null {
  if (value === undefined || value === null) return null;
  if (typeof value !== "string" || !UUID_PATTERN.test(value)) {
    throw refuse(400, "share_invalid");
  }
  return value;
}

function tokenOf(token: unknown): string {
  if (typeof token !== "string" || !token || token.length > 100) {
    throw refuse(400, "share_invalid");
  }
  return token;
}

/**
 * The member's link to a bottle: [body.drink_id], or their own record
 * [body.record_id], the words on the card [body.message] and its colour
 * [body.tone] (one of the card's own tones).
 */
export async function createBottleShare(
  parts: FriendParts,
  userId: string,
  body: Record<string, unknown>,
): Promise<BottleShareLink> {
  const drinkId = idOf(body.drink_id);
  const recordId = idOf(body.record_id);
  const raw = body.message ?? null;
  if (raw !== null && typeof raw !== "string") {
    throw refuse(400, "share_invalid");
  }
  const message = raw?.trim() || null;
  const rawTone = body.tone ?? null;
  if (rawTone !== null && typeof rawTone !== "string") {
    throw refuse(400, "share_invalid");
  }
  if (
    (drinkId === null && recordId === null) ||
    (message !== null && [...message].length > SHARE_MESSAGE_MAX)
  ) {
    throw refuse(400, "share_invalid");
  }
  const tone = rawTone === null ? null : await chosenTone(
    parts,
    userId,
    drinkId,
    recordId,
    rawTone,
  );
  const made = await parts.store.createShare(userId, {
    drinkId,
    recordId,
    message,
    tone,
  });
  if (!made) throw refuse(404, "share_target_not_found");
  return made;
}

/** [tone] when it is one of the tones of the card for the target, else a refusal. */
async function chosenTone(
  parts: FriendParts,
  userId: string,
  drinkId: string | null,
  recordId: string | null,
  tone: string,
): Promise<string> {
  const card = await shareCard(parts, userId, recordId, drinkId).catch(
    (error) => {
      if (error instanceof SoolgyulHttpError && error.status === 404) {
        throw refuse(404, "share_target_not_found");
      }
      throw error;
    },
  );
  const found = card.tones.find((one) =>
    one.toLowerCase() === tone.toLowerCase()
  );
  if (!found) throw refuse(400, "share_invalid");
  return found;
}

/**
 * What a share link shows: the sender, the bottle, the line, and the sender's
 * note of it. For a signed-in [viewer] it also says how the bottle fits them
 * (badge, fit_line) and whether they are already friends with the sender
 * (friend_status); the public read has none of these.
 */
export async function bottleShare(
  parts: FriendParts,
  token: string | null,
  viewer: string | null = null,
): Promise<BottleShare> {
  const { store } = parts;
  const row = token && token.length <= 100 ? await store.shareOf(token) : null;
  if (!row) return { open: false };
  const recordIds = row.record_id ? [row.record_id] : [];
  const [
    drinks,
    photos,
    records,
    written,
    fitOf,
    friends,
    catalog,
    price,
    cards,
  ] = await Promise
    .all([
      store.drinks([row.drink_id]),
      store.photos([row.sender_id]),
      store.recordsById(recordIds),
      store.tastingNotes(recordIds),
      viewer ? viewerFit(parts, viewer, [row.drink_id]) : null,
      viewer && viewer !== row.sender_id ? store.of(viewer) : null,
      drinkCatalog(parts.fit, row.drink_id),
      store.suggestedPrice(row.drink_id),
      store.cardNotes(recordIds),
    ]);
  // A bottle taken out of the catalog since has no page to show.
  if (!drinks.length) return { open: false };
  const reading = records[0]?.reading ?? null;
  const base = row.record_id
    ? recordCard(drinks[0], row.record_id, {
      reading,
      written: written.get(row.record_id),
      ...catalog,
      price,
    })
    : bottleCard(drinks[0], catalog, price);
  // The sender's 한 줄 평 stays off the card: the words on it are the ones written for the share.
  const card = {
    ...base,
    ...(row.message ? { quote: row.message } : {}),
    ...(row.tone ? { tone: row.tone } : {}),
  };
  const isFriend = friends?.some((friend) => friend.id === row.sender_id) ??
    false;
  return {
    open: true,
    sender: {
      ...(isFriend ? { id: row.sender_id } : {}),
      name: row.sender_name,
      ...(photos.has(row.sender_id)
        ? { photo_url: photos.get(row.sender_id) }
        : {}),
    },
    drink: drinks[0],
    ...(fitOf ? fitOf(row.drink_id) : {}),
    ...(viewer
      ? {
        friend_status: viewer === row.sender_id
          ? "self" as const
          : isFriend
          ? "friends" as const
          : "not_friends" as const,
      }
      : {}),
    card,
    message: row.message,
    note: row.note,
    ...revisitOf(reading?.answers.revisit),
    // Reactions are for the friends of the sender (and the sender); the public read has none.
    ...(viewer && row.record_id && (isFriend || viewer === row.sender_id)
      ? {
        reactions: allReactions(
          (await store.reactions(viewer, [row.record_id])).get(row.record_id),
        ),
      }
      : {}),
    // What the sender felt of it: only with a record they show.
    ...(row.record_id
      ? noteDetail(drinks[0], {
        reading,
        written: written.get(row.record_id),
        card: cards.get(row.record_id),
        memo: row.note,
      })
      : placeOnly(drinks[0])),
  };
}

/** A share with no record still says where the bottle comes from. */
function placeOnly(drink: Drink) {
  const place = placeOf(drink, undefined);
  const placeShort = placeShortOf(drink, null);
  return {
    ...(place ? { place } : {}),
    ...(placeShort ? { place_short: placeShort } : {}),
  };
}

/** Takes a share link by [body.token]: the two are friends at once, and the bottle comes with the answer. */
export async function acceptBottleShare(
  parts: FriendParts,
  userId: string,
  body: Record<string, unknown>,
  notify: Notifier,
): Promise<BottleShareAccepted> {
  const token = tokenOf(body.token);
  const answer = await acceptedAnswer(
    parts.store,
    userId,
    await parts.store.acceptShare(userId, token),
    notify,
  );
  if (answer.status === "self" || answer.status === "not_found") {
    return answer;
  }
  return { ...answer, share: await bottleShare(parts, token, userId) };
}
