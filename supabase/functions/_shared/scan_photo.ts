// A separate, optional copy for recognition review. It is never used as
// input to the recognition model or linked to a member's judgment.
import { UUID_V4_PATTERN } from "./contract.ts";
import type { FitJudgmentSource, LabelFindState } from "./contract/api.g.ts";
import { callRpc, serviceRest } from "./database/service_rest.ts";
import { isJsonObject } from "./json.ts";
import {
  boundedFetch,
  serviceRoleEnv,
  serviceRoleHeaders,
} from "./supabase.ts";

export const SCAN_PHOTO_MAX_BASE64 = 1024 * 1024;

type Result = {
  source: FitJudgmentSource;
  lines: readonly { text: string }[];
  cut: boolean;
  state: LabelFindState | "unreadable" | "error";
  drinkIds: string[];
  model: string | null;
};

export type SaveScan = (
  member: string,
  id: string,
  capturedAt: string | null,
  photo: Uint8Array<ArrayBuffer>,
  result: Result,
) => Promise<void>;

export function scanStore(
  url: string,
  key: string,
  fetcher = boundedFetch,
): SaveScan {
  const rest = serviceRest(url, key, fetcher);
  return async (member, id, capturedAt, photo, result) => {
    // The service-only RPC checks active membership and deduplicates retries.
    const path = await callRpc<string | null>(
      rest,
      "soolgyul_reserve_scan_photo",
      {
        p_user_id: member,
        p_id: id,
        p_source: result.source,
        p_consent_version: "scan-v1",
        p_captured_at: capturedAt,
        p_lines: result.lines.map((line) => line.text),
        p_cut: result.cut,
        p_state: result.state,
        p_drink_ids: result.drinkIds,
        p_check_model: result.model,
      },
    );
    if (!path) return;
    if (path !== `scan-photos/${result.source}/${id}.jpg`) {
      throw new Error("invalid_scan_path");
    }
    const response = await fetcher(
      `${url}/storage/v1/object/soolgyul-private/${path}`,
      {
        method: "POST",
        headers: { ...serviceRoleHeaders(key), "Content-Type": "image/jpeg" },
        body: photo,
      },
    );
    await response.body?.cancel();
    if (!response.ok) throw new Error("scan_upload_failed");
  };
}

// The phone re-encodes from pixels. Strip any extra APP and comment
// segments on the server too (including EXIF, GPS, XMP and thumbnails).
function jpegOf(encoded: string): Uint8Array<ArrayBuffer> | null {
  if (encoded.length > SCAN_PHOTO_MAX_BASE64 || !encoded.startsWith("/9j/")) {
    return null;
  }
  const binary = atob(encoded);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  if (bytes.at(-2) !== 0xff || bytes.at(-1) !== 0xd9) return null;
  const view = new DataView(bytes.buffer);
  let write = 2;
  let frame = false;
  let scanned = false;
  for (let i = 2; i < bytes.length - 2;) {
    if (i + 4 > bytes.length - 2) return null;
    if (bytes[i] !== 0xff) return null;
    const marker = bytes[i + 1];
    if (marker === 0xd8 || marker === 0xd9) return null;
    const length = view.getUint16(i + 2);
    let end = i + 2 + length;
    if (length < 2 || end > bytes.length - 2) return null;
    if (marker === 0xc0 || marker === 0xc2) {
      if (length < 8) return null;
      const height = view.getUint16(i + 5), width = view.getUint16(i + 7);
      if (!height || !width || Math.max(height, width) > 1280) return null;
      frame = true;
    }
    if (marker === 0xda) {
      if (!frame || end >= bytes.length - 2) return null;
      scanned = true;
      // Continue past the entropy-coded bytes. Progressive JPEGs can
      // have further scans, with metadata segments between them.
      while (end < bytes.length - 2) {
        end = bytes.indexOf(0xff, end);
        if (end < 0) return null;
        const next = bytes[end + 1];
        if (next !== 0 && (next < 0xd0 || next > 0xd7)) break;
        end += 2;
      }
    }
    if ((marker < 0xe0 || marker > 0xef) && marker !== 0xfe) {
      bytes.copyWithin(write, i, end);
      write += end - i;
    }
    i = end;
  }
  if (!scanned) return null;
  bytes[write++] = 0xff;
  bytes[write++] = 0xd9;
  return bytes.subarray(0, write);
}

declare const EdgeRuntime: { waitUntil(task: Promise<void>): void } | undefined;

/** Archive only a valid, explicitly opted-in copy. Storage is best effort. */
export async function keepScanPhoto(
  body: unknown,
  member: string,
  result: Result,
  save?: SaveScan,
): Promise<void> {
  const scan = isJsonObject(body) ? body.scan_photo : null;
  if (
    !isJsonObject(scan) || scan.consent_version !== "scan-v1" ||
    scan.source !== result.source || typeof scan.id !== "string" ||
    !UUID_V4_PATTERN.test(scan.id) || typeof scan.jpeg !== "string"
  ) return;
  try {
    const bytes = jpegOf(scan.jpeg);
    if (!bytes) return;
    const capturedAt = result.source !== "album" &&
        typeof scan.captured_at === "string" &&
        Number.isFinite(Date.parse(scan.captured_at))
      ? new Date(scan.captured_at).toISOString()
      : null;
    if (!save) {
      const { url, key } = serviceRoleEnv();
      save = scanStore(url, key);
    }
    const task = save(member, scan.id.toLowerCase(), capturedAt, bytes, result)
      .catch(() => console.warn("scan_photo_not_saved"));
    if (typeof EdgeRuntime !== "undefined") EdgeRuntime.waitUntil(task);
    else await task;
  } catch {
    // Neither the photo nor OCR text belongs in the logs.
    console.warn("scan_photo_not_saved");
  }
}
