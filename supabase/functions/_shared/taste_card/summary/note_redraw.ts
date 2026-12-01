/**
 * What a stored note is served with: the note's words (TasteCardNoteWords),
 * the groups a section's marks stand under and 재음용 의사 by its answer,
 * which only a note that can be re-answered carries; and today's word for a
 * 재음용 의사 stored under one since replaced.
 */
import { CARD_ENGINE_VERSION } from "../../record_reading/facts/facts.ts";
import { sensoryOptions } from "../../record_reading/record/questionnaire.ts";
import { senseChoices } from "../../record_reading/dictionary/aromas.ts";
import type { TasteCardNoteWords, TasteCardView } from "../service/types.ts";
import {
  FELT_GROUPS,
  REVISIT_SAID,
  REVISIT_SAID_BEFORE,
} from "./note_words.ts";

/** The same for every card. */
const NOTE_WORDS: TasteCardNoteWords = {
  groups: FELT_GROUPS.map(([felt, label]) => ({
    felt: felt as TasteCardNoteWords["groups"][number]["felt"],
    label,
  })),
  revisit: Object.fromEntries(
    sensoryOptions().flatMap((option) =>
      option.kind === "revisit"
        ? [[option.option_key, REVISIT_SAID[option.intent]] as const]
        : []
    ),
  ),
};

/**
 * The view with the redraw words on its note. Only a card of the current
 * engine gets them: a card written under the questionnaire before cannot be
 * re-answered, and the app reads a note without words as one that cannot.
 * A card of any engine reads 재음용 의사 in today's word.
 */
export function withNoteWords(view: TasteCardView): TasteCardView {
  if (!view.note) return view;
  const said = REVISIT_SAID_BEFORE[view.note.revisit ?? ""];
  const current = view.metadata.engine_version === CARD_ENGINE_VERSION;
  if (said === undefined && !current) return view;
  return {
    ...view,
    note: {
      ...view.note,
      ...(said === undefined ? {} : { revisit: said }),
      ...(current ? { words: NOTE_WORDS } : {}),
    },
  };
}

/** An offered aroma's key by its word, for a note stored before its marks carried keys. */
const AROMA_KEY_BY_LABEL: ReadonlyMap<string, string> = new Map(
  senseChoices().flatMap((choice) =>
    choice.of === "descriptor" ? [[choice.label, choice.key] as const] : []
  ),
);

/**
 * The view with every aroma of its note keyed, so the app draws its picture
 * by the key: a note stored before its marks carried keys is keyed by the
 * aroma's word.
 */
export function withAromaKeys(view: TasteCardView): TasteCardView {
  const nose = view.note?.nose;
  if (!view.note || !nose) return view;
  return {
    ...view,
    note: {
      ...view.note,
      nose: nose.map((group) => ({
        ...group,
        marks: group.marks.map((mark) => ({
          ...mark,
          aroma_key: mark.aroma_key ?? AROMA_KEY_BY_LABEL.get(mark.label) ??
            null,
        })),
      })),
    },
  };
}
