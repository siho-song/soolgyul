import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { asRole, refusal } from "../helpers/db_session.ts";
import { same } from "../helpers/assert.ts";
import type { PGlite } from "npm:@electric-sql/pglite@0.3.14";

// The hourly job raises each platform's minimum to the store's version with
// its secret, never lowers it, and leaves the web alone.

const SECRET = "hourly-job-secret";

const raise = (db: PGlite, secret: string, platform: string, version: string) =>
  asRole(
    db,
    "anon",
    null,
    async () =>
      (await db.query<{ answer: { minimum_version: string; raised: boolean } }>(
        "select public.soolgyul_raise_app_minimum($1, $2, $3) as answer",
        [secret, platform, version],
      )).rows[0].answer,
  );

const minimum = async (db: PGlite, platform: string) =>
  (await db.query<{ minimum_version: string }>(
    "select minimum_version from public.app_gates where platform = $1",
    [platform],
  )).rows[0]?.minimum_version;

const gate = (db: PGlite, platform: string, installed: string) =>
  asRole(
    db,
    "anon",
    null,
    async () =>
      (await db.query<{ gate: { state: string } }>(
        "select public.soolgyul_get_app_gate($1, $2) as gate",
        [platform, installed],
      )).rows[0].gate.state,
  );

Deno.test("app gate follows the stores", async (t) => {
  const db = await createSupabaseLikeDatabase();
  await db.exec(`
    create schema if not exists vault;
    create table vault.decrypted_secrets (name text primary key, decrypted_secret text);
    insert into vault.decrypted_secrets values ('app_gate_job_secret', '${SECRET}');
    insert into public.app_gates (platform, minimum_version)
      values ('ios', '1.1.0') on conflict (platform)
      do update set minimum_version = excluded.minimum_version;
  `);

  await t.step("a newer store version becomes the minimum", async () => {
    same(await raise(db, SECRET, "ios", "1.1.3"), {
      raised: true,
      minimum_version: "1.1.3",
    });
    same(await minimum(db, "ios"), "1.1.3");
    same(await gate(db, "ios", "1.1.2"), "update_required");
    same(await gate(db, "ios", "1.1.3"), "open");
  });

  await t.step("an older or the same version leaves it", async () => {
    for (const version of ["1.1.3", "1.0.9", "1.1.2"]) {
      same(await raise(db, SECRET, "ios", version), {
        raised: false,
        minimum_version: "1.1.3",
      });
    }
    // Compared as numbers, not as words.
    same((await raise(db, SECRET, "ios", "1.1.10")).raised, true);
    same(await minimum(db, "ios"), "1.1.10");
  });

  await t.step("a platform with no row yet gets one", async () => {
    await db.exec("delete from public.app_gates where platform = 'android'");
    same((await raise(db, SECRET, "android", "1.1.0")).raised, true);
    same(await minimum(db, "android"), "1.1.0");
  });

  await t.step(
    "without the secret, or for the web, nothing changes",
    async () => {
      for (const secret of ["wrong", ""]) {
        same(
          await refusal(() => raise(db, secret, "ios", "9.0.0")),
          "app_gate_job_refused",
        );
      }
      same(
        await refusal(() => raise(db, SECRET, "web", "9.0.0")),
        "app_platform_invalid",
      );
      for (const version of ["latest", "1.2", "1.2.3.4"]) {
        same(
          await refusal(() => raise(db, SECRET, "ios", version)),
          "store_version_invalid",
        );
      }
      same(await minimum(db, "ios"), "1.1.10");
    },
  );

  await t.step("a signed-in member cannot call it", async () => {
    const refused = await asRole(
      db,
      "authenticated",
      "00000000-0000-4000-8000-000000000001",
      () =>
        db.query(
          "select public.soolgyul_raise_app_minimum($1, 'ios', '9.0.0')",
          [
            SECRET,
          ],
        ).then(() => "called", (error: Error) => error.message),
    );
    same(refused.includes("permission denied"), true);
  });
});
