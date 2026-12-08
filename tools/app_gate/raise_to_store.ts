/**
 * Every release in the stores is a required update: reads the version the
 * App Store and Google Play give out now and raises each platform's minimum
 * to it (public.soolgyul_raise_app_minimum, which never lowers it). An app
 * below the minimum is asked to update before it goes on.
 * .github/workflows/app-gate.yml runs it every hour.
 *
 * It needs the project's URL and publishable key, and the job's own secret,
 * which opens only that one function:
 *
 *   SUPABASE_URL=… SUPABASE_PUBLISHABLE_KEY=… APP_GATE_JOB_SECRET=… \
 *     deno run --allow-env --allow-net --allow-read tools/app_gate/raise_to_store.ts
 *
 * With --dry-run it reads the stores, prints, and changes nothing. A store
 * that cannot be read leaves its minimum and fails the run, so a change on
 * the store's side is seen.
 */
import { appStoreVersion, playVersion } from "./store_versions.ts";

const APP_STORE_ID = "6834264062";
const PLAY_PACKAGE = "com.fitkle.soolgyul";

const dryRun = Deno.args.includes("--dry-run");

function need(name: string): string {
  const value = Deno.env.get(name);
  if (!value) {
    console.error(`${name} is not set`);
    Deno.exit(1);
  }
  return value;
}

async function fetchText(url: string): Promise<string> {
  const response = await fetch(url, {
    headers: { "Accept-Language": "ko-KR" },
    signal: AbortSignal.timeout(30_000),
  });
  if (!response.ok) throw new Error(`${url}: ${response.status}`);
  return await response.text();
}

const stores: Record<"ios" | "android", () => Promise<string | null>> = {
  ios: async () =>
    appStoreVersion(JSON.parse(
      await fetchText(
        `https://itunes.apple.com/lookup?id=${APP_STORE_ID}&country=kr`,
      ),
    )),
  android: async () =>
    playVersion(
      await fetchText(
        `https://play.google.com/store/apps/details?id=${PLAY_PACKAGE}&hl=ko&gl=KR`,
      ),
    ),
};

const url = dryRun ? "" : need("SUPABASE_URL");
const key = dryRun ? "" : need("SUPABASE_PUBLISHABLE_KEY");
const secret = dryRun ? "" : need("APP_GATE_JOB_SECRET");

async function raise(platform: string, version: string) {
  const response = await fetch(
    `${url}/rest/v1/rpc/soolgyul_raise_app_minimum`,
    {
      method: "POST",
      headers: {
        apikey: key,
        Authorization: `Bearer ${key}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        job_secret: secret,
        p_platform: platform,
        store_version: version,
      }),
      signal: AbortSignal.timeout(30_000),
    },
  );
  // The answer may repeat the request; only its message is printed.
  const answer = await response.json().catch(() => ({}));
  if (!response.ok) {
    throw new Error(`${platform}: ${response.status} ${answer?.message ?? ""}`);
  }
  return answer as { minimum_version: string; raised: boolean };
}

let failed = false;
for (const [platform, read] of Object.entries(stores)) {
  let version: string | null = null;
  try {
    version = await read();
  } catch (error) {
    console.error(`${platform}: store not read (${(error as Error).message})`);
  }
  if (version == null) {
    console.error(`${platform}: no version found in the store's answer`);
    failed = true;
    continue;
  }
  if (dryRun) {
    console.log(`${platform}: store gives out ${version} (dry run)`);
    continue;
  }
  const held = await raise(platform, version);
  console.log(
    held.raised
      ? `${platform}: minimum raised to ${held.minimum_version}`
      : `${platform}: store ${version}, minimum stays ${held.minimum_version}`,
  );
}
if (failed) Deno.exit(1);
