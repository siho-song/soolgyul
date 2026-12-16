-- 친구 노트: 회원이 고른 기록은 친구가 본다(병, 한 줄 메모, 다시 마실 마음까지만). 이미
-- 쌓인 기록과 새 기록은 기본이 나만 보기이고, 회원이 한 번 답한 "친구에게 보여 줄까요?"가
-- 다음 기록부터 기본값이 된다. 친구 노트에 "나도 궁금해요"를 누를 수 있다.
set local lock_timeout = '5s';

alter table public.drink_records
  add column is_public boolean not null default false;
comment on column public.drink_records.is_public is
  'Shown to the member''s friends: the bottle, the one-line note and whether they would drink it again.';

alter table public.users
  add column share_records_with_friends boolean;
comment on column public.users.share_records_with_friends is
  'Whether the member''s new records are shown to friends; null until asked.';

-- A new record of a member starts as the member chose for new records.
create function public.soolgyul_record_sharing_default()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
begin
  if new.user_id is not null then
    new.is_public := coalesce(
      (select member.share_records_with_friends from public.users member where member.id = new.user_id),
      false);
  end if;
  return new;
end;
$function$;

revoke all on function public.soolgyul_record_sharing_default() from public, anon, authenticated;

create trigger drink_records_sharing_default
before insert on public.drink_records
for each row execute function public.soolgyul_record_sharing_default();

create table public.drink_record_reactions (
  drink_record_id uuid not null references public.drink_records (id) on delete cascade,
  user_id uuid not null references public.users (id) on delete cascade,
  created_at timestamp with time zone not null default now(),
  primary key (drink_record_id, user_id)
);
create index drink_record_reactions_user_idx on public.drink_record_reactions (user_id);
comment on table public.drink_record_reactions is
  'A member''s 나도 궁금해요 on a friend''s note.';

alter table public.drink_record_reactions enable row level security;
revoke all on table public.drink_record_reactions from public, anon, authenticated;
grant all on table public.drink_record_reactions to service_role;

-- Whether two members are friends.
create function public.soolgyul_are_friends(p_one uuid, p_other uuid)
returns boolean
language sql
stable
security definer
set search_path to ''
as $function$
  select exists (
      select 1 from public.user_friends pair
      where pair.user_low = least(p_one, p_other) and pair.user_high = greatest(p_one, p_other))
    and exists (
      select 1 from public.users friend where friend.id = p_other and friend.account_status = 'active')
$function$;

revoke all on function public.soolgyul_are_friends(uuid, uuid) from public, anon, authenticated;
grant execute on function public.soolgyul_are_friends(uuid, uuid) to service_role;

-- The record's owner when the member may see it as a friend's note: shown to
-- friends, of a friend, with a finished card.
create function public.soolgyul_friend_note_owner(p_user_id uuid, p_record_id uuid)
returns uuid
language sql
stable
security definer
set search_path to ''
as $function$
  select record.user_id
  from public.drink_records record
  where record.id = p_record_id
    and record.is_public
    and record.user_id is not null
    and record.user_id <> p_user_id
    and public.soolgyul_are_friends(p_user_id, record.user_id)
    and exists (
      select 1 from public.taste_cards card
      where card.drink_record_id = record.id and card.lifecycle = 'final')
$function$;

revoke all on function public.soolgyul_friend_note_owner(uuid, uuid) from public, anon, authenticated;
grant execute on function public.soolgyul_friend_note_owner(uuid, uuid) to service_role;

-- The friends' notes the member sees, the newest first: at most p_limit
-- recorded before p_before (every one when null). Each carries the friend,
-- the bottle, the one-line note and the 나도 궁금해요 count.
create function public.soolgyul_friend_notes(p_user_id uuid, p_before timestamp with time zone, p_limit integer)
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select coalesce(jsonb_agg(note order by note ->> 'recorded_at' desc, note ->> 'id' desc), '[]'::jsonb)
  from (
    select jsonb_build_object(
      'id', record.id,
      'friend_id', friend.id,
      'friend_name', nullif(btrim(friend.display_name), ''),
      'drink_id', record.alcohol_item_id,
      'recorded_at', record.created_at,
      'note', nullif(btrim(written.one_line_note), ''),
      'curious', (select count(*)::integer from public.drink_record_reactions said where said.drink_record_id = record.id),
      'curious_mine', exists (
        select 1 from public.drink_record_reactions said
        where said.drink_record_id = record.id and said.user_id = p_user_id)) as note
    from public.user_friends pair
    join public.users friend
      on friend.id = case when pair.user_low = p_user_id then pair.user_high else pair.user_low end
     and friend.account_status = 'active'
    join public.drink_records record on record.user_id = friend.id and record.is_public
    left join public.tasting_notes written on written.drink_record_id = record.id
    where (pair.user_low = p_user_id or pair.user_high = p_user_id)
      and (p_before is null or record.created_at < p_before)
      and exists (
        select 1 from public.taste_cards card
        where card.drink_record_id = record.id and card.lifecycle = 'final')
    order by record.created_at desc, record.id desc
    limit p_limit
  ) page
$function$;

revoke all on function public.soolgyul_friend_notes(uuid, timestamp with time zone, integer) from public, anon, authenticated;
grant execute on function public.soolgyul_friend_notes(uuid, timestamp with time zone, integer) to service_role;

-- Says 나도 궁금해요 to a friend's note, or takes it back. The count and
-- whether the member said it; null when the member cannot see the note.
create function public.soolgyul_toggle_note_curious(p_user_id uuid, p_record_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
begin
  if public.soolgyul_friend_note_owner(p_user_id, p_record_id) is null then
    return null;
  end if;
  delete from public.drink_record_reactions said
  where said.drink_record_id = p_record_id and said.user_id = p_user_id;
  if not found then
    insert into public.drink_record_reactions (drink_record_id, user_id) values (p_record_id, p_user_id);
  end if;
  return jsonb_build_object(
    'count', (select count(*)::integer from public.drink_record_reactions said where said.drink_record_id = p_record_id),
    'mine', exists (
      select 1 from public.drink_record_reactions said
      where said.drink_record_id = p_record_id and said.user_id = p_user_id));
end;
$function$;

revoke all on function public.soolgyul_toggle_note_curious(uuid, uuid) from public, anon, authenticated;
grant execute on function public.soolgyul_toggle_note_curious(uuid, uuid) to service_role;

-- The published drinks of [p_ids] as Drinks, in that order, each once: the
-- bottles the friends' notes show.
create function public.soolgyul_friend_note_drinks(p_ids uuid[])
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select coalesce(jsonb_agg(asked.drink order by asked.place), '[]'::jsonb)
  from (
    select distinct on (wanted.id) wanted.place, public.soolgyul_drink_view(wanted.id) as drink
    from unnest(p_ids) with ordinality as wanted (id, place)
    order by wanted.id, wanted.place
  ) asked
  where asked.drink is not null
$function$;

revoke all on function public.soolgyul_friend_note_drinks(uuid[]) from public, anon, authenticated;
grant execute on function public.soolgyul_friend_note_drinks(uuid[]) to service_role;

-- What the member shows friends: the choice for new records and, with
-- p_record_id, whether that record of theirs is shown. p_share_new and
-- p_public change them first when given. Null when the record is not theirs.
create function public.soolgyul_note_sharing(
  p_user_id uuid,
  p_record_id uuid,
  p_share_new boolean,
  p_public boolean
) returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  shown boolean;
  share_new boolean;
begin
  if not exists (
    select 1 from public.users member where member.id = p_user_id and member.account_status = 'active'
  ) then
    raise exception using errcode = '42501', message = 'active_account_required';
  end if;
  if p_record_id is not null then
    if p_public is not null then
      update public.drink_records record set is_public = p_public
      where record.id = p_record_id and record.user_id = p_user_id;
    end if;
    select record.is_public into shown
    from public.drink_records record
    where record.id = p_record_id and record.user_id = p_user_id;
    if shown is null then
      return null;
    end if;
  end if;
  if p_share_new is not null then
    update public.users member set share_records_with_friends = p_share_new where member.id = p_user_id;
  end if;
  select member.share_records_with_friends into share_new from public.users member where member.id = p_user_id;
  if p_record_id is null then
    return jsonb_build_object('share_new', share_new);
  end if;
  return jsonb_build_object(
    'share_new', share_new,
    'record', jsonb_build_object('id', p_record_id, 'public', shown));
end;
$function$;

revoke all on function public.soolgyul_note_sharing(uuid, uuid, boolean, boolean) from public, anon, authenticated;
grant execute on function public.soolgyul_note_sharing(uuid, uuid, boolean, boolean) to service_role;
