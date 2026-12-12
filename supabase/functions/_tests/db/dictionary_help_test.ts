import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { asRole, refusal, sortedJson } from "../helpers/db_session.ts";
import { same } from "../helpers/assert.ts";
import fixture from "../fixtures/dictionary_help.json" with { type: "json" };

// The help texts are kept in the database, one per drink and term: the
// functions read the shown ones in one row, and no client reads them.

type Shown = { texts: Record<string, string> };

Deno.test("dictionary_help: the seed is the tests' copy, a hidden text is left out, an edit is dated, and clients read nothing", async () => {
  const db = await createSupabaseLikeDatabase();
  try {
    const shown = async () =>
      (await db.query<Shown>("select texts from public.dictionary_help_shown"))
        .rows[0].texts;
    same(sortedJson(await shown()), sortedJson(fixture), "the seeded texts");

    await db.exec(`
      update public.dictionary_help set shown = false
        where drink = 'wine' and term_type = 'grape' and term_key = 'merlot';
      update public.dictionary_help set body = '고친 글', updated_at = '2000-01-01'
        where drink = 'all' and term_type = 'aroma' and term_key = 'cherry';
    `);
    const now = await shown();
    same("wine|grape|merlot" in now, false, "a hidden text");
    same(now["all|aroma|cherry"], "고친 글", "an edited text");
    const { rows } = await db.query<{ recent: boolean }>(
      `select updated_at > now() - interval '1 minute' as recent
         from public.dictionary_help
        where drink = 'all' and term_type = 'aroma' and term_key = 'cherry'`,
    );
    same(rows[0].recent, true, "the edit's date");

    for (const role of ["anon", "authenticated"] as const) {
      for (
        const read of [
          "select * from public.dictionary_help",
          "select * from public.dictionary_help_shown",
        ]
      ) {
        const refused = await refusal(() =>
          asRole(db, role, null, () => db.query(read))
        );
        if (!refused?.includes("permission denied")) {
          throw new Error(`${role} read the help: ${read}: ${refused}`);
        }
      }
    }
  } finally {
    await db.close();
  }
});
