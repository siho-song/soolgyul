-- A member who signed up under an earlier version of the terms or the
-- privacy policy was sent through the whole sign-up again once a new
-- version was asked for, and that sign-up, which runs once, refused them.
-- The versions in force now live in one function, with a line or two on
-- what changed; the status tells a signed-up member who has only to agree
-- to the new versions, and soolgyul_accept_policy_update records that
-- agreement alone, beside the earlier ones.

-- Raising a version: change it here in a new migration, and write in
-- `changes` the one or two lines members who agreed to the old version are
-- shown in the app.
create function public.soolgyul_policy_versions() returns jsonb
language sql immutable
set search_path to ''
as $$
  select jsonb_build_object(
    'terms', 'soolgyul-terms-v1',
    'privacy', 'soolgyul-privacy-v1',
    'changes', null::text
  );
$$;
revoke all on function public.soolgyul_policy_versions() from public, anon, authenticated;
grant execute on function public.soolgyul_policy_versions() to service_role;

create or replace function public.soolgyul_adult_profile_complete(target_user_id uuid) returns boolean
language sql stable security definer
set search_path to ''
as $$
  select exists (
    select 1 from public.users profile_row
    where profile_row.id = target_user_id
      and profile_row.age_confirmed_at is not null
  )
  and (
    select count(distinct consent.consent_type) = 3
    from public.user_consents consent
    cross join public.soolgyul_policy_versions() policy
    where consent.user_id = target_user_id
      and consent.withdrawn_at is null
      and (consent.consent_type, consent.document_version) in (
        ('age_19', 'self-attestation-v1'),
        ('terms', policy ->> 'terms'),
        ('privacy', policy ->> 'privacy')
      )
  );
$$;

create or replace function public.soolgyul_get_my_profile_status() returns jsonb
language plpgsql stable security definer
set search_path to ''
as $$
declare
  target_user_id uuid;
  current_display_name text;
  current_account_status text;
  age_confirmed boolean;
  policy jsonb := public.soolgyul_policy_versions();
  has_adult_confirmation boolean;
  has_terms_acceptance boolean;
  has_privacy_acceptance boolean;
  has_marketing_acceptance boolean;
  agreed_to_some_version boolean;
begin
  target_user_id := auth.uid();
  if target_user_id is null then
    raise exception using errcode = '28000', message = 'authentication_required';
  end if;

  select product_user.display_name, product_user.account_status,
    product_user.age_confirmed_at is not null
  into current_display_name, current_account_status, age_confirmed
  from public.users product_user
  where product_user.id = target_user_id;
  if not found then
    raise exception using errcode = 'P0002', message = 'profile_not_found';
  end if;
  if current_account_status in ('disabled', 'purged') then
    raise exception using errcode = '42501', message = 'active_account_required';
  end if;

  select
    exists (
      select 1 from public.user_consents consent
      where consent.user_id = target_user_id
        and consent.consent_type = 'age_19'
        and consent.document_version = 'self-attestation-v1'
        and consent.withdrawn_at is null
    ),
    exists (
      select 1 from public.user_consents consent
      where consent.user_id = target_user_id
        and consent.consent_type = 'terms'
        and consent.document_version = policy ->> 'terms'
        and consent.withdrawn_at is null
    ),
    exists (
      select 1 from public.user_consents consent
      where consent.user_id = target_user_id
        and consent.consent_type = 'privacy'
        and consent.document_version = policy ->> 'privacy'
        and consent.withdrawn_at is null
    ),
    exists (
      select 1 from public.user_consents consent
      where consent.user_id = target_user_id
        and consent.consent_type = 'marketing'
        and consent.document_version = 'soolgyul-marketing-v1'
        and consent.withdrawn_at is null
    ),
    exists (
      select 1 from public.user_consents consent
      where consent.user_id = target_user_id
        and consent.consent_type = 'terms'
        and consent.withdrawn_at is null
    ) and exists (
      select 1 from public.user_consents consent
      where consent.user_id = target_user_id
        and consent.consent_type = 'privacy'
        and consent.withdrawn_at is null
    )
  into
    has_adult_confirmation,
    has_terms_acceptance,
    has_privacy_acceptance,
    has_marketing_acceptance,
    agreed_to_some_version;

  return jsonb_build_object(
    'profile_complete',
      current_display_name is not null
      and public.soolgyul_adult_profile_complete(target_user_id),
    'display_name', current_display_name,
    'age_19_or_over_confirmed', has_adult_confirmation,
    'terms_version', case
      when has_terms_acceptance then policy ->> 'terms'
      else null
    end,
    'privacy_version', case
      when has_privacy_acceptance then policy ->> 'privacy'
      else null
    end,
    'marketing_opt_in', has_marketing_acceptance,
    'deletion_state', case
      when current_account_status = 'scheduled_deletion' then 'scheduled'
      else 'active'
    end,
    'policies', jsonb_build_object(
      'terms_version', policy ->> 'terms',
      'privacy_version', policy ->> 'privacy',
      'changes', policy -> 'changes'
    ),
    -- Signed up under an earlier version: only the new versions are asked.
    'policy_update_required',
      current_display_name is not null
      and age_confirmed
      and has_adult_confirmation
      and agreed_to_some_version
      and not (has_terms_acceptance and has_privacy_acceptance)
  );
end
$$;

-- Records a signed-up member's agreement to the versions in force, the ones
-- the app showed: a version raised meanwhile is refused, to be shown first.
create function public.soolgyul_accept_policy_update(
  p_terms_version text,
  p_privacy_version text
) returns jsonb
language plpgsql security definer
set search_path to ''
as $$
declare
  target_user_id uuid := auth.uid();
  policy jsonb := public.soolgyul_policy_versions();
  accepted_timestamp timestamptz := clock_timestamp();
  signed_up boolean;
begin
  if target_user_id is null then
    raise exception using errcode = '28000', message = 'authentication_required';
  end if;
  if p_terms_version is distinct from policy ->> 'terms'
    or p_privacy_version is distinct from policy ->> 'privacy'
  then
    raise exception using errcode = '22023', message = 'policy_version_invalid';
  end if;

  select profile.display_name is not null and profile.age_confirmed_at is not null
  into signed_up
  from public.users profile
  where profile.id = target_user_id
    and profile.disabled_at is null
    and profile.deletion_requested_at is null
    and profile.purged_at is null
  for update;
  if not found then
    raise exception using errcode = '42501', message = 'active_account_required';
  end if;
  -- An account that never finished signing up agrees in the sign-up.
  if not signed_up
    or not exists (
      select 1 from public.user_consents consent
      where consent.user_id = target_user_id
        and consent.consent_type = 'terms'
        and consent.withdrawn_at is null
    )
    or not exists (
      select 1 from public.user_consents consent
      where consent.user_id = target_user_id
        and consent.consent_type = 'privacy'
        and consent.withdrawn_at is null
    )
  then
    raise exception using errcode = '42501', message = 'signup_required';
  end if;

  insert into public.user_consents (
    user_id, consent_type, document_version, accepted_at
  )
  select target_user_id, document.consent_type, document.version, accepted_timestamp
  from (values
    ('terms', policy ->> 'terms'),
    ('privacy', policy ->> 'privacy')
  ) document(consent_type, version)
  where not exists (
    select 1 from public.user_consents consent
    where consent.user_id = target_user_id
      and consent.consent_type = document.consent_type
      and consent.document_version = document.version
      and consent.withdrawn_at is null
  );

  return public.soolgyul_get_my_profile_status();
end
$$;
revoke all on function public.soolgyul_accept_policy_update(text, text) from public, anon;
grant execute on function public.soolgyul_accept_policy_update(text, text)
  to authenticated, service_role;

-- Sign-up takes the versions in force, which the app reads from the status.
create or replace function public.soolgyul_complete_my_profile(p_idempotency_key uuid, p_display_name text, p_birth_date date, p_age_19_or_over_confirmed boolean, p_terms_version text, p_privacy_version text, p_marketing_version text, p_terms_accepted boolean, p_privacy_accepted boolean, p_marketing_opt_in boolean, p_gender text DEFAULT NULL::text, p_gender_consent_accepted boolean DEFAULT false) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $_$
declare
  target_user_id uuid;
  trusted_auth_provider text;
  normalized_display_name text;
  accepted_timestamp timestamptz := clock_timestamp();
  today_in_korea date := (now() at time zone 'Asia/Seoul')::date;
  policy jsonb := public.soolgyul_policy_versions();
begin
  target_user_id := auth.uid();
  if target_user_id is null then
    raise exception using errcode = '28000', message = 'authentication_required';
  end if;
  if p_birth_date is null or not isfinite(p_birth_date)
    or p_birth_date < date '1900-01-01' or p_birth_date > today_in_korea then
    raise exception using errcode = '22023', message = 'birth_date_invalid';
  end if;
  if (p_gender is not null and p_gender not in ('male', 'female', 'other'))
    or (p_gender is not null and not coalesce(p_gender_consent_accepted, false))
    or (p_gender is null and coalesce(p_gender_consent_accepted, false)) then
    raise exception using errcode = '22023', message = 'gender_consent_invalid';
  end if;
  if p_idempotency_key is null then
    raise exception using errcode = '22023', message = 'idempotency_key_required';
  end if;

  normalized_display_name := btrim(coalesce(p_display_name, ''));
  if char_length(normalized_display_name) < 2
    or char_length(normalized_display_name) > 12
    or normalized_display_name !~ '^[0-9A-Za-z가-힣]+$'
  then
    raise exception using errcode = '22023', message = 'display_name_invalid';
  end if;

  if not coalesce(p_age_19_or_over_confirmed, false)
    or extract(year from today_in_korea)::integer
      - extract(year from p_birth_date)::integer < 19
  then
    raise exception using errcode = '22023', message = 'age_gate_required';
  end if;
  if not coalesce(p_terms_accepted, false)
    or not coalesce(p_privacy_accepted, false)
  then
    raise exception using errcode = '22023', message = 'terms_and_privacy_required';
  end if;
  if p_terms_version is distinct from policy ->> 'terms'
    or p_privacy_version is distinct from policy ->> 'privacy'
    or p_marketing_version is distinct from 'soolgyul-marketing-v1'
  then
    raise exception using errcode = '22023', message = 'policy_version_invalid';
  end if;

  select product_user.auth_provider
  into trusted_auth_provider
  from public.users product_user
  where product_user.id = target_user_id
    and product_user.disabled_at is null
    and product_user.deletion_requested_at is null
    and product_user.purged_at is null
  for update;
  if not found then
    raise exception using errcode = '42501', message = 'active_account_required';
  end if;
  if trusted_auth_provider not in ('kakao', 'apple', 'google') then
    raise exception using errcode = '42501', message = 'unsupported_auth_provider';
  end if;

  -- Signup completion is one-shot, not a consent or nickname editing endpoint.
  -- A retry must not undo later nickname changes or revive withdrawn consents.
  if exists (
    select 1 from public.users p
    where p.id = target_user_id and p.age_confirmed_at is not null
  ) and exists (
    select 1 from public.user_consents c
    where c.user_id = target_user_id and c.consent_type = 'terms'
  ) and exists (
    select 1 from public.user_consents c
    where c.user_id = target_user_id and c.consent_type = 'privacy'
  ) then
    return public.soolgyul_get_my_profile_status();
  end if;

  update public.users profile
  set display_name = normalized_display_name,
      age_confirmed_at = coalesce(profile.age_confirmed_at, accepted_timestamp),
      birth_date = p_birth_date,
      gender = p_gender,
      gender_consent_accepted_at = case when p_gender is null then null else accepted_timestamp end,
      gender_consent_version = case when p_gender is null then null else 'soolgyul-gender-v1' end,
      updated_at = accepted_timestamp
  where profile.id = target_user_id;
  if not found then
    raise exception using errcode = 'P0002', message = 'profile_not_found';
  end if;

  if not exists (
    select 1 from public.user_consents consent
    where consent.user_id = target_user_id
      and consent.consent_type = 'age_19'
      and consent.document_version = 'self-attestation-v1'
      and consent.withdrawn_at is null
  ) then
    insert into public.user_consents (
      user_id, consent_type, document_version, accepted_at
    ) values (
      target_user_id, 'age_19', 'self-attestation-v1', accepted_timestamp
    );
  end if;

  if not exists (
    select 1 from public.user_consents consent
    where consent.user_id = target_user_id
      and consent.consent_type = 'terms'
      and consent.document_version = p_terms_version
      and consent.withdrawn_at is null
  ) then
    insert into public.user_consents (
      user_id, consent_type, document_version, accepted_at
    ) values (
      target_user_id, 'terms', p_terms_version, accepted_timestamp
    );
  end if;

  if not exists (
    select 1 from public.user_consents consent
    where consent.user_id = target_user_id
      and consent.consent_type = 'privacy'
      and consent.document_version = p_privacy_version
      and consent.withdrawn_at is null
  ) then
    insert into public.user_consents (
      user_id, consent_type, document_version, accepted_at
    ) values (
      target_user_id, 'privacy', p_privacy_version, accepted_timestamp
    );
  end if;

  if coalesce(p_marketing_opt_in, false) then
    if not exists (
      select 1 from public.user_consents consent
      where consent.user_id = target_user_id
        and consent.consent_type = 'marketing'
        and consent.document_version = p_marketing_version
        and consent.withdrawn_at is null
    ) then
      insert into public.user_consents (
        user_id, consent_type, document_version, accepted_at
      ) values (
        target_user_id, 'marketing', p_marketing_version, accepted_timestamp
      );
    end if;
  else
    update public.user_consents consent
    set withdrawn_at = accepted_timestamp
    where consent.user_id = target_user_id
      and consent.consent_type = 'marketing'
      and consent.withdrawn_at is null;
  end if;

  -- The finished sign-up's state, with the versions in force, as the
  -- status answers it.
  return public.soolgyul_get_my_profile_status();
end
$_$;

