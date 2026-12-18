-- 친구 요청: a friend is added by asking the one found by nickname, and the other
-- side accepts. Link invitations are gone (a bottle share link still makes
-- friends at once).
set local lock_timeout = '5s';

-- Invitations: the table and the three functions that served them.
-- (soolgyul_friend_invite_for has one argument where 20270219 had been applied
-- and two where it had not.)
drop function public.soolgyul_accept_friend_invite(uuid, text);
drop function public.soolgyul_friend_invite_of(text);
drop function if exists public.soolgyul_friend_invite_for(uuid, integer);
drop function if exists public.soolgyul_friend_invite_for(uuid);
drop table public.user_friend_invites;

-- One open request: the requester asked the target. The pair is kept once per
-- direction; both directions at once never stay (they make friends).
create table public.user_friend_requests (
  requester_id uuid not null references public.users (id) on delete cascade,
  target_id uuid not null references public.users (id) on delete cascade,
  created_at timestamp with time zone not null default now(),
  primary key (requester_id, target_id),
  constraint user_friend_requests_other_check check (requester_id <> target_id)
);
create index user_friend_requests_target_idx on public.user_friend_requests (target_id, created_at desc);

comment on table public.user_friend_requests is
  'A member''s request to be friends with another, until the other accepts or declines or the requester takes it back.';

alter table public.user_friend_requests enable row level security;
revoke all on table public.user_friend_requests from public, anon, authenticated;
grant all on table public.user_friend_requests to service_role;

-- Making friends clears any request between the two.
create or replace function public.soolgyul_befriend(p_one uuid, p_other uuid)
returns boolean
language plpgsql
security definer
set search_path to ''
as $function$
begin
  if p_one = p_other then
    return false;
  end if;
  insert into public.user_friends (user_low, user_high)
  values (least(p_one, p_other), greatest(p_one, p_other))
  on conflict do nothing;
  delete from public.user_friend_requests asked
  where (asked.requester_id = p_one and asked.target_id = p_other)
     or (asked.requester_id = p_other and asked.target_id = p_one);
  return true;
end;
$function$;

-- Ending a friendship also clears any request between the two.
create or replace function public.soolgyul_end_friendship(p_user_id uuid, p_other uuid)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
begin
  if p_user_id = p_other then
    return;
  end if;
  delete from public.user_friends pair
  where pair.user_low = least(p_user_id, p_other) and pair.user_high = greatest(p_user_id, p_other);
  delete from public.user_friend_requests asked
  where (asked.requester_id = p_user_id and asked.target_id = p_other)
     or (asked.requester_id = p_other and asked.target_id = p_user_id);
end;
$function$;

-- The active member whose nickname is p_nickname, whole, ignoring case and
-- outer spaces; null when none. Carries how they stand to p_user_id:
-- self, friends, requested (p_user_id asked them), incoming (they asked
-- p_user_id) or none.
create function public.soolgyul_friend_search(p_user_id uuid, p_nickname text)
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select jsonb_build_object(
    'id', found.id,
    'name', nullif(btrim(found.display_name), ''),
    'status', case
      when found.id = p_user_id then 'self'
      when exists (
        select 1 from public.user_friends pair
        where pair.user_low = least(p_user_id, found.id) and pair.user_high = greatest(p_user_id, found.id)
      ) then 'friends'
      when exists (
        select 1 from public.user_friend_requests asked
        where asked.requester_id = p_user_id and asked.target_id = found.id
      ) then 'requested'
      when exists (
        select 1 from public.user_friend_requests asked
        where asked.requester_id = found.id and asked.target_id = p_user_id
      ) then 'incoming'
      else 'none' end)
  from public.users found
  where lower(btrim(found.display_name)) = lower(btrim(p_nickname))
    and found.account_status = 'active'
    and found.purged_at is null
$function$;

revoke all on function public.soolgyul_friend_search(uuid, text) from public, anon, authenticated;
grant execute on function public.soolgyul_friend_search(uuid, text) to service_role;

-- p_user_id asks p_target_id to be friends. Answers a status, never an error:
--   requested (asked now, or asked before), friends (the target had asked
--   too, so they are friends now), already, self, not_found (no active member).
-- friends carries the friend; friends and a request made now carry by, the
-- name of p_user_id, for the notice to the target.
create function public.soolgyul_request_friend(p_user_id uuid, p_target_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  target_name text;
  my_name text;
  target_found boolean;
  inserted integer;
begin
  if p_user_id = p_target_id then
    return jsonb_build_object('status', 'self');
  end if;
  select nullif(btrim(target.display_name), ''), true into target_name, target_found
  from public.users target
  where target.id = p_target_id and target.account_status = 'active' and target.purged_at is null;
  if target_found is null then
    return jsonb_build_object('status', 'not_found');
  end if;
  select nullif(btrim(member.display_name), '') into my_name from public.users member where member.id = p_user_id;
  if exists (
    select 1 from public.user_friends pair
    where pair.user_low = least(p_user_id, p_target_id) and pair.user_high = greatest(p_user_id, p_target_id)
  ) then
    return jsonb_build_object('status', 'already', 'friend', jsonb_build_object('id', p_target_id, 'name', target_name));
  end if;
  if exists (
    select 1 from public.user_friend_requests asked
    where asked.requester_id = p_target_id and asked.target_id = p_user_id
  ) then
    perform public.soolgyul_befriend(p_user_id, p_target_id);
    return jsonb_build_object(
      'status', 'friends',
      'friend', jsonb_build_object('id', p_target_id, 'name', target_name),
      'by', my_name);
  end if;
  insert into public.user_friend_requests (requester_id, target_id)
  values (p_user_id, p_target_id)
  on conflict do nothing;
  get diagnostics inserted = row_count;
  return jsonb_build_object('status', 'requested')
    || case when inserted > 0 then jsonb_build_object('by', my_name) else '{}'::jsonb end;
end;
$function$;

revoke all on function public.soolgyul_request_friend(uuid, uuid) from public, anon, authenticated;
grant execute on function public.soolgyul_request_friend(uuid, uuid) to service_role;

-- The requests made to p_user_id by active members, the newest first.
create function public.soolgyul_friend_requests_of(p_user_id uuid)
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', requester.id,
      'name', nullif(btrim(requester.display_name), ''),
      'requested_at', asked.created_at)
    order by asked.created_at desc, requester.id), '[]'::jsonb)
  from public.user_friend_requests asked
  join public.users requester
    on requester.id = asked.requester_id and requester.account_status = 'active' and requester.purged_at is null
  where asked.target_id = p_user_id
$function$;

revoke all on function public.soolgyul_friend_requests_of(uuid) from public, anon, authenticated;
grant execute on function public.soolgyul_friend_requests_of(uuid) to service_role;

-- p_user_id accepts the request p_requester_id made to them. Answers
--   friends (made now; carries the friend and by, the name of p_user_id),
--   already (no request, but they are friends), not_found (no request).
create function public.soolgyul_accept_friend_request(p_user_id uuid, p_requester_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  requester_name text;
  requester_found boolean;
begin
  select nullif(btrim(requester.display_name), ''), true into requester_name, requester_found
  from public.users requester
  where requester.id = p_requester_id and requester.account_status = 'active' and requester.purged_at is null;
  if requester_found is null then
    return jsonb_build_object('status', 'not_found');
  end if;
  if not exists (
    select 1 from public.user_friend_requests asked
    where asked.requester_id = p_requester_id and asked.target_id = p_user_id
  ) then
    return case when exists (
      select 1 from public.user_friends pair
      where pair.user_low = least(p_user_id, p_requester_id) and pair.user_high = greatest(p_user_id, p_requester_id)
    ) then jsonb_build_object('status', 'already', 'friend', jsonb_build_object('id', p_requester_id, 'name', requester_name))
    else jsonb_build_object('status', 'not_found') end;
  end if;
  perform public.soolgyul_befriend(p_user_id, p_requester_id);
  return jsonb_build_object(
    'status', 'friends',
    'friend', jsonb_build_object('id', p_requester_id, 'name', requester_name),
    'by', (select nullif(btrim(member.display_name), '') from public.users member where member.id = p_user_id));
end;
$function$;

revoke all on function public.soolgyul_accept_friend_request(uuid, uuid) from public, anon, authenticated;
grant execute on function public.soolgyul_accept_friend_request(uuid, uuid) to service_role;

-- Takes away the request p_requester_id made to p_user_id (decline), or the
-- one p_user_id made to p_requester_id (p_cancel). Nothing there is no error.
create function public.soolgyul_drop_friend_request(p_user_id uuid, p_other uuid, p_cancel boolean)
returns void
language sql
security definer
set search_path to ''
as $function$
  delete from public.user_friend_requests asked
  where case when p_cancel
    then asked.requester_id = p_user_id and asked.target_id = p_other
    else asked.requester_id = p_other and asked.target_id = p_user_id end
$function$;

revoke all on function public.soolgyul_drop_friend_request(uuid, uuid, boolean) from public, anon, authenticated;
grant execute on function public.soolgyul_drop_friend_request(uuid, uuid, boolean) to service_role;
