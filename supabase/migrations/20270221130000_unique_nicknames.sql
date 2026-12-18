-- 닉네임 하나에 한 사람: friends are found by nickname, so no two members share one
-- (ignoring case and outer spaces). Taken names are refused with
-- display_name_taken, by sign-up, by renaming, and by the check the app runs
-- while typing (soolgyul_display_name_available).
-- The index cannot build while two members share a name: rename or delete the
-- duplicate first (a production pair is known).
set local lock_timeout = '5s';

create unique index users_display_name_unique_idx
  on public.users (lower(btrim(display_name)))
  where display_name is not null and purged_at is null;

-- Whether p_display_name is free for the signed-in member: nobody else has it.
-- Their own name counts as free, so keeping it passes.
create function public.soolgyul_display_name_available(p_display_name text)
returns boolean
language plpgsql
stable
security definer
set search_path to ''
as $function$
declare
  me uuid := auth.uid();
begin
  if me is null then
    raise exception using errcode = '28000', message = 'authentication_required';
  end if;
  return not exists (
    select 1 from public.users other
    where lower(btrim(other.display_name)) = lower(btrim(p_display_name))
      and other.purged_at is null
      and other.id <> me);
end;
$function$;

revoke all on function public.soolgyul_display_name_available(text) from public, anon;
grant execute on function public.soolgyul_display_name_available(text) to authenticated, service_role;

-- Sign-up and renaming: a name someone else has is refused with display_name_taken.
CREATE OR REPLACE FUNCTION public.soolgyul_update_my_display_name(p_display_name text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  target_user_id uuid := auth.uid();
  normalized_display_name text;
begin
  if target_user_id is null then
    raise exception using errcode = '28000', message = 'authentication_required';
  end if;

  normalized_display_name := btrim(coalesce(p_display_name, ''));
  if char_length(normalized_display_name) < 2
    or char_length(normalized_display_name) > 12
    or normalized_display_name !~ '^[0-9A-Za-z가-힣]+$'
  then
    raise exception using errcode = '22023', message = 'display_name_invalid';
  end if;

  perform 1
  from public.users product_user
  where product_user.id = target_user_id
    and product_user.disabled_at is null
    and product_user.deletion_requested_at is null
    and product_user.purged_at is null
  for update;
  if not found then
    raise exception using errcode = '42501', message = 'active_account_required';
  end if;

  begin
    update public.users profile
    set display_name = normalized_display_name,
        updated_at = now()
    where profile.id = target_user_id
      and profile.display_name is distinct from normalized_display_name;
  exception when unique_violation then
    raise exception using errcode = '22023', message = 'display_name_taken';
  end;

  return jsonb_build_object('display_name', normalized_display_name);
end
$function$;

CREATE OR REPLACE FUNCTION public.soolgyul_complete_my_profile(p_idempotency_key uuid, p_display_name text, p_birth_date date, p_age_19_or_over_confirmed boolean, p_terms_version text, p_privacy_version text, p_marketing_version text, p_terms_accepted boolean, p_privacy_accepted boolean, p_marketing_opt_in boolean, p_gender text DEFAULT NULL::text, p_gender_consent_accepted boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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

  begin
    update public.users profile
    set display_name = normalized_display_name,
        age_confirmed_at = coalesce(profile.age_confirmed_at, accepted_timestamp),
        birth_date = p_birth_date,
        gender = p_gender,
        gender_consent_accepted_at = case when p_gender is null then null else accepted_timestamp end,
        gender_consent_version = case when p_gender is null then null else 'soolgyul-gender-v1' end,
        updated_at = accepted_timestamp
    where profile.id = target_user_id;
  exception when unique_violation then
    raise exception using errcode = '22023', message = 'display_name_taken';
  end;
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
$function$;
