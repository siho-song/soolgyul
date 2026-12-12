/**
 * The help texts, read from the database (dictionary_help_shown).
 *
 * A function that shows help calls [useLiveHelpTexts] before it serves a
 * request. The texts are read once every few minutes for each running
 * instance; between reads the call costs nothing. A read that fails leaves
 * the texts in use as they were and is tried again a minute later: a
 * balloon without its text is shown without it, and nothing else waits on
 * it.
 */
import { serviceRoleHeaders } from "../../supabase.ts";
import { useCatalogKindSpreads } from "../facts/kind_spreads_live.ts";
import { useHelpTexts } from "./help_texts.ts";

const KEEP_MS = 10 * 60 * 1000;
const RETRY_MS = 60 * 1000;
const WAIT_MS = 3000;

let readAgainAt = 0;
let reading: Promise<void> | null = null;

async function read(
  env: (name: string) => string | undefined,
  fetcher: typeof fetch,
): Promise<boolean> {
  const url = env("SUPABASE_URL"), key = env("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !key) return false;
  try {
    const response = await fetcher(
      `${url}/rest/v1/dictionary_help_shown?select=texts`,
      {
        headers: serviceRoleHeaders(key),
        signal: AbortSignal.timeout(WAIT_MS),
      },
    );
    if (!response.ok) {
      await response.body?.cancel();
      return false;
    }
    const rows = await response.json() as { texts?: unknown }[];
    const texts = Array.isArray(rows) && rows.length === 1
      ? rows[0].texts
      : null;
    if (!texts || typeof texts !== "object" || Array.isArray(texts)) {
      return false;
    }
    useHelpTexts(texts as Record<string, string>);
    return true;
  } catch {
    return false;
  }
}

/** Brings the help texts in use up to the database's, when it is time to look again. */
export function useLiveHelpTexts(
  env: (name: string) => string | undefined = Deno.env.get,
  fetcher: typeof fetch = fetch,
  now: () => number = Date.now,
): Promise<void> {
  if (now() < readAgainAt) return Promise.resolve();
  // Requests that arrive together wait on one read.
  reading ??= read(env, fetcher).then((taken) => {
    readAgainAt = now() + (taken ? KEEP_MS : RETRY_MS);
  }).finally(() => {
    reading = null;
  });
  return reading;
}

/** Serves an endpoint that shows help: each request waits for the help texts to be in use. */
export function serveWithHelpTexts(
  handle: (request: Request) => Response | Promise<Response>,
): void {
  Deno.serve(async (request) => {
    await useLiveHelpTexts();
    return handle(request);
  });
}

/** Serves an endpoint whose answers use the night's counts and show help. */
export function serveWithLiveDictionary(
  handle: (request: Request) => Response | Promise<Response>,
): void {
  Deno.serve(async (request) => {
    await Promise.all([useCatalogKindSpreads(), useLiveHelpTexts()]);
    return handle(request);
  });
}
