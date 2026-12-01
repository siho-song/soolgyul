/**
 * Keeping a camera or album list on 최근 스캔한 술: the app sends every drink
 * the list holds, in the order found, and the drinks kept are those the fit
 * check, run here, shows with a face. A member without a card keeps none.
 */
import { SoolgyulHttpError } from "../http.ts";
import {
  callRpc,
  DatabaseError,
  type ServiceRest,
  serviceRest,
} from "../database/service_rest.ts";
import { boundedFetch } from "../supabase.ts";
import type { FitJudgmentSource } from "../contract/api.g.ts";
import type { TasteFitRepository } from "./repository.ts";
import { fitOfBottlesForUser } from "./service.ts";

export interface FitJudgmentsRepository {
  /**
   * Keeps [drinkIds] as a new judgment, or as [judgmentId]'s grown list; the
   * judgment's id, `null` when none of them could be kept.
   */
  keep(
    userId: string,
    source: FitJudgmentSource,
    drinkIds: readonly string[],
    judgmentId: string | null,
  ): Promise<string | null>;
}

export class SupabaseFitJudgmentsRepository implements FitJudgmentsRepository {
  private readonly rest: ServiceRest;

  constructor(
    supabaseUrl: string,
    serviceRoleKey: string,
    fetchImpl: typeof fetch = boundedFetch,
  ) {
    this.rest = serviceRest(supabaseUrl, serviceRoleKey, fetchImpl);
  }

  async keep(
    userId: string,
    source: FitJudgmentSource,
    drinkIds: readonly string[],
    judgmentId: string | null,
  ): Promise<string | null> {
    try {
      return await callRpc<string | null>(
        this.rest,
        "soolgyul_keep_fit_judgment_for",
        {
          p_user_id: userId,
          p_source: source,
          p_drink_ids: drinkIds,
          p_judgment_id: judgmentId,
        },
      );
    } catch (error) {
      if (error instanceof DatabaseError && error.code === "P0002") {
        throw new SoolgyulHttpError(404, "judgment_not_found");
      }
      if (error instanceof DatabaseError && error.code === "42501") {
        throw new SoolgyulHttpError(403, "active_account_required");
      }
      if (error instanceof DatabaseError && error.code === "22023") {
        throw new SoolgyulHttpError(400, "judgment_source_invalid");
      }
      throw error;
    }
  }
}

/**
 * Keeps, of [drinkIds] (the list in the order found), the drinks the fit
 * check shows for [userId]; nothing for a member without a card.
 */
export async function keepFitJudgmentForUser(
  fit: TasteFitRepository,
  judgments: FitJudgmentsRepository,
  userId: string,
  source: FitJudgmentSource,
  drinkIds: readonly string[],
  judgmentId: string | null,
): Promise<string | null> {
  const answer = await fitOfBottlesForUser(fit, userId, drinkIds);
  const shown = answer.verdicts.filter((verdict) => verdict.shown).map((
    verdict,
  ) => verdict.drink_id);
  if (shown.length === 0) return null;
  return await judgments.keep(userId, source, shown, judgmentId);
}
