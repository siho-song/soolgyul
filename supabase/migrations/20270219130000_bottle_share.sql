-- 한 병 공유: a member can send one bottle as a link that never ends. Opening it
-- makes the two friends at once; the answer carries the names the push to the
-- sender needs.
-- Who sees a member's notes is the choice per record alone (drink_records.is_public,
-- which new records start without); the member's choice for new records, copied
-- into each record, is gone.
set local lock_timeout = '5s';

-- Makes p_user_id and the owner of a link friends. Answers a status, never an
-- error, for what a person can run into:
--   friends (made now), already, self (their own link).
-- friends and already carry the friend; friends also carries by, the name of
-- p_user_id, for the notice to the owner.
create function public.soolgyul_befriend_owner(p_user_id uuid, p_owner uuid)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  was_friend boolean;
  owner_name text;
begin
  if p_owner = p_user_id then
    return jsonb_build_object('status', 'self');
  end if;
  select nullif(btrim(member.display_name), '') into owner_name from public.users member where member.id = p_owner;
  was_friend := exists (
    select 1 from public.user_friends pair
    where pair.user_low = least(p_user_id, p_owner) and pair.user_high = greatest(p_user_id, p_owner));
  if not was_friend then
    perform public.soolgyul_befriend(p_user_id, p_owner);
  end if;
  return jsonb_build_object(
    'status', case when was_friend then 'already' else 'friends' end,
    'friend', jsonb_build_object('id', p_owner, 'name', owner_name))
    || case when was_friend then '{}'::jsonb else jsonb_build_object(
      'by', (select nullif(btrim(member.display_name), '') from public.users member where member.id = p_user_id))
    end;
end;
$function$;

revoke all on function public.soolgyul_befriend_owner(uuid, uuid) from public, anon, authenticated;
grant execute on function public.soolgyul_befriend_owner(uuid, uuid) to service_role;

-- One bottle a member sends as a link: the bottle, the member's own record of
-- it (when they have one), the words they write on the card and its colour. The token is short and never ends.
create table public.bottle_shares (
  token text primary key check (char_length(token) between 12 and 32),
  user_id uuid not null references public.users (id) on delete cascade,
  alcohol_item_id uuid not null references public.alcohol_items (id),
  drink_record_id uuid references public.drink_records (id) on delete set null,
  custom_message text check (custom_message = btrim(custom_message) and char_length(custom_message) between 1 and 300),
  tone text check (tone ~ '^#[0-9a-fA-F]{6}$'),
  created_at timestamp with time zone not null default now()
);
create index bottle_shares_user_idx on public.bottle_shares (user_id);

comment on table public.bottle_shares is
  'A bottle one member sends as a link; the token never ends and belongs to the sender. Service-only.';

alter table public.bottle_shares enable row level security;
revoke all on table public.bottle_shares from public, anon, authenticated;
grant all on table public.bottle_shares to service_role;

-- A share link for p_item (or for the bottle of p_record, the member's own
-- record). The same bottle, record and line asked again give the same link.
-- Null when the record is not the member's or the bottle is not published.
create function public.soolgyul_create_bottle_share(
  p_user_id uuid,
  p_item_id uuid,
  p_record_id uuid,
  p_message text,
  p_tone text
) returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  item_id uuid := p_item_id;
  note text := nullif(btrim(p_message), '');
  card_tone text := lower(nullif(btrim(p_tone), ''));
  held text;
begin
  if not exists (
    select 1 from public.users member where member.id = p_user_id and member.account_status = 'active'
  ) then
    raise exception using errcode = '42501', message = 'active_account_required';
  end if;
  if p_record_id is not null then
    select record.alcohol_item_id into item_id
    from public.drink_records record
    where record.id = p_record_id and record.user_id = p_user_id;
    if item_id is null or (p_item_id is not null and p_item_id <> item_id) then
      return null;
    end if;
  end if;
  if item_id is null or public.soolgyul_drink_view(item_id) is null then
    return null;
  end if;
  select share.token into held
  from public.bottle_shares share
  where share.user_id = p_user_id
    and share.alcohol_item_id = item_id
    and share.drink_record_id is not distinct from p_record_id
    and share.custom_message is not distinct from note
    and share.tone is not distinct from card_tone;
  if held is null then
    insert into public.bottle_shares (token, user_id, alcohol_item_id, drink_record_id, custom_message, tone)
    values (substr(replace(gen_random_uuid()::text, '-', ''), 1, 16), p_user_id, item_id, p_record_id, note, card_tone)
    returning token into held;
  end if;
  return jsonb_build_object('token', held);
end;
$function$;

revoke all on function public.soolgyul_create_bottle_share(uuid, uuid, uuid, text, text) from public, anon, authenticated;
grant execute on function public.soolgyul_create_bottle_share(uuid, uuid, uuid, text, text) to service_role;

-- The price the catalog suggests for a published bottle, in won; null when none is set.
create function public.soolgyul_drink_price(p_id uuid)
returns integer
language sql
stable
security definer
set search_path to ''
as $function$
  select item.suggested_price_won
  from public.alcohol_items item
  where item.id = p_id and public.soolgyul_drink_view(item.id) is not null
$function$;

revoke all on function public.soolgyul_drink_price(uuid) from public, anon, authenticated;
grant execute on function public.soolgyul_drink_price(uuid) to service_role;

-- What a share link shows: the sender, the bottle, the line, and the sender's
-- own record of the bottle with its one-line note, only while the sender shows
-- that record. Null when the link is unknown or the sender's account is not active.
create function public.soolgyul_bottle_share_of(p_token text)
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select jsonb_build_object(
    'sender_id', member.id,
    'sender_name', nullif(btrim(member.display_name), ''),
    'drink_id', share.alcohol_item_id,
    'message', share.custom_message,
    'tone', share.tone,
    'record_id', record.id,
    'note', nullif(btrim(written.one_line_note), ''))
  from public.bottle_shares share
  join public.users member on member.id = share.user_id and member.account_status = 'active'
  left join public.drink_records record
    on record.id = share.drink_record_id and record.user_id = share.user_id and record.is_public
  left join public.tasting_notes written on written.drink_record_id = record.id
  where share.token = p_token
$function$;

revoke all on function public.soolgyul_bottle_share_of(text) from public, anon, authenticated;
grant execute on function public.soolgyul_bottle_share_of(text) to service_role;

-- Takes a share link by its token: the two are friends at once (friends,
-- already, self, not_found).
create function public.soolgyul_accept_bottle_share(p_user_id uuid, p_token text)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  owner_id uuid;
begin
  select member.id into owner_id
  from public.bottle_shares share
  join public.users member on member.id = share.user_id and member.account_status = 'active'
  where share.token = p_token;
  if owner_id is null then
    return jsonb_build_object('status', 'not_found');
  end if;
  return public.soolgyul_befriend_owner(p_user_id, owner_id);
end;
$function$;

revoke all on function public.soolgyul_accept_bottle_share(uuid, text) from public, anon, authenticated;
grant execute on function public.soolgyul_accept_bottle_share(uuid, text) to service_role;

-- Notes shown to friends: the record's own choice, hidden until the member
-- chooses; there is no switch per member.
drop trigger drink_records_sharing_default on public.drink_records;
drop function public.soolgyul_record_sharing_default();
alter table public.users drop column share_records_with_friends;

comment on column public.drink_records.is_public is
  'Shown to the member''s friends: the bottle, the one-line note and whether they would drink it again. New records start hidden; the member chooses after each save.';

-- Whether one of the member's records is shown to friends; p_public changes it
-- first when given. Null when the record is not theirs.
drop function public.soolgyul_note_sharing(uuid, uuid, boolean, boolean);
create function public.soolgyul_note_sharing(
  p_user_id uuid,
  p_record_id uuid,
  p_public boolean
) returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  shown boolean;
begin
  if not exists (
    select 1 from public.users member where member.id = p_user_id and member.account_status = 'active'
  ) then
    raise exception using errcode = '42501', message = 'active_account_required';
  end if;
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
  return jsonb_build_object('record_public', shown);
end;
$function$;

revoke all on function public.soolgyul_note_sharing(uuid, uuid, boolean) from public, anon, authenticated;
grant execute on function public.soolgyul_note_sharing(uuid, uuid, boolean) to service_role;
