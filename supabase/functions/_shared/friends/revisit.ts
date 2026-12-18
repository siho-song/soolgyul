/**
 * What a friend answered to the questionnaire's revisit question, with the
 * option's exact words. The words are the app's questionnaire options
 * (lib/src/core/sensory/revisit_intent.dart, RevisitQuestion.options); the
 * server holds no other copy of them.
 */
import type { FriendNote } from "../contract/api.g.ts";

type Revisit = NonNullable<FriendNote["revisit"]>;

const REVISIT_LABEL: Readonly<Record<Revisit, string>> = {
  want_again: "꼭 다시 마시고 싶어요",
  would_accept_again: "무난하게 괜찮았어요",
  do_not_want_again: "아니요, 다른 술을 마셔볼래요",
};

/** The answer and its words; both null when the question was not answered (or skipped). */
export function revisitOf(
  answer: string | undefined,
): { revisit: Revisit | null; revisit_label: string | null } {
  return answer && answer in REVISIT_LABEL
    ? {
      revisit: answer as Revisit,
      revisit_label: REVISIT_LABEL[answer as Revisit],
    }
    : { revisit: null, revisit_label: null };
}
