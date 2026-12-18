/**
 * The catalog's rows of a published bottle: its item and its tasting profile.
 * The card, the records read for 나에게 맞는 술 찾기, and the
 * bottles 맞는 술 찾기 is asked about all read a bottle here, so they read the
 * same columns of the same rows.
 */
import type { ServiceRest } from "./service_rest.ts";
import {
  type HouseSpread,
  makingGroupOf,
  type ProducerStyleRow,
  rememberHouseSpreads,
  setProducerStyles,
} from "../record_reading/dictionary/dictionary.ts";

/** The nine 1–5 level columns of a tasting profile. */
export const TASTING_LEVEL_COLUMNS = [
  "sweetness",
  "acidity",
  "bitterness",
  "astringency",
  "body",
  "carbonation",
  "aroma_intensity",
  "finish_length",
  "finish_character",
] as const;

const ITEM_COLUMNS = "id,name_ko,name_en,abv_percent,region_key,style_key," +
  "ingredient_keys,production_process_keys,grape_variety_keys,grape_shares," +
  "vintage_year,age_statement_years," +
  "category:alcohol_categories(category_key)," +
  "producer:producers(producer_key,name_ko,name_en," +
  "styles:producer_styles(category_key,name_ko,name_en,style,making))";
const PROFILE_COLUMNS = "alcohol_item_id,aroma_tags,palate_tags,finish_tags," +
  TASTING_LEVEL_COLUMNS.join(",") + ",level_sources";

type Row = Record<string, unknown>;

export type BottleRows = {
  /** The `alcohol_items` row with its category and producer. */
  item: Row;
  /** The `alcohol_tasting_profiles` row, or null for a bottle nobody profiled. */
  profile: Row | null;
};

/** How long the counts of house styles are kept before they are read again. */
const SPREADS_KEPT_MS = 10 * 60 * 1000;
let spreadsReadAt = -Infinity;

/** The counts of house styles across all producers, read again when they are old. */
async function readHouseSpreads(rest: ServiceRest): Promise<void> {
  if (Date.now() - spreadsReadAt < SPREADS_KEPT_MS) return;
  rememberHouseSpreads(
    await rest<HouseSpread[]>(
      "producer_style_spreads?select=category_key,axis,high,low,all_count",
    ),
  );
  spreadsReadAt = Date.now();
}

/**
 * Hands a bottle's producer rows to the dictionary, which the card and the
 * fit check ask, and leaves the item as it was without them.
 */
function takeProducerStyles(item: Row) {
  const producer = item.producer as Row | null | undefined;
  if (!producer || typeof producer.producer_key !== "string") return;
  if (!Array.isArray(producer.styles)) return;
  const styles = producer.styles as Omit<
    ProducerStyleRow,
    "producer_key"
  >[];
  delete producer.styles;
  setProducerStyles(producer.producer_key, styles);
}

/**
 * Gives the bottle the ways its producer makes all its wines of the drink or
 * of the bottle's kind (La Rioja Alta's reds age in American oak), where the
 * bottle states nothing of that kind of making itself: what the bottle says
 * of its own making wins. Reads the producer rows before they go to the
 * dictionary.
 */
function takeProducerMaking(item: Row) {
  const producer = item.producer as Row | null | undefined;
  if (!producer || !Array.isArray(producer.styles)) return;
  const drink = (item.category as Row | null | undefined)?.category_key;
  if (typeof drink !== "string") return;
  const style = (producer.styles as Row[]).find((s) =>
    s.category_key === drink
  );
  const making = style?.making as
    | Record<string, Record<string, unknown>>
    | undefined;
  if (!making) return;
  const own = Array.isArray(item.production_process_keys)
    ? item.production_process_keys as string[]
    : [];
  const stated = new Set(
    own.map((key) => makingGroupOf(drink, key)).filter((g) => g !== null),
  );
  const scopes = [
    "all",
    ...(typeof item.style_key === "string" ? [item.style_key] : []),
  ];
  const taken = scopes
    .flatMap((scope) => Object.keys(making[scope] ?? {}))
    .filter((key, i, all) => {
      const group = makingGroupOf(drink, key);
      return all.indexOf(key) === i && group !== null && !stated.has(group) &&
        !own.includes(key);
    });
  if (taken.length) item.production_process_keys = [...own, ...taken];
}

/** Hands these producers' rows to the dictionary, for what asks of a producer without a bottle (a saved term). */
export async function readProducerStyles(
  rest: ServiceRest,
  producerKeys: readonly string[],
): Promise<void> {
  const keys = [...new Set(producerKeys)];
  for (let from = 0; from < keys.length; from += IDS_PER_QUERY) {
    const list = keys.slice(from, from + IDS_PER_QUERY)
      .map((k) => `"${encodeURIComponent(k)}"`).join(",");
    const rows = await rest<Row[]>(
      `producers?producer_key=in.(${list})` +
        "&select=producer_key,styles:producer_styles(category_key,name_ko,name_en,style)",
    );
    const found = new Set<string>();
    for (const row of rows) {
      found.add(row.producer_key as string);
      takeProducerStyles({ producer: row });
    }
    for (const key of keys) if (!found.has(key)) setProducerStyles(key, []);
  }
}

/** How many ids one `in.(…)` filter carries, so the address stays short. */
const IDS_PER_QUERY = 100;

/** The published bottles among these ids, by id. An unpublished or unknown id is left out. */
export async function readPublishedBottles(
  rest: ServiceRest,
  itemIds: readonly string[],
): Promise<Map<string, BottleRows>> {
  const ids = [...new Set(itemIds)];
  const bottles = new Map<string, BottleRows>();
  if (ids.length) await readHouseSpreads(rest);
  for (let from = 0; from < ids.length; from += IDS_PER_QUERY) {
    const list = `in.(${
      ids.slice(from, from + IDS_PER_QUERY).map(encodeURIComponent).join(",")
    })`;
    const [items, profiles] = await Promise.all([
      rest<Row[]>(
        `alcohol_items?id=${list}&publish_status=eq.published` +
          `&select=${ITEM_COLUMNS}`,
      ),
      rest<Row[]>(
        `alcohol_tasting_profiles?alcohol_item_id=${list}` +
          `&select=${PROFILE_COLUMNS}`,
      ),
    ]);
    const profileOf = new Map<unknown, Row>();
    for (const row of profiles) {
      if (!profileOf.has(row.alcohol_item_id)) {
        profileOf.set(row.alcohol_item_id, row);
      }
    }
    for (const item of items) {
      if (typeof item.id !== "string") continue;
      takeProducerMaking(item);
      takeProducerStyles(item);
      bottles.set(item.id, { item, profile: profileOf.get(item.id) ?? null });
    }
  }
  return bottles;
}

/** The ABV collected for one year of a wine, from the vintage row under it; null when none. */
export async function readVintageAbv(
  rest: ServiceRest,
  wineItemId: string,
  vintageYear: number,
): Promise<number | null> {
  const rows = await rest<Row[]>(
    `alcohol_items?wine_item_id=eq.${encodeURIComponent(wineItemId)}` +
      `&vintage_year=eq.${vintageYear}&select=abv_percent&limit=1`,
  );
  const abv = rows[0]?.abv_percent;
  return typeof abv === "number" ? abv : null;
}
