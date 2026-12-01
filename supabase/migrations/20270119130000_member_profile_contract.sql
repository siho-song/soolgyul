-- The app built the private path an inquiry's photo is uploaded to, so it
-- knew the bucket and its naming rule; the server now hands out each
-- photo's upload address (getSupportPhotoUpload) and the app sends back the
-- photo it names. The nickname and interest writes took a request key that
-- was only kept for older apps and never checked; it is gone.
set local lock_timeout = '5s';

-- Where photo [p_index] (0 to 4) of inquiry [p_inquiry_id] is uploaded: its
-- name holds the content's SHA-256, so sending the same photo again replaces
-- it in place. The upload itself is still checked by the bucket's policy.
create function public.soolgyul_get_support_photo_upload(
  p_inquiry_id uuid,
  p_index integer,
  p_sha256 text,
  p_format text
) returns jsonb
language plpgsql
stable
security definer
set search_path to ''
as $function$
declare
  owner_id uuid := auth.uid();
  photo text;
begin
  if owner_id is null then
    raise exception using errcode = '42501', message = 'authentication_required';
  end if;
  if not public.soolgyul_my_account_ready() then
    raise exception using errcode = '42501', message = 'active_account_required';
  end if;
  if p_inquiry_id is null
     or p_index is null or p_index not between 0 and 4
     or p_sha256 is null or p_sha256 !~ '^[0-9a-f]{64}$'
     or p_format is null or p_format not in ('jpg', 'png', 'webp') then
    raise exception using errcode = '22023', message = 'photo_invalid';
  end if;
  photo := owner_id::text || '/inquiries/' || p_inquiry_id::text || '/'
    || p_index::text || '-' || p_sha256 || '.' || p_format;
  return jsonb_build_object(
    'photo', photo,
    'upload_url', '/storage/v1/object/soolgyul-private/' || photo);
end;
$function$;

revoke all on function public.soolgyul_get_support_photo_upload(uuid, integer, text, text) from public, anon;
grant execute on function public.soolgyul_get_support_photo_upload(uuid, integer, text, text) to authenticated, service_role;

drop function public.soolgyul_update_my_display_name(text, uuid);

create function public.soolgyul_update_my_display_name(p_display_name text)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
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
    or normalized_display_name !~ '^[0-9A-Za-z가-힣ㄱ-ㅎㅏ-ㅣ]+$'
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

  update public.users profile
  set display_name = normalized_display_name,
      updated_at = now()
  where profile.id = target_user_id
    and profile.display_name is distinct from normalized_display_name;

  return jsonb_build_object('display_name', normalized_display_name);
end
$function$;

revoke all on function public.soolgyul_update_my_display_name(text) from public, anon;
grant execute on function public.soolgyul_update_my_display_name(text) to authenticated, service_role;

drop function public.soolgyul_replace_my_drink_interests(text[], uuid);

create function public.soolgyul_replace_my_drink_interests(p_interest_group_keys text[])
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  target_user_id uuid := auth.uid();
  normalized_interest_keys text[];
begin
  if target_user_id is null then
    raise exception using errcode = '28000', message = 'authentication_required';
  end if;
  if p_interest_group_keys is null
    or cardinality(p_interest_group_keys) < 1
    or cardinality(p_interest_group_keys) > 5
  then
    raise exception using errcode = '22023', message = 'drink_interest_count_invalid';
  end if;
  if array_position(p_interest_group_keys, null) is not null
    or (
      select count(distinct interest_key)
      from unnest(p_interest_group_keys) interest_key
    ) <> cardinality(p_interest_group_keys)
  then
    raise exception using errcode = '22023', message = 'drink_interest_keys_invalid';
  end if;

  select array_agg(interest.interest_key order by interest.sort_order, interest.interest_key)
  into normalized_interest_keys
  from (
    select category.interest_key, min(category.sort_order) as sort_order
    from public.alcohol_categories category
    where category.is_active
      and category.interest_key = any(p_interest_group_keys)
    group by category.interest_key
  ) interest;

  if cardinality(coalesce(normalized_interest_keys, array[]::text[]))
    <> cardinality(p_interest_group_keys)
  then
    raise exception using errcode = '22023', message = 'drink_interest_keys_invalid';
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

  delete from public.user_drink_interests selection
  where selection.user_id = target_user_id
    and selection.interest_key <> all(normalized_interest_keys);

  insert into public.user_drink_interests (user_id, interest_key)
  select target_user_id, chosen.interest_key
  from unnest(normalized_interest_keys) with ordinality as chosen(interest_key, position)
  where not exists (
    select 1
    from public.user_drink_interests current_selection
    where current_selection.user_id = target_user_id
      and current_selection.interest_key = chosen.interest_key
  )
  order by chosen.position;

  return jsonb_build_object('interest_group_keys', to_jsonb(normalized_interest_keys));
end
$function$;

revoke all on function public.soolgyul_replace_my_drink_interests(text[]) from public, anon;
grant execute on function public.soolgyul_replace_my_drink_interests(text[]) to authenticated, service_role;
