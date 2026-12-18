/**
 * The share card of a drink the member recommends (with their own record of it
 * when they have one), drawn as a lyric card: the bottle, its kind and place,
 * the labelled rows (aromas, taste levels, price band, and the kind's own
 * grapes, casks or ingredients) and
 * the colour of the look they chose. The words in the middle are only what the
 * sender writes for a share. Never the price paid, where it was bought, when,
 * or who they drank with and where (none of it is read).
 */
import { SoolgyulHttpError } from "../http.ts";
import { UUID_PATTERN } from "../contract.ts";
import type {
  Drink,
  ShareCard,
  ShareCardLevel,
  ShareCardRow,
} from "../contract/api.g.ts";
import type { RecordReading } from "../record_reading/read_record.ts";
import type { FriendParts } from "./notes.ts";
import { aromaName } from "../record_reading/dictionary/aromas.ts";
import type { SharedTastingNote } from "./store.ts";
import { noteDetail, placeShortOf } from "./note_detail.ts";
import {
  catalogLevelOf,
  type GaugeAxis,
} from "../record_reading/facts/facts.ts";
import { gaugeSheet } from "../record_reading/record/questionnaire.ts";
import { shownLevels } from "../taste_fit/service.ts";
import { type FeatureFacts, featureRow } from "./share_feature.ts";
import { revisitOf } from "./revisit.ts";
import { draftFor } from "./share_drafts.ts";
import { kindTone, shareTone, shareTones } from "./share_tone.ts";

/** How many taste words the card names. */
const KEYWORDS_MAX = 3;

const refuse = (status: number, code: string) =>
  new SoolgyulHttpError(status, code);

/** A strength as the app writes it: whole numbers drop the decimal. */
export function abvLabel(abv: number | null): string | null {
  return abv === null || !(abv > 0) ? null : `${abv}%`;
}

const joined = (parts: readonly (string | null | undefined)[]) =>
  parts.filter((part): part is string => !!part).join(" · ");

/**
 * The card for [recordId] (only the member's own) or, with [drinkId] alone, for
 * a drink the member recommends without having recorded it.
 */
export async function shareCard(
  { store, fit }: FriendParts,
  userId: string,
  rawRecordId: unknown,
  drinkId: unknown = null,
): Promise<ShareCard> {
  const valid = (id: unknown) =>
    typeof id === "string" && UUID_PATTERN.test(id);
  if (rawRecordId === null && drinkId !== null && valid(drinkId)) {
    const [drinks, catalog, price] = await Promise.all([
      store.drinks([drinkId as string]),
      drinkCatalog(fit, drinkId as string),
      store.suggestedPrice(drinkId as string),
    ]);
    if (!drinks.length) throw refuse(404, "drink_not_found");
    return {
      ...bottleCard(drinks[0], catalog, price),
      draft: draftFor(drinks[0]),
    };
  }
  if (!valid(rawRecordId)) throw refuse(400, "note_invalid");
  const recordId = rawRecordId as string;
  // Only the member's own record: another's, or none, is not found.
  const own = await store.ownRecordLine(userId, recordId);
  if (!own) throw refuse(404, "record_not_found");
  const [drinks, records, written, catalog, price] = await Promise.all([
    store.drinks([own.drink_id]),
    store.recordsById([recordId]),
    store.tastingNotes([recordId]),
    drinkCatalog(fit, own.drink_id),
    store.suggestedPrice(own.drink_id),
  ]);
  const drink = drinks[0];
  // A bottle taken out of the catalog since has no card to draw.
  if (!drink) throw refuse(404, "record_not_found");
  const card = recordCard(drink, recordId, {
    reading: records[0]?.reading ?? null,
    written: written.get(recordId),
    ...catalog,
    price,
  });
  // The draft belongs to this composer read only: a share never stores it.
  return { ...card, draft: draftFor(drink) };
}

/** A drink's taste words and levels as the catalog gives them. */
export type DrinkCatalog = {
  words: string[];
  levels: Record<string, number>;
  /** The row after 가격대 for the drink's kind (품종, 숙성 or 원료); null when none. */
  feature: ShareCardRow | null;
};

/** What a record's card is made from; each part may be missing. */
export type CardSources = {
  reading: RecordReading | null;
  written: SharedTastingNote | undefined;
  /** The drink's own taste words, after the record's own. */
  words: readonly string[];
  /** The catalog's levels of the drink, by dimension. */
  levels: Readonly<Record<string, number>>;
  /** The drink's own kind row (품종, 숙성 or 원료), after 가격대. */
  feature?: ShareCardRow | null;
  /** The drink's suggested price in won. */
  price: number | null;
};

/** The price band a price falls in ("5~10만원"); null when no price is set. */
export function priceBand(won: number | null): string | null {
  if (won === null || !(won > 0)) return null;
  const band = won < 10_000
    ? "1만원 미만"
    : won < 50_000
    ? "1~5만원"
    : won < 100_000
    ? "5~10만원"
    : won < 200_000
    ? "10~20만원"
    : won < 500_000
    ? "20~50만원"
    : "50만원 이상";
  return band;
}

/** The three taste gauges a card shows for a drink's kind, in order. */
function keyAxes(drink: Drink): GaugeAxis[] {
  if (drink.category_key === "whisky") return ["sweetness", "body", "peat"];
  if (drink.category_key === "wine" && drink.style_key === "red_wine") {
    return ["body", "acidity", "tannin"];
  }
  return ["sweetness", "acidity", "body"];
}

/**
 * The 맛 levels: each key gauge of the kind (named as the kind's gauge sheet
 * names it) at the sender's own answer when the record has one, else at the
 * catalog's level for the drink; a gauge with neither is left out.
 */
function tasteLevels(
  drink: Drink,
  answers: RecordReading["answers"] | undefined,
  catalog: Readonly<Record<string, number>>,
): ShareCardLevel[] {
  const sheet = gaugeSheet(drink.category_key, drink.style_key ?? null);
  const rows = [...sheet.palate, ...sheet.finish];
  return keyAxes(drink).flatMap((axis) => {
    const row = rows.find((candidate) => candidate.axis === axis);
    if (!row) return [];
    const answered = answers?.gauges.find((gauge) => gauge.axis === axis);
    const dimension = catalogLevelOf(axis);
    const stored = dimension === null ? undefined : catalog[dimension];
    const level = answered && !answered.stepless
      ? answered.level
      : typeof stored === "number"
      ? Math.round(stored)
      : null;
    return level === null ? [] : [{
      label: row.label,
      level: Math.min(5, Math.max(1, level)),
    }];
  });
}

/**
 * The rows over the soolgyul mark: 향, 맛, 가격대 and the kind's own row
 * (품종, 숙성 or 원료), each left out when unknown. The card recommends the drink, so nothing of the sender's own
 * evening (what they ate with it, how they drank it) is on it.
 */
function detailRows(
  words: readonly string[],
  levels: readonly ShareCardLevel[],
  price: number | null,
  feature: ShareCardRow | null | undefined,
): ShareCardRow[] {
  const aromas = [...new Set(words)].slice(0, KEYWORDS_MAX).join(" · ");
  const band = priceBand(price);
  const rows: (ShareCardRow | null)[] = [
    aromas ? { label: "향", text: aromas } : null,
    levels.length ? { label: "맛", levels: [...levels] } : null,
    band ? { label: "가격대", text: band } : null,
    feature ?? null,
  ];
  return rows.filter((row): row is ShareCardRow => row !== null);
}

/** The card of one record of [drink], whoever asks: nothing private is read into it. */
export function recordCard(
  drink: Drink,
  recordId: string,
  { reading, written: note, words, levels, price, feature }: CardSources,
): ShareCard {
  const detail = noteDetail(drink, { reading, written: note });
  const own = (detail.aromas ?? []).map((aroma) => aroma.label);
  const { revisit } = revisitOf(reading?.answers.revisit);
  const rating = note?.rating ?? null;
  const tone = shareTone(detail.appearance?.color_swatch, drink);
  return {
    record_id: recordId,
    drink_id: drink.id,
    name: drink.name,
    ...(drink.photo_url ? { photo_url: drink.photo_url } : {}),
    line: joined([drink.style_label, abvLabel(drink.abv)]),
    ...(detail.place_short ? { place: detail.place_short } : {}),
    details: detailRows(
      [...own, ...words],
      tasteLevels(drink, reading?.answers, levels),
      price,
      feature,
    ),
    tone,
    tones: shareTones(tone),
    ...(rating === null ? {} : { rating }),
    ...(revisit ? { revisit } : {}),
  };
}

/**
 * What the catalog says of a drink for its card: its own taste words (nose
 * first, then palate and finish, each named by the dictionary) and the levels
 * its page shows.
 */
export async function drinkCatalog(
  fit: FriendParts["fit"],
  drinkId: string,
): Promise<DrinkCatalog> {
  const product = (await fit.loadProducts([drinkId]))[0];
  const rank = (section: string) => section === "aroma" ? 0 : 1;
  const words = [...(product?.bottle.tags ?? [])]
    .sort((a, b) => rank(a.section) - rank(b.section))
    .flatMap((tag) => aromaName(tag.key) ?? []);
  return {
    words,
    levels: product ? shownLevels(product) : {},
    feature: product ? featureRow(featureFactsOf(product)) : null,
  };
}

/** The catalog fields of a loaded product that the kind row reads. */
function featureFactsOf(
  product: Awaited<ReturnType<FriendParts["fit"]["loadProducts"]>>[number],
): FeatureFacts {
  return {
    category_key: product.category_key,
    grape_keys: product.product?.grapeVarietyKeys ?? [],
    grape_shares: product.grape_shares ?? {},
    process_keys: product.bottle.processes ?? [],
    ingredient_keys: product.bottle.ingredients ?? [],
  };
}

/** The card of a bottle shared without a record: its kind, place, own taste words and price band. */
export function bottleCard(
  drink: Drink,
  { words, levels, feature }: DrinkCatalog,
  price: number | null,
): ShareCard {
  const place = placeShortOf(drink, null);
  return {
    drink_id: drink.id,
    name: drink.name,
    ...(drink.photo_url ? { photo_url: drink.photo_url } : {}),
    line: joined([drink.style_label, abvLabel(drink.abv)]),
    ...(place ? { place } : {}),
    details: detailRows(
      words,
      tasteLevels(drink, undefined, levels),
      price,
      feature,
    ),
    tone: kindTone(drink),
    tones: shareTones(kindTone(drink)),
  };
}
