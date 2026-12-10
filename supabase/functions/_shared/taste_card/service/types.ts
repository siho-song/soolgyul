// The card's shapes. What crosses to the app is the contract's
// (contracts/openapi.yaml, generated into contract/api.g.ts); this file
// only names those types the way the card engine reads them, and adds what
// never leaves the server: a request as parsed, and the parts of a stored
// card that are not served.
import type {
  CardTagKind,
  ConvertTasteCardRequest,
  CreateTasteCardRequest,
  DrinkIdentification,
  RecordLook,
  TasteCard,
  TasteCardBite,
  TasteCardRetry,
  TasteCardRetryCode,
  TasteCardTerm,
  TasteCardView as ServedTasteCardView,
} from "../../contract/api.g.ts";
import type { QuestionnaireAnswerInput } from "../../record_reading/record/questionnaire.ts";

export type {
  RecordLook,
  TasteCardGuide,
  TasteCardGuideDirection,
  TasteCardGuideLevel,
  TasteCardGuidePick,
  TasteCardGuideProfileLine,
  TasteCardGuideWord,
  TasteCardNote,
  TasteCardNoteFelt,
  TasteCardNoteGauge,
  TasteCardNoteGroup,
  TasteCardNoteMark,
  TasteCardNoteOption,
  TasteCardNoteWords,
  TasteCardParagraph,
  TasteCardTag,
  TasteCardTerm,
} from "../../contract/api.g.ts";
export type { QuestionnaireAnswerInput };

/**
 * The version a stored card row is written under. It stays in the store
 * only: the app reads the card by the contract.
 */
export const TASTE_CARD_WIRE_SCHEMA_VERSION =
  "taste-card-result-wire-v3" as const;

/** A create request as parsed: every field present, the look when one was sent. */
export type CreateTasteCardResultRequest =
  & Omit<
    CreateTasteCardRequest,
    | "answers"
    | "q7_free_text"
    | "photo_asset_id"
    | "look"
    | "palate_aromas"
    | "finish_aromas"
  >
  & {
    answers: QuestionnaireAnswerInput[];
    q7_free_text: string | null;
    photo_asset_id: string | null;
    look?: RecordLook;
    /** Left out for none, as are the finish's. */
    palate_aromas?: string[];
    finish_aromas?: string[];
  };

export type AnonymousTasteCardConversionRequest = ConvertTasteCardRequest;
export type AlcoholIdentificationView = DrinkIdentification;
export type TasteCardTagKind = CardTagKind;
export type RetryableErrorCode = TasteCardRetryCode;

/** 다음 방향 of a card written while the card had that section: a sentence a line. Stored, never served. */
export type TasteCardNext = { lines: TasteCardNextLine[] };

/** One line of the section: what to choose and what choosing so does. */
export type TasteCardNextLine = {
  /** The sentence, the names to look for in ** marks. */
  text: string;
  /** The explanations of the marked names. */
  terms?: TasteCardTerm[];
};

/** The card as stored: the served card, and 다음 방향 on a card of 2026-11-21 to 2026-11-28. */
export type TasteCardView = Omit<ServedTasteCardView, "bite"> & {
  bite: TasteCardBite & { next?: TasteCardNext | null };
};

export type TasteCardResultEnvelope = Omit<TasteCard, "view"> & {
  view: TasteCardView;
};

export type CreateTasteCardResultResponse =
  | { state: "final"; result: TasteCardResultEnvelope }
  | TasteCardRetry;
