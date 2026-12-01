// A post's photos in the administrator web (the contract's
// startAdminPhotoUpload, deleteAdminArticlePhoto and discardAdminPhotoUpload):
// where a new photo's bytes go, a signed upload for a key the database hands
// out, taking a photo off its post with its stored file, and removing an
// upload that was never added. The database decides whether the caller may
// change the post.
import {
  allowedOrigin,
  answerBeforeWork,
  corsHeaders,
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
  type ConsoleSetting,
  consoleSetting,
  type Environment,
} from "../_shared/admin/console.ts";
import type {
  AdminPhotoFormat,
  StartAdminPhotoUploadRequest,
  StartAdminPhotoUploadResponse,
} from "../_shared/contract/api.g.ts";

const BUCKET = "soolgyul-editorial";
const FORMATS: readonly AdminPhotoFormat[] = ["jpeg", "png", "webp"];

function uploadFrom(body: unknown): StartAdminPhotoUploadRequest {
  const asked =
    (body !== null && typeof body === "object" ? body : {}) as Partial<
      Record<keyof StartAdminPhotoUploadRequest, unknown>
    >;
  if (
    typeof asked.article_id !== "string" || !UUID_PATTERN.test(asked.article_id)
  ) {
    throw new SoolgyulHttpError(404, "article_not_found");
  }
  if (!FORMATS.includes(asked.format as AdminPhotoFormat)) {
    throw new SoolgyulHttpError(400, "photo_format_invalid");
  }
  return {
    article_id: asked.article_id,
    format: asked.format as AdminPhotoFormat,
  };
}

async function startUpload(
  setting: ConsoleSetting,
  fetcher: typeof fetch,
  upload: StartAdminPhotoUploadRequest,
): Promise<StartAdminPhotoUploadResponse> {
  const key = await postgrestJson<string>(
    fetcher,
    `${setting.url}/rest/v1/rpc/soolgyul_admin_new_editorial_photo_key`,
    {
      method: "POST",
      headers: callerHeaders(setting.anonKey, setting.authorization),
      body: JSON.stringify({
        p_article_id: upload.article_id,
        p_format: upload.format,
      }),
    },
    consoleRefusal,
  );
  const signed = await postgrestJson<{ url?: unknown }>(
    fetcher,
    `${setting.url}/storage/v1/object/upload/sign/${BUCKET}/${key}`,
    {
      method: "POST",
      headers: serviceRoleHeaders(setting.serviceKey),
      body: "{}",
    },
    consoleRefusal,
  );
  if (typeof signed.url !== "string") {
    throw new SoolgyulHttpError(503, "admin_console_unavailable");
  }
  return { upload_url: `/storage/v1${signed.url}`, upload_key: key };
}

/** Asks the database, as the caller, which stored file [rpc] frees. */
function freedFile(
  setting: ConsoleSetting,
  fetcher: typeof fetch,
  rpc: string,
  params: Record<string, string>,
): Promise<string | null> {
  return postgrestJson<string | null>(
    fetcher,
    `${setting.url}/rest/v1/rpc/${rpc}`,
    {
      method: "POST",
      headers: callerHeaders(setting.anonKey, setting.authorization),
      body: JSON.stringify(params),
    },
    consoleRefusal,
  );
}

async function removeFile(
  setting: ConsoleSetting,
  fetcher: typeof fetch,
  key: string | null,
): Promise<void> {
  if (key === null) return;
  try {
    await postgrestJson(
      fetcher,
      `${setting.url}/storage/v1/object/${BUCKET}`,
      {
        method: "DELETE",
        headers: serviceRoleHeaders(setting.serviceKey),
        body: JSON.stringify({ prefixes: [key] }),
      },
      consoleRefusal,
    );
  } catch {
    // The photo is off its post; a file left behind only takes space.
    console.error("admin photo: the stored file could not be removed");
  }
}

export async function handleAdminArticlePhotos(
  request: Request,
  env: Environment = Deno.env.get,
  fetcher: typeof fetch = boundedFetch,
): Promise<Response> {
  if (request.headers.has("Origin") && allowedOrigin(request) === null) {
    return jsonResponse(request, 403, { error_code: "origin_rejected" });
  }
  const early = answerBeforeWork(request, ["POST", "DELETE"]);
  if (early !== null) return early;
  try {
    const setting = consoleSetting(request, env);
    if (request.method === "POST") {
      const upload = uploadFrom(await readJsonBody(request));
      return jsonResponse(
        request,
        200,
        await startUpload(setting, fetcher, upload),
      );
    }
    const url = new URL(request.url);
    if (url.pathname.endsWith("/upload")) {
      const uploadKey = url.searchParams.get("upload_key") ?? "";
      await removeFile(
        setting,
        fetcher,
        await freedFile(
          setting,
          fetcher,
          "soolgyul_admin_discard_editorial_photo_upload",
          { p_upload_key: uploadKey },
        ),
      );
    } else {
      const photoId = url.searchParams.get("photo_id") ?? "";
      if (!UUID_PATTERN.test(photoId)) {
        throw new SoolgyulHttpError(404, "photo_not_found");
      }
      await removeFile(
        setting,
        fetcher,
        await freedFile(
          setting,
          fetcher,
          "soolgyul_admin_delete_editorial_photo",
          { p_photo_id: photoId },
        ),
      );
    }
    return new Response(null, { status: 204, headers: corsHeaders(request) });
  } catch (error) {
    return errorResponse(request, error);
  }
}

if (import.meta.main) {
  Deno.serve((request) => handleAdminArticlePhotos(request));
}
