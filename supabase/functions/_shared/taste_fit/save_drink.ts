/**
 * Saving a drink to 저장한 술 with the verdict its fit page shows now, judged
 * here: the app sends only the drink. The badge is kept beside the saved
 * drink so the verdicts can later be checked against what the member
 * answered when they recorded the same bottle.
 */
import { SoolgyulHttpError } from "../http.ts";
import {
  callRpc,
  DatabaseError,
  type ServiceRest,
  serviceRest,
} from "../database/service_rest.ts";
import { boundedFetch } from "../supabase.ts";
import type { TasteFitBadge } from "../contract/api.g.ts";
import type { TasteFitRepository } from "./repository.ts";
import { fitOfBottlesForUser } from "./service.ts";

export interface SavedDrinksRepository {
  /** Saving a saved drink again keeps its first day and badge. */
  save(
    userId: string,
    drinkId: string,
    badge: TasteFitBadge | null,
  ): Promise<void>;
}

export class SupabaseSavedDrinksRepository implements SavedDrinksRepository {
  private readonly rest: ServiceRest;

  constructor(
    supabaseUrl: string,
    serviceRoleKey: string,
    fetchImpl: typeof fetch = boundedFetch,
  ) {
    this.rest = serviceRest(supabaseUrl, serviceRoleKey, fetchImpl);
  }

  async save(
    userId: string,
    drinkId: string,
    badge: TasteFitBadge | null,
  ): Promise<void> {
    try {
      await callRpc(this.rest, "soolgyul_save_drink_for", {
        p_user_id: userId,
        p_drink_id: drinkId,
        p_fit_badge: badge,
      });
    } catch (error) {
      if (error instanceof DatabaseError && error.code === "P0002") {
        throw new SoolgyulHttpError(404, "drink_not_found");
      }
      if (error instanceof DatabaseError && error.code === "42501") {
        throw new SoolgyulHttpError(403, "active_account_required");
      }
      throw error;
    }
  }
}

/**
 * Saves [drinkId] for [userId] with the badge the fit page shows for it now;
 * none for a member without a card to judge by, and none for a guess, which
 * is no verdict to check later.
 */
export async function saveDrinkForUser(
  fit: TasteFitRepository,
  saved: SavedDrinksRepository,
  userId: string,
  drinkId: string,
): Promise<void> {
  const answer = await fitOfBottlesForUser(fit, userId, [drinkId]);
  const [verdict] = answer.verdicts;
  const badge = answer.has_cards && !verdict.guessed ? verdict.badge : null;
  await saved.save(userId, drinkId, badge);
}
