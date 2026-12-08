/**
 * The version each store gives out now, read from the store's own answer.
 * A read that does not find exactly one version gives null: a guess here
 * would raise the minimum to a version nobody can install.
 */

const VERSION = /^[0-9]{1,4}\.[0-9]{1,4}\.[0-9]{1,4}$/;

/** The App Store's lookup answer: its one app's `version`. */
export function appStoreVersion(answer: unknown): string | null {
  const results = (answer as { results?: unknown })?.results;
  if (!Array.isArray(results) || results.length !== 1) return null;
  const version = (results[0] as { version?: unknown })?.version;
  return typeof version === "string" && VERSION.test(version) ? version : null;
}

/** The Play page of one app: the version under 버전 in its data, written
 * as [[["1.2.3"]]. */
export function playVersion(page: string): string | null {
  const found = new Set(
    [...page.matchAll(/\[\[\["([0-9.]+)"\]\]/g)].map((match) => match[1]),
  );
  if (found.size !== 1) return null;
  const [version] = found;
  return VERSION.test(version) ? version : null;
}
