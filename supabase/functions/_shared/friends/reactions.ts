/**
 * Light reactions on a friend's note: one tap each (건배, 맛있겠다, 나도
 * 마셔봤어, 같이 마시자). A member may set several kinds on a note, each once;
 * the same tap clears it. Only a friend who can see the note may react, never
 * its writer, and no notice is sent.
 */
import { SoolgyulHttpError } from "../http.ts";
import { UUID_PATTERN } from "../contract.ts";
import type {
  FriendNoteReacted,
  NoteReaction,
  NoteReactionKind,
} from "../contract/api.g.ts";
import type { FriendStore } from "./store.ts";

/** The kinds, in the order every answer lists them. */
export const REACTION_KINDS: readonly NoteReactionKind[] = [
  "cheers",
  "yummy",
  "tried",
  "drink_together",
];

/** Reactions as the database answers them: only the kinds someone set. */
export type RawReaction = { kind: string; count: number; mine: boolean };

/** All four kinds in order; a kind nobody set counts 0. */
export function allReactions(
  raw: readonly RawReaction[] | undefined,
): NoteReaction[] {
  return REACTION_KINDS.map((kind) => {
    const found = raw?.find((reaction) => reaction.kind === kind);
    return { kind, count: found?.count ?? 0, mine: found?.mine ?? false };
  });
}

/** Sets or clears [body.kind] on the note [body.record_id], and answers the note's reactions. */
export async function reactToNote(
  store: FriendStore,
  userId: string,
  body: Record<string, unknown>,
): Promise<FriendNoteReacted> {
  const { record_id: recordId, kind } = body;
  if (
    typeof recordId !== "string" || !UUID_PATTERN.test(recordId) ||
    typeof kind !== "string" ||
    !REACTION_KINDS.includes(kind as NoteReactionKind)
  ) {
    throw new SoolgyulHttpError(400, "note_invalid");
  }
  const raw = await store.toggleReaction(userId, recordId, kind);
  if (!raw) throw new SoolgyulHttpError(404, "note_not_found");
  return { reactions: allReactions(raw) };
}
