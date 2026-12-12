// Saves a drink to the signed-in member's 저장한 술 (the contract's
// saveMyDrink), with the verdict its fit page shows now, judged here.
import {
  answerBeforeWork,
  corsHeaders,
  readJsonBody,
  SoolgyulHttpError,
} from "../_shared/http.ts";
import { errorResponse } from "../_shared/errors.ts";
import { UUID_PATTERN } from "../_shared/contract.ts";
import {
  requireSignedIn,
  resolveCaller,
  type TasteCardAuthContext,
} from "../_shared/auth.ts";
import { serviceRoleEnv } from "../_shared/supabase.ts";
import {
  SupabaseTasteFitRepository,
  type TasteFitRepository,
} from "../_shared/taste_fit/repository.ts";
import {
  type SavedDrinksRepository,
  saveDrinkForUser,
  SupabaseSavedDrinksRepository,
} from "../_shared/taste_fit/save_drink.ts";
import { serveWithLiveDictionary } from "../_shared/record_reading/dictionary/help_live.ts";
import type { SaveMyDrinkRequest } from "../_shared/contract/api.g.ts";

function drinkIdFrom(body: unknown): string {
  const id = body && typeof body === "object"
    ? (body as Partial<SaveMyDrinkRequest>).drink_id as unknown
    : undefined;
  if (typeof id !== "string" || !UUID_PATTERN.test(id)) {
    throw new SoolgyulHttpError(404, "drink_not_found");
  }
  return id;
}

type Repositories = { fit: TasteFitRepository; saved: SavedDrinksRepository };

function repositoriesFromEnv(): Repositories {
  const { url, key } = serviceRoleEnv();
  return {
    fit: new SupabaseTasteFitRepository(url, key),
    saved: new SupabaseSavedDrinksRepository(url, key),
  };
}

export async function handleSaveDrinkRequest(
  request: Request,
  repositories?: Repositories,
  resolveAuth: (request: Request) => Promise<TasteCardAuthContext | null> =
    resolveCaller,
): Promise<Response> {
  const early = answerBeforeWork(request, ["POST"]);
  if (early !== null) return early;
  try {
    const auth = requireSignedIn(await resolveAuth(request));
    const drinkId = drinkIdFrom(await readJsonBody(request));
    const { fit, saved } = repositories ?? repositoriesFromEnv();
    await saveDrinkForUser(fit, saved, auth.user_id, drinkId);
    return new Response(null, { status: 204, headers: corsHeaders(request) });
  } catch (error) {
    return errorResponse(request, error);
  }
}

if (import.meta.main) {
  serveWithLiveDictionary((request) => handleSaveDrinkRequest(request));
}
