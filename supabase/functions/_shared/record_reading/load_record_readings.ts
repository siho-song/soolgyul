/**
 * The account's records as they were answered, for the parts that count
 * across records (the fit).
 *
 * They are read from the answers, the note’s wine year and the catalog as it is now, never
 * from what a card stored. A card is the text of its day: it may be reshaped
 * or rewritten without reaching the fit, and a change to how
 * answers are read reaches every record at once.
 */
import { readRecordedBottles } from "../database/bottles.ts";
import type { ServiceRest } from "../database/service_rest.ts";
import { isJsonObject, stringsOf } from "../json.ts";
import { readAllPages } from "../supabase.ts";
import { readRecord, type RecordReading } from "./read_record.ts";
import { SENSORY_QUESTIONNAIRE_VERSION } from "./record/questionnaire.ts";
import {
  buildV1SensoryRecord,
  SENSORY_QUESTIONNAIRE_V1,
} from "./record/questionnaire_v1.ts";
import { buildSensoryRecord, catalogProduct } from "./record/record_builder.ts";
import type { QuestionnaireAnswerInput } from "./record/questionnaire.ts";
import type { SensoryProduct, SensoryRecord } from "./record/sensory_record.ts";

/**
 * How a record is read, by the questionnaire it was answered under. A
 * questionnaire that changes adds its reader here and keeps the ones before
 * it: a record is never left unread because the questions moved on.
 */
export const RECORD_BUILDERS: Readonly<
  Record<
    string,
    (
      recordRef: string,
      answers: readonly QuestionnaireAnswerInput[],
      product: SensoryProduct,
    ) => SensoryRecord
  >
> = {
  [SENSORY_QUESTIONNAIRE_V1]: buildV1SensoryRecord,
  [SENSORY_QUESTIONNAIRE_VERSION]: buildSensoryRecord,
};

export type LoadedRecord = {
  record_id: string;
  /** The catalog drink the record is of. */
  drink_id: string;
  /** ISO timestamp of the record. */
  recorded_at: string;
  /**
   * What the record was read to: its answers and its bottle. Null when the
   * record cannot be read: it was answered under a questionnaire without a
   * reader, or its bottle is not published.
   */
  reading: RecordReading | null;
};

type Row = Record<string, unknown>;

/** A record's answers, embedded in its `drink_records` row. */
export const RECORD_ANSWERS_COLUMN =
  "answers:drink_record_answers(question_key,selected_option_keys)";

const RECORD_COLUMNS = "id,created_at,questionnaire_version,alcohol_item_id," +
  "note:tasting_notes(vintage_year)," +
  "recorded:alcohol_items!alcohol_item_id(id,publish_status,wine_item_id,vintage_year)," +
  `${RECORD_ANSWERS_COLUMN},taste_cards!inner(lifecycle)`;

/**
 * Every record of the account that has a card, oldest first; with
 * [shownOnly] only those the member shows to friends.
 */
export async function loadRecordReadings(
  rest: ServiceRest,
  userId: string,
  { shownOnly = false }: { shownOnly?: boolean } = {},
): Promise<LoadedRecord[]> {
  const rows = await readAllPages((page) =>
    rest<Row[]>(
      `drink_records?user_id=eq.${encodeURIComponent(userId)}` +
        (shownOnly ? "&is_public=eq.true" : "") +
        `&select=${RECORD_COLUMNS}` +
        "&taste_cards.lifecycle=eq.final" +
        "&order=created_at.asc,id.asc" + page,
    )
  );
  return await readingsOf(rest, rows);
}

/** The records of [recordIds] that have a card, in no set order. */
export async function loadRecordReadingsById(
  rest: ServiceRest,
  recordIds: readonly string[],
): Promise<LoadedRecord[]> {
  if (!recordIds.length) return [];
  const rows = await rest<Row[]>(
    `drink_records?id=in.(${recordIds.map(encodeURIComponent).join(",")})` +
      `&select=${RECORD_COLUMNS}&taste_cards.lifecycle=eq.final`,
  );
  return await readingsOf(rest, rows);
}

async function readingsOf(
  rest: ServiceRest,
  rows: readonly Row[],
): Promise<LoadedRecord[]> {
  const requests = rows.map((row) => {
    if (!builderOf(row) || typeof row.alcohol_item_id !== "string") return null;
    const note = Array.isArray(row.note) && row.note.length === 1
      ? row.note[0]
      : row.note;
    const year = isJsonObject(note) && typeof note.vintage_year === "number"
      ? note.vintage_year
      : null;
    // A historical record may refer directly to an edition. Resolve its
    // published parent for reading only, keeping the original record ID below.
    const edition = row.recorded;
    if (isJsonObject(edition) && edition.publish_status === "vintage") {
      if (
        edition.id !== row.alcohol_item_id ||
        typeof edition.wine_item_id !== "string" ||
        typeof edition.vintage_year !== "number" ||
        !Number.isInteger(edition.vintage_year) ||
        (year !== null && year !== edition.vintage_year)
      ) return null;
      return {
        id: edition.wine_item_id,
        year: edition.vintage_year,
        releaseId: row.alcohol_item_id,
      };
    }
    return { id: row.alcohol_item_id, year };
  });
  const bottles = await readRecordedBottles(rest, requests);
  const records: LoadedRecord[] = [];
  const unread = new Set<string>();
  for (const [index, row] of rows.entries()) {
    const build = builderOf(row);
    const bottle = bottles[index];
    if (
      typeof row.id !== "string" || typeof row.created_at !== "string" ||
      typeof row.alcohol_item_id !== "string"
    ) {
      continue;
    }
    if (!build) unread.add(String(row.questionnaire_version));
    const reading = build && bottle
      ? readRecord(
        build(
          row.id,
          answersOfRecordRow(row),
          catalogProduct(bottle.item, bottle.profile),
        ),
      )
      : null;
    records.push({
      record_id: row.id,
      drink_id: row.alcohol_item_id,
      recorded_at: row.created_at,
      reading,
    });
  }
  if (unread.size > 0) {
    // A questionnaire without a reader: its records count for nothing.
    console.error(JSON.stringify({
      event: "record_unread",
      questionnaire_versions: [...unread],
    }));
  }
  return records;
}

/** The answers of a `drink_records` row read with RECORD_ANSWERS_COLUMN, as the engine takes them. */
export function answersOfRecordRow(row: Row): QuestionnaireAnswerInput[] {
  const answers = Array.isArray(row.answers) ? row.answers as Row[] : [];
  return answers.flatMap((answer) =>
    typeof answer.question_key === "string"
      ? [{
        question_key: answer.question_key,
        selected_option_keys: stringsOf(answer.selected_option_keys),
        free_text: null,
      }]
      : []
  );
}

function builderOf(row: Row) {
  const version = row.questionnaire_version;
  return typeof version === "string" && Object.hasOwn(RECORD_BUILDERS, version)
    ? RECORD_BUILDERS[version]
    : null;
}
