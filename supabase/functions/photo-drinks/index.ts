import {
  answerBeforeWork,
  jsonResponse,
  readJsonBody,
  SoolgyulHttpError,
} from "../_shared/http.ts";
import { errorResponse } from "../_shared/errors.ts";
import {
  resolveCallerBySignature,
  type TasteCardAuthContext,
} from "../_shared/auth.ts";
import { serviceRoleEnv } from "../_shared/supabase.ts";
import {
  type PhotoDrinkCatalog,
  SupabasePhotoDrinkCatalog,
} from "../_shared/photo_drinks/catalog.ts";
import {
  AnthropicPhotoDrinkModel,
  type PhotoDrinkModel,
  PhotoDrinkModelUnavailable,
  type PhotoKind,
  type ReadLine,
} from "../_shared/photo_drinks/model.ts";
import {
  findPhotoDrinks,
  type PhotoDrink,
} from "../_shared/photo_drinks/service.ts";
import type {
  FindDrinksOnPhotoRequest,
  FindDrinksOnPhotoResponse,
} from "../_shared/contract/api.g.ts";

/**
 * The contract's limits on a photo's lines. A long menu reads as 300 lines;
 * a cart screenshot as 40 to 60.
 */
const MAX_LINES = 400;
const MAX_LINE_LENGTH = 200;
const MAX_BODY_BYTES = 120 * 1024;

function linesFrom(body: unknown): ReadLine[] {
  const lines = body && typeof body === "object"
    ? (body as Partial<FindDrinksOnPhotoRequest>).lines as unknown
    : undefined;
  if (!Array.isArray(lines) || lines.length === 0 || lines.length > MAX_LINES) {
    throw new SoolgyulHttpError(400, "lines_invalid");
  }
  return lines.map((line) => {
    const { text, left, top } = line && typeof line === "object"
      ? line as Record<string, unknown>
      : {};
    if (
      typeof text !== "string" || text.length > MAX_LINE_LENGTH ||
      !isPlace(left) || !isPlace(top)
    ) {
      throw new SoolgyulHttpError(400, "lines_invalid");
    }
    return { text, left, top };
  });
}

function kindFrom(body: unknown): PhotoKind {
  const kind = body && typeof body === "object"
    ? (body as Partial<FindDrinksOnPhotoRequest>).kind as unknown
    : undefined;
  if (kind !== "menu" && kind !== "cart") {
    throw new SoolgyulHttpError(400, "kind_invalid");
  }
  return kind;
}

function isPlace(value: unknown): value is number {
  return typeof value === "number" && value >= 0 && value <= 1;
}

function catalogFromEnv(): PhotoDrinkCatalog {
  const { url, key } = serviceRoleEnv();
  return new SupabasePhotoDrinkCatalog(url, key);
}

function modelFromEnv(): PhotoDrinkModel {
  const key = Deno.env.get("ANTHROPIC_API_KEY") ?? "";
  if (!key) throw new SoolgyulHttpError(503, "service_configuration_missing");
  return new AnthropicPhotoDrinkModel(key);
}

/**
 * The contract's answer from the drinks a photo names: the catalog drinks
 * found, in the order listed and each once, and the names nothing sure was
 * found for, each once.
 */
async function answerOf(
  catalog: PhotoDrinkCatalog,
  named: readonly PhotoDrink[],
): Promise<FindDrinksOnPhotoResponse> {
  const ids = named.flatMap(({ drink }) => drink ? [drink.id] : []);
  const missed = [
    ...new Set(
      named.flatMap(({ name, drink }) =>
        drink === null && name.trim() ? [name.trim()] : []
      ),
    ),
  ];
  return { found: await catalog.drinks(ids), missed };
}

/**
 * Tells a signed-in member which catalog drinks a photo of a list of them
 * names (a menu shot at a bar, a shopping app's cart), from the lines the
 * phone read off it and what kind of list the member said it is. The lines
 * go to the model and are kept nowhere.
 */
export async function handlePhotoDrinksRequest(
  request: Request,
  catalog?: PhotoDrinkCatalog,
  model?: PhotoDrinkModel,
  // The answer is catalog drinks, nothing of the member's: the session is
  // told by its signature.
  resolveAuth: (request: Request) => Promise<TasteCardAuthContext | null> =
    resolveCallerBySignature,
): Promise<Response> {
  const early = answerBeforeWork(request, ["POST"]);
  if (early !== null) return early;
  try {
    const auth = await resolveAuth(request);
    if (auth === null) {
      throw new SoolgyulHttpError(401, "authorization_required");
    }
    const body = await readJsonBody(request, MAX_BODY_BYTES);
    const lines = linesFrom(body);
    const kind = kindFrom(body);
    const started = Date.now();
    let found;
    try {
      found = await findPhotoDrinks(
        catalog ?? catalogFromEnv(),
        model ?? modelFromEnv(),
        lines,
        kind,
      );
    } catch (error) {
      if (error instanceof PhotoDrinkModelUnavailable) {
        throw new SoolgyulHttpError(503, "photo_drinks_unavailable");
      }
      throw error;
    }
    console.log(JSON.stringify({
      event: "photo_drinks",
      kind,
      ms: Date.now() - started,
      ...found.trace,
    }));
    const answer = await answerOf(catalog ?? catalogFromEnv(), found.drinks);
    return jsonResponse(request, 200, answer);
  } catch (error) {
    return errorResponse(request, error);
  }
}

if (import.meta.main) {
  Deno.serve((request) => handlePhotoDrinksRequest(request));
}
