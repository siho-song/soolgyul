// Short-lived links to a support inquiry's photos for the administrator web
// (the contract's getAdminInquiryPhotos). The database checks that the
// caller is an admin and gives the photos' keys; the links are signed here.
import {
  allowedOrigin,
  answerBeforeWork,
  jsonResponse,
  readJsonBody,
  SoolgyulHttpError,
} from "../_shared/http.ts";
import { errorResponse } from "../_shared/errors.ts";
import { UUID_PATTERN } from "../_shared/contract.ts";
import {
  boundedFetch,
  callerHeaders,
  postgrestJson,
  serviceRoleHeaders,
} from "../_shared/supabase.ts";
import {
  consoleRefusal,
  consoleSetting,
  type Environment,
} from "../_shared/admin/console.ts";
import type {
  GetAdminInquiryPhotosRequest,
  GetAdminInquiryPhotosResponse,
} from "../_shared/contract/api.g.ts";

const BUCKET = "soolgyul-private";

/** How long a link opens the photo, in seconds. */
const LINK_SECONDS = 600;

function inquiryIdFrom(body: unknown): string {
  const id = body !== null && typeof body === "object"
    ? (body as Partial<GetAdminInquiryPhotosRequest>).inquiry_id as unknown
    : undefined;
  if (typeof id !== "string" || !UUID_PATTERN.test(id)) {
    throw new SoolgyulHttpError(404, "support_inquiry_not_found");
  }
  return id;
}

export async function handleAdminInquiryPhotos(
  request: Request,
  env: Environment = Deno.env.get,
  fetcher: typeof fetch = boundedFetch,
): Promise<Response> {
  if (request.headers.has("Origin") && allowedOrigin(request) === null) {
    return jsonResponse(request, 403, { error_code: "origin_rejected" });
  }
  const early = answerBeforeWork(request, ["POST"]);
  if (early !== null) return early;
  try {
    const setting = consoleSetting(request, env);
    const inquiryId = inquiryIdFrom(await readJsonBody(request));
    const keys = await postgrestJson<string[]>(
      fetcher,
      `${setting.url}/rest/v1/rpc/soolgyul_admin_support_inquiry_photo_keys`,
      {
        method: "POST",
        headers: callerHeaders(setting.anonKey, setting.authorization),
        body: JSON.stringify({ p_inquiry_id: inquiryId }),
      },
      consoleRefusal,
    );
    const answer: GetAdminInquiryPhotosResponse = { urls: [] };
    if (keys.length > 0) {
      const signed = await postgrestJson<
        Array<{ signedURL?: unknown; error?: unknown }>
      >(
        fetcher,
        `${setting.url}/storage/v1/object/sign/${BUCKET}`,
        {
          method: "POST",
          headers: serviceRoleHeaders(setting.serviceKey),
          body: JSON.stringify({ expiresIn: LINK_SECONDS, paths: keys }),
        },
        consoleRefusal,
      );
      // A photo gone from storage is left out.
      for (const link of signed) {
        if (typeof link.signedURL === "string" && !link.error) {
          answer.urls.push(encodeURI(`/storage/v1${link.signedURL}`));
        }
      }
    }
    return jsonResponse(request, 200, answer);
  } catch (error) {
    return errorResponse(request, error);
  }
}

if (import.meta.main) {
  Deno.serve((request) => handleAdminInquiryPhotos(request));
}
