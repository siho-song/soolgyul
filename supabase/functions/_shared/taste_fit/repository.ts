import { readAccount } from "../database/accounts.ts";
import { readPublishedBottles } from "../database/bottles.ts";
import { type ServiceRest, serviceRest } from "../database/service_rest.ts";
import { boundedFetch } from "../supabase.ts";
import { loadRecordReadings } from "../record_reading/load_record_readings.ts";
import { displayLevelEstimates } from "../record_reading/facts/level_sources.ts";
import { stringsOf } from "../json.ts";
import { bottleFacts } from "../record_reading/bottle.ts";
import { catalogProduct } from "../record_reading/record/record_builder.ts";
import type { SensoryProduct } from "../record_reading/record/sensory_record.ts";
import type { FitBottle } from "./fit_bottle.ts";
import type { RecordForFit } from "./preferences_from_records.ts";

/**
 * Reads for the fit check, with the service role: the reader's records as
 * they were answered (never what a card stored) and the candidates' tasting
 * profiles.
 */
export type TasteFitProductRow = {
  id: string;
  /** The bottle as the verdict reads it, the same reading as a recorded bottle's. */
  bottle: FitBottle;
  category_key: string | null;
  /** The stored levels, for the gauges the detail screen draws. */
  levels: Record<string, number>;
  /** Legacy gauges for display only. Never part of the product or its verdict. */
  displayEstimates?: Record<string, number>;
  /** The bottle as every feature reads a catalog row: its maker, grapes, place and making, for the detail screen's facts. */
  product: SensoryProduct;
  /** Each grape's share of the blend, by key (the card orders grapes by it). */
  grape_shares?: Record<string, number>;
};

/** Whether the reader's account is active, and their display name (null before the profile is complete). */
export type TasteFitReader = { active: boolean; display_name: string | null };

export interface TasteFitRepository {
  loadReader(userId: string): Promise<TasteFitReader>;
  /** The reader's records as answered, read from the answers and today's catalog. */
  loadRecords(userId: string): Promise<RecordForFit[]>;
  loadProducts(productIds: readonly string[]): Promise<TasteFitProductRow[]>;
}

export class SupabaseTasteFitRepository implements TasteFitRepository {
  private readonly rest: ServiceRest;

  constructor(
    supabaseUrl: string,
    serviceRoleKey: string,
    fetchImpl: typeof fetch = boundedFetch,
  ) {
    this.rest = serviceRest(supabaseUrl, serviceRoleKey, fetchImpl);
  }

  loadReader(userId: string): Promise<TasteFitReader> {
    return readAccount(this.rest, userId);
  }

  async loadRecords(userId: string): Promise<RecordForFit[]> {
    const records = await loadRecordReadings(this.rest, userId);
    // A record that cannot be read says nothing.
    return records.flatMap(({ reading }) => reading ? [reading] : []);
  }

  async loadProducts(
    productIds: readonly string[],
  ): Promise<TasteFitProductRow[]> {
    const bottles = await readPublishedBottles(this.rest, productIds, {
      includeDisplayEstimates: true,
    });
    return [...bottles.values()].map(({ item, profile }) =>
      productRow(item, profile)
    );
  }
}

/** One published bottle's rows as the fit check reads them. */
export function productRow(
  item: Record<string, unknown>,
  profile: Record<string, unknown> | null,
): TasteFitProductRow {
  const product = catalogProduct(item, profile);
  return {
    id: String(item.id),
    bottle: bottleFacts(product),
    category_key: product.category,
    levels: { ...product.levels },
    displayEstimates: displayLevelEstimates(
      profile,
      stringsOf(item.fit_review_fields),
    ),
    product,
    grape_shares: Object.fromEntries(
      Object.entries(product.wine?.shares ?? {}).filter(
        ([, [low, high]]) => low === high,
      ).map(([key, [value]]) => [key, value]),
    ),
  };
}
