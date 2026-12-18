import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { asUser, sortedJson } from "../helpers/db_session.ts";
import { rejects, same } from "../helpers/assert.ts";

// A new version of the terms or the privacy policy asks a member who signed
// up under the old one only to agree to it again: the status says so, and
// the agreement is recorded beside the earlier one. Sign-up takes the
// versions in force.

const ids = {
  member: "a0000000-0000-4000-8000-000000000071",
  unfinished: "a0000000-0000-4000-8000-000000000072",
  newcomer: "a0000000-0000-4000-8000-000000000073",
};

type Status = {
  profile_complete: boolean;
  terms_version: string | null;
  policies: {
    terms_version: string;
    privacy_version: string;
    changes: string | null;
  };
  policy_update_required: boolean;
};

Deno.test("a raised terms version asks a signed-up member only to agree again", async () => {
  const db = await createSupabaseLikeDatabase();
  try {
    await db.exec(`
      insert into auth.users (id, email, raw_app_meta_data) values
        ('${ids.member}', 'a@example.test', '{"provider":"kakao"}'),
        ('${ids.unfinished}', 'b@example.test', '{"provider":"kakao"}'),
        ('${ids.newcomer}', 'c@example.test', '{"provider":"kakao"}');
    `);
    const signUp = (terms: string, privacy: string, name = "술결") =>
      db.query<{ result: Status }>(
        `select public.soolgyul_complete_my_profile(
           gen_random_uuid(), $3, '1990-01-01'::date, true, $1, $2,
           'soolgyul-marketing-v1', true, true, false
         ) as result`,
        [terms, privacy, name],
      );
    const status = async () =>
      (await db.query<{ result: Status }>(
        "select public.soolgyul_get_my_profile_status() as result",
      )).rows[0].result;
    const accept = (terms: string, privacy: string) =>
      db.query<{ result: Status }>(
        "select public.soolgyul_accept_policy_update($1, $2) as result",
        [terms, privacy],
      );

    await asUser(db, ids.member, async () => {
      await signUp("soolgyul-terms-v1", "soolgyul-privacy-v1");
      const now = await status();
      same(now.profile_complete, true, "signed up");
      same(now.policy_update_required, false, "nothing to agree to");
      same(
        sortedJson(now.policies),
        sortedJson({
          changes: null,
          privacy_version: "soolgyul-privacy-v1",
          terms_version: "soolgyul-terms-v1",
        }),
        "versions in force",
      );
    });

    await db.exec(`
      create or replace function public.soolgyul_policy_versions() returns jsonb
      language sql immutable set search_path to '' as $$
        select jsonb_build_object(
          'terms', 'soolgyul-terms-v2',
          'privacy', 'soolgyul-privacy-v1',
          'changes', '환불 조항이 바뀌었어요.'
        );
      $$;
    `);

    await asUser(db, ids.member, async () => {
      const raised = await status();
      same(raised.profile_complete, false, "not complete under v2");
      same(raised.policy_update_required, true, "asked to agree again");
      same(raised.policies.changes, "환불 조항이 바뀌었어요.", "what changed");
      same(raised.terms_version, null, "v2 not agreed yet");
      same(
        (await db.query<{ ready: boolean }>(
          "select public.soolgyul_my_account_ready() as ready",
        )).rows[0].ready,
        false,
        "writes wait for the agreement",
      );

      await rejects(
        () => accept("soolgyul-terms-v1", "soolgyul-privacy-v1"),
        "policy_version_invalid",
        "an old version",
      );
      const agreed = (await accept("soolgyul-terms-v2", "soolgyul-privacy-v1"))
        .rows[0].result;
      same(agreed.profile_complete, true, "complete again");
      same(agreed.policy_update_required, false, "nothing left to agree to");
      same(agreed.terms_version, "soolgyul-terms-v2", "v2 agreed");
      // Agreeing twice records nothing more.
      await accept("soolgyul-terms-v2", "soolgyul-privacy-v1");
    });

    const history = await db.query<
      { consent_type: string; document_version: string }
    >(
      `select consent_type, document_version from public.user_consents
       where user_id = $1 and consent_type in ('terms', 'privacy')
       order by consent_type, document_version`,
      [ids.member],
    );
    same(
      history.rows,
      [
        { consent_type: "privacy", document_version: "soolgyul-privacy-v1" },
        { consent_type: "terms", document_version: "soolgyul-terms-v1" },
        { consent_type: "terms", document_version: "soolgyul-terms-v2" },
      ],
      "the earlier agreement stays",
    );

    await asUser(db, ids.unfinished, async () => {
      same((await status()).policy_update_required, false, "never signed up");
      await rejects(
        () => accept("soolgyul-terms-v2", "soolgyul-privacy-v1"),
        "signup_required",
        "agreeing is no sign-up",
      );
    });

    await asUser(db, ids.newcomer, async () => {
      await rejects(
        () => signUp("soolgyul-terms-v1", "soolgyul-privacy-v1"),
        "policy_version_invalid",
        "sign-up under the old version",
      );
      same(
        (await signUp("soolgyul-terms-v2", "soolgyul-privacy-v1", "새내기"))
          .rows[0]
          .result.profile_complete,
        true,
        "sign-up under the versions in force",
      );
    });
  } finally {
    await db.close();
  }
});
