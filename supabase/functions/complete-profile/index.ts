import {
  answerBeforeWork,
  jsonResponse,
  readJsonBody,
} from "../_shared/http.ts";
import { errorResponse } from "../_shared/errors.ts";
import {
  type EdgeAuthContext,
  requireSignedIn,
  resolveProfileCaller,
} from "../_shared/auth.ts";
import {
  checkNickname,
  completeProfile,
  profileRepositoryFromRequest,
} from "../_shared/profile/complete_profile.ts";
import { parseCompleteProfileRequest } from "../_shared/contract.ts";
import type { ProfileRepository } from "../_shared/profile/repository.ts";

export async function handleCompleteProfileRequest(
  request: Request,
  repository?: Pick<
    ProfileRepository,
    "getStatus" | "upsertProfile" | "nicknameAvailable"
  >,
  resolveAuth: (request: Request) => Promise<EdgeAuthContext | null> =
    resolveProfileCaller,
): Promise<Response> {
  const early = answerBeforeWork(request, ["GET", "POST"]);
  if (early !== null) return early;
  try {
    const auth = requireSignedIn(await resolveAuth(request));
    const activeRepository = repository ??
      profileRepositoryFromRequest(request);
    const url = new URL(request.url);
    // GET /nickname?nickname=: whether the nickname is free, for the screen that asks for one.
    if (
      request.method === "GET" &&
      url.pathname.replace(/\/$/, "").endsWith("/nickname")
    ) {
      return jsonResponse(
        request,
        200,
        await checkNickname(
          activeRepository,
          url.searchParams.get("nickname"),
        ),
      );
    }
    if (request.method === "GET") {
      return jsonResponse(
        request,
        200,
        await activeRepository.getStatus(),
      );
    }
    const body = await readJsonBody(request);
    const status = await completeProfile(
      activeRepository,
      auth,
      parseCompleteProfileRequest(body),
    );
    return jsonResponse(request, 200, status);
  } catch (error) {
    return errorResponse(request, error);
  }
}

if (import.meta.main) {
  Deno.serve((request) => handleCompleteProfileRequest(request));
}
