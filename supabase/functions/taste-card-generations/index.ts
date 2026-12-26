// One record's card (contract createTasteCard): POST the answers, get the
// card or when to ask again. A visitor and a member are asked alike.
import {
  allowedOrigin,
  answerBeforeWork,
  jsonResponse,
  readJsonBody,
} from "../_shared/http.ts";
import { errorResponse } from "../_shared/errors.ts";
import { resolveCaller, type TasteCardAuthContext } from "../_shared/auth.ts";
import {
  createTasteCardResult,
  type TasteCardOrchestratorDependencies,
} from "../_shared/taste_card/service/orchestrator.ts";
import {
  clientAddressDigest,
  tasteCardDependenciesFromEnv,
} from "../_shared/taste_card/service/dependencies.ts";
import {
  adCampaignOf,
  parseCreateTasteCardResultRequest,
} from "../_shared/taste_card/service/serialization.ts";
import { serveWithLiveDictionary } from "../_shared/record_reading/dictionary/help_live.ts";
import type { CreateTasteCardResponse } from "../_shared/contract/api.g.ts";

export async function handleTasteCardGenerationRequest(
  request: Request,
  dependencies?: TasteCardOrchestratorDependencies,
  resolveAuth: (request: Request) => Promise<TasteCardAuthContext | null> =
    resolveCaller,
): Promise<Response> {
  const early = answerBeforeWork(request, ["POST"]);
  if (early !== null) return early;
  try {
    const resolved = dependencies ?? tasteCardDependenciesFromEnv();
    const [body, auth, addressDigest] = await Promise.all([
      readJsonBody(request),
      resolveAuth(request),
      clientAddressDigest(request),
    ]);
    const result: CreateTasteCardResponse = await createTasteCardResult(
      resolved,
      parseCreateTasteCardResultRequest(body),
      auth,
      addressDigest,
      adCampaignOf(body),
      allowedOrigin(request) !== null,
    );
    return jsonResponse(request, 200, result);
  } catch (error) {
    return errorResponse(request, error);
  }
}

if (import.meta.main) {
  serveWithLiveDictionary((request) =>
    handleTasteCardGenerationRequest(request)
  );
}
