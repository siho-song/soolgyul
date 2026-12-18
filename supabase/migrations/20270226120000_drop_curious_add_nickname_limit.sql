-- 찜 (나도 궁금해요) is gone from the product, and a nickname may change once in
-- 30 days. 찜: drop its toggle function; the friends' notes rpc was already
-- rebuilt without the 찜 fields by 20270220/22/25. The live table
-- drink_record_reactions (member data) is left in place, unused; it can be
-- dropped later. Nickname: users.display_name_changed_at is stamped by a
-- rename only (the sign-up name leaves it null), and a rename within 30 days
-- of it is refused with display_name_change_too_soon.
set local lock_timeout = '5s';

drop function if exists public.soolgyul_toggle_note_curious(uuid, uuid);
comment on table public.drink_record_reactions is
  'Unused since 찜 was removed; can be dropped.';

alter table public.users add column display_name_changed_at timestamp with time zone;
comment on column public.users.display_name_changed_at is
  'When the member last renamed themselves; null until they do (the sign-up name does not count).';

CREATE OR REPLACE FUNCTION public.soolgyul_update_my_display_name(p_display_name text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  target_user_id uuid := auth.uid();
  normalized_display_name text;
  current_display_name text;
  last_changed_at timestamptz;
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

  select product_user.display_name, product_user.display_name_changed_at
  into current_display_name, last_changed_at
  from public.users product_user
  where product_user.id = target_user_id
    and product_user.disabled_at is null
    and product_user.deletion_requested_at is null
    and product_user.purged_at is null
  for update;
  if not found then
    raise exception using errcode = '42501', message = 'active_account_required';
  end if;

  -- The same name again changes nothing and uses none of the 30 days.
  if current_display_name = normalized_display_name then
    return jsonb_build_object('display_name', normalized_display_name)
      || case when last_changed_at > now() - interval '30 days'
        then jsonb_build_object('display_name_changeable_at', last_changed_at + interval '30 days')
        else '{}'::jsonb end;
  end if;

  if last_changed_at > now() - interval '30 days' then
    raise exception using errcode = '22023', message = 'display_name_change_too_soon';
  end if;

  begin
    update public.users profile
    set display_name = normalized_display_name,
        display_name_changed_at = now(),
        updated_at = now()
    where profile.id = target_user_id;
  exception when unique_violation then
    raise exception using errcode = '22023', message = 'display_name_taken';
  end;

  return jsonb_build_object(
    'display_name', normalized_display_name,
    'display_name_changeable_at', now() + interval '30 days');
end
$function$;

create or replace function public.soolgyul_get_my_profile_preferences() returns jsonb
language plpgsql stable security definer
set search_path to ''
as $$
declare
  target_user_id uuid;
  current_display_name text;
  current_gender text;
  changeable_at timestamptz;
  current_interest_keys text[];
begin
  target_user_id := auth.uid();
  if target_user_id is null then
    raise exception using errcode = '28000', message = 'authentication_required';
  end if;

  if not public.soolgyul_account_active(target_user_id) then
    raise exception using errcode = '42501', message = 'active_account_required';
  end if;

  select profile.display_name, profile.gender, profile.display_name_changed_at + interval '30 days'
  into current_display_name, current_gender, changeable_at
  from public.users profile
  where profile.id = target_user_id;

  select coalesce(
    array_agg(
      selection.interest_key
      order by interest.sort_order, selection.interest_key
    ),
    array[]::text[]
  )
  into current_interest_keys
  from public.user_drink_interests selection
  left join lateral (
    select min(category.sort_order) as sort_order
    from public.alcohol_categories category
    where category.interest_key = selection.interest_key
  ) interest on true
  where selection.user_id = target_user_id;

  return jsonb_build_object(
    'display_name', current_display_name,
    'gender', current_gender,
    'interest_group_keys', to_jsonb(current_interest_keys)
  ) || case when changeable_at > now()
    then jsonb_build_object('display_name_changeable_at', changeable_at)
    else '{}'::jsonb end;
end
$$;
