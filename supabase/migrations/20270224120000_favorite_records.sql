-- 아끼는 술: the records a member holds dear, picked among their own records
-- (the member's own list, shown on the profile). Also the one-line read of an
-- own record that the share card needs.
set local lock_timeout = '5s';

create table public.user_favorite_records (
  user_id uuid not null references public.users (id) on delete cascade,
  drink_record_id uuid not null references public.drink_records (id) on delete cascade,
  created_at timestamp with time zone not null default now(),
  primary key (user_id, drink_record_id)
);
create index user_favorite_records_record_idx on public.user_favorite_records (drink_record_id);
comment on table public.user_favorite_records is
  'A member''s 아끼는 술: the records of their own they keep on their own list; one row per member and record.';

alter table public.user_favorite_records enable row level security;
revoke all on table public.user_favorite_records from public, anon, authenticated;
grant all on table public.user_favorite_records to service_role;

-- Puts the member's own record on the list or takes it off. Answers whether it
-- is on the list now; null when the record is not the member's own (nothing changes).
create function public.soolgyul_set_favorite_record(p_user_id uuid, p_record_id uuid, p_favorite boolean)
returns boolean
language plpgsql
security definer
set search_path to ''
as $function$
begin
  if not exists (
    select 1 from public.users member where member.id = p_user_id and member.account_status = 'active'
  ) then
    raise exception using errcode = '42501', message = 'active_account_required';
  end if;
  if not exists (
    select 1 from public.drink_records record
    where record.id = p_record_id and record.user_id = p_user_id
  ) then
    return null;
  end if;
  if not p_favorite then
    delete from public.user_favorite_records kept
    where kept.user_id = p_user_id and kept.drink_record_id = p_record_id;
    return false;
  end if;
  insert into public.user_favorite_records (user_id, drink_record_id)
  values (p_user_id, p_record_id)
  on conflict do nothing;
  return true;
end;
$function$;

revoke all on function public.soolgyul_set_favorite_record(uuid, uuid, boolean) from public, anon, authenticated;
grant execute on function public.soolgyul_set_favorite_record(uuid, uuid, boolean) to service_role;

-- The member's list, the newest added first: the published drink, the record,
-- its stars and one-line note, when it was recorded and when it was added.
create function public.soolgyul_my_favorite_records(p_user_id uuid)
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select coalesce(jsonb_agg(row_of.item order by row_of.added_at desc, row_of.record_id desc), '[]'::jsonb)
  from (
    select record.id as record_id, kept.created_at as added_at,
      jsonb_build_object(
        'drink', public.soolgyul_drink_view(record.alcohol_item_id),
        'record_id', record.id,
        'card_id', (
          select card.id from public.taste_cards card
          where card.drink_record_id = record.id and card.lifecycle = 'final'
          limit 1),
        'rating', written.rating,
        'memo', nullif(btrim(written.one_line_note), ''),
        'recorded_at', record.created_at,
        'added_at', kept.created_at) as item
    from public.user_favorite_records kept
    join public.drink_records record
      on record.id = kept.drink_record_id and record.user_id = kept.user_id
    left join public.tasting_notes written on written.drink_record_id = record.id
    where kept.user_id = p_user_id
      and public.soolgyul_account_active(p_user_id)
      and public.soolgyul_drink_view(record.alcohol_item_id) is not null
  ) row_of
$function$;

revoke all on function public.soolgyul_my_favorite_records(uuid) from public, anon, authenticated;
grant execute on function public.soolgyul_my_favorite_records(uuid) to service_role;

-- All of the member's own records to pick from: stars first (none last), then
-- the newest; each says whether it is on the list.
create function public.soolgyul_favorite_record_choices(p_user_id uuid)
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select coalesce(jsonb_agg(row_of.item order by row_of.rating desc nulls last, row_of.recorded_at desc, row_of.record_id desc), '[]'::jsonb)
  from (
    select record.id as record_id, written.rating, record.created_at as recorded_at,
      jsonb_build_object(
        'record_id', record.id,
        'drink', public.soolgyul_drink_view(record.alcohol_item_id),
        'rating', written.rating,
        'memo', nullif(btrim(written.one_line_note), ''),
        'recorded_at', record.created_at,
        'favorite', kept.drink_record_id is not null) as item
    from public.drink_records record
    left join public.tasting_notes written on written.drink_record_id = record.id
    left join public.user_favorite_records kept
      on kept.drink_record_id = record.id and kept.user_id = record.user_id
    where record.user_id = p_user_id
      and public.soolgyul_account_active(p_user_id)
      and public.soolgyul_drink_view(record.alcohol_item_id) is not null
  ) row_of
$function$;

revoke all on function public.soolgyul_favorite_record_choices(uuid) from public, anon, authenticated;
grant execute on function public.soolgyul_favorite_record_choices(uuid) to service_role;

-- The member's own record for the share card: its drink and one-line note.
-- Null when the record is not theirs.
create function public.soolgyul_own_record_line(p_user_id uuid, p_record_id uuid)
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select jsonb_build_object(
    'drink_id', record.alcohol_item_id,
    'note', nullif(btrim(written.one_line_note), ''))
  from public.drink_records record
  left join public.tasting_notes written on written.drink_record_id = record.id
  where record.id = p_record_id and record.user_id = p_user_id
    and public.soolgyul_account_active(p_user_id)
$function$;

revoke all on function public.soolgyul_own_record_line(uuid, uuid) from public, anon, authenticated;
grant execute on function public.soolgyul_own_record_line(uuid, uuid) to service_role;
