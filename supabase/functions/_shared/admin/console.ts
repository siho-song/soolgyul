// What the administrator web's functions share: the caller's session and
// the project's keys, and a database refusal as the answer the page gets.
// The database decides who may do what; these functions only add the
// Storage work a database function cannot do.
import { SoolgyulHttpError } from "../http.ts";

export type Environment = (name: string) => string | undefined;

export type ConsoleSetting = {
  url: string;
  anonKey: string;
  serviceKey: string;
  authorization: string;
};

/** The caller's bearer token and the keys; a 401 or 503 without them. */
export function consoleSetting(
  request: Request,
  env: Environment,
): ConsoleSetting {
  const authorization = request.headers.get("Authorization");
  if (!authorization?.startsWith("Bearer ")) {
    throw new SoolgyulHttpError(401, "authorization_required");
  }
  const url = env("SUPABASE_URL") ?? "";
  const anonKey = env("SUPABASE_ANON_KEY") ?? "";
  const serviceKey = env("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  if (!url || !anonKey || !serviceKey) {
    throw new SoolgyulHttpError(503, "service_configuration_missing");
  }
  return { url, anonKey, serviceKey, authorization };
}

/** The refusals the console's database functions raise, by message. */
const REFUSALS: Readonly<Record<string, number>> = {
  admin_role_required: 403,
  article_not_editable: 403,
  article_not_found: 404,
  photo_not_found: 404,
  photo_format_invalid: 400,
  support_inquiry_not_found: 404,
};

/** A database refusal as the answer the page gets; anything else is a 503. */
export function consoleRefusal(code: string, message: string): Error {
  if (code === "http_401" || code.startsWith("PGRST3")) {
    return new SoolgyulHttpError(401, "authorization_rejected");
  }
  const status = REFUSALS[message];
  return status === undefined
    ? new SoolgyulHttpError(503, "admin_console_unavailable")
    : new SoolgyulHttpError(status, message);
}
