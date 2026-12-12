import { SoolgyulHttpError } from "../http.ts";
import {
  regionalStyleByKey,
  regionByKey,
  type Term,
} from "../record_reading/dictionary/dictionary.ts";
import { styleKindLabel } from "../record_reading/dictionary/term_help.ts";
import { helpOf } from "../record_reading/dictionary/help_texts.ts";
import { type GlossaryTerm, glossaryTerm } from "./glossary.ts";
import type { SavedTermsRepository } from "./repository.ts";
import type {
  GetMySavedTermsResponse,
  SavedTermEntry,
  SavedTermStyle,
} from "../contract/api.g.ts";

/** One kind of drink a place makes, as the reader saved it: 산 후안의 레드. */
type SavedStyle = SavedTermStyle;

/**
 * A saved term. A place is one term however many of its styles the reader
 * saved: its own explanation first (`intro`), then each saved style
 * (`parts`). `description` says the same in one text.
 */
type SavedTerm = SavedTermEntry;

/** A save or its removal, as the app asks for it. */
export type SavedTermChange = { key: string; saved: boolean };

const STYLE = "regional_style:";
const PRODUCER = "producer:";

/** Reads the producers among these saved keys, whose explanations are kept in the database. */
async function readProducersOf(
  repository: SavedTermsRepository,
  keys: readonly string[],
): Promise<void> {
  const producers = keys.filter((k) => k.startsWith(PRODUCER))
    .map((k) => k.slice(PRODUCER.length));
  if (producers.length) await repository.readProducers?.(producers);
}
const REGION = "region:";

/** The regional style a saved key names, or null for a key of another type. */
function savedStyle(termKey: string): Term | null {
  return termKey.startsWith(STYLE)
    ? regionalStyleByKey(termKey.slice(STYLE.length))
    : null;
}

/** The place a saved style is filed under, when the dictionary knows it. */
function placeOf(termKey: string): Term | null {
  return regionByKey(savedStyle(termKey)?.region_key);
}

/**
 * The saved rows as the list shows them, newest first: a style goes under
 * its place, and a place with nothing left under it is not there.
 */
function listed(
  rows: readonly { term_key: string; created_at: string }[],
): SavedTerm[] {
  const out: SavedTerm[] = [];
  const places = new Map<string, SavedTerm>();
  const placeTerm = (region: Term, at: string): SavedTerm => {
    const key = `${REGION}${region.key}`;
    const known = places.get(key);
    if (known) return known;
    const own = glossaryTerm(key);
    const made: SavedTerm = {
      key,
      label: region.names.ko,
      kind: "산지",
      categories: own?.categories ?? [],
      description: "",
      saved_at: at,
      intro: helpOf(region)?.trim() || null,
      own: false,
      parts: [],
    };
    places.set(key, made);
    out.push(made);
    return made;
  };
  for (const row of rows) {
    const term = glossaryTerm(row.term_key);
    if (!term) continue;
    const region = placeOf(row.term_key) ??
      (row.term_key.startsWith(REGION)
        ? regionByKey(row.term_key.slice(REGION.length))
        : null);
    if (!region) {
      out.push({
        ...term,
        saved_at: row.created_at,
        intro: null,
        own: true,
        parts: [],
      });
      continue;
    }
    const place = placeTerm(region, row.created_at);
    if (row.term_key.startsWith(REGION)) {
      place.own = true;
      continue;
    }
    const style = savedStyle(row.term_key)!;
    const part: SavedStyle = {
      key: row.term_key,
      label: styleKindLabel(style) ?? term.label,
      description: term.description,
      saved_at: row.created_at,
    };
    place.parts.push(part);
    if (!place.categories.length) place.categories = term.categories;
  }
  for (const place of places.values()) {
    place.description = [
      place.intro,
      ...place.parts.map((p) => `${p.label}: ${p.description}`),
    ].filter(Boolean).join("\n\n");
  }
  return out;
}

/**
 * The reader's 나의 용어 사전, newest first, after an optional [change]. A
 * key the dictionary no longer explains stays in the table and out of the
 * list. Taking a place out takes its saved styles out with it.
 */
export async function savedTermsForUser(
  repository: SavedTermsRepository,
  userId: string,
  change?: SavedTermChange,
): Promise<GetMySavedTermsResponse> {
  // Like every signed-in endpoint, only an active account is answered.
  if (!await repository.accountActive(userId)) {
    throw new SoolgyulHttpError(403, "active_account_required");
  }
  if (change?.saved) {
    await readProducersOf(repository, [change.key]);
    if (glossaryTerm(change.key) === null) {
      throw new SoolgyulHttpError(400, "term_unknown");
    }
    await repository.save(userId, change.key);
  } else if (change) {
    await repository.remove(userId, change.key);
    if (change.key.startsWith(REGION)) {
      const under = (await repository.list(userId)).filter((row) =>
        `${REGION}${placeOf(row.term_key)?.key}` === change.key
      );
      for (const row of under) await repository.remove(userId, row.term_key);
    }
  }
  const rows = await repository.list(userId);
  await readProducersOf(repository, rows.map((row) => row.term_key));
  return { terms: listed(rows) };
}
