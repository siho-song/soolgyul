-- 친구: 회원마다 초대 링크에 싣는 긴 값을 두고, 그것으로 서로 친구를 맺는다.
-- 친구 한 쌍은 한 줄이고, 어느 쪽이든 끊을 수 있다.
set local lock_timeout = '5s';

create table public.user_friends (
  -- The pair once, the smaller id first.
  user_low uuid not null references public.users (id) on delete cascade,
  user_high uuid not null references public.users (id) on delete cascade,
  created_at timestamp with time zone not null default now(),
  primary key (user_low, user_high),
  constraint user_friends_order_check check (user_low < user_high)
);
create index user_friends_high_idx on public.user_friends (user_high);

comment on table public.user_friends is
  'Two members who are friends: made by one''s invitation, ended by either.';

-- A member's invitation to be their friend: the long value a link carries.
-- It lasts a day from when it was made; asking after that makes a new one.
create table public.user_friend_invites (
  user_id uuid primary key references public.users (id) on delete cascade,
  invite_token text not null unique check (char_length(invite_token) >= 32),
  expires_at timestamp with time zone not null
);

alter table public.user_friends enable row level security;
alter table public.user_friend_invites enable row level security;
revoke all on table public.user_friends, public.user_friend_invites
  from public, anon, authenticated;
grant all on table public.user_friends, public.user_friend_invites
  to service_role;

-- Makes two members friends. Whether they are friends now.
create function public.soolgyul_befriend(p_one uuid, p_other uuid)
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
  return true;
end;
$function$;

revoke all on function public.soolgyul_befriend(uuid, uuid) from public, anon, authenticated;
grant execute on function public.soolgyul_befriend(uuid, uuid) to service_role;

-- The member's invitation: the one that still lasts, or a new one lasting
-- p_valid_hours.
create function public.soolgyul_friend_invite_for(p_user_id uuid, p_valid_hours integer)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  held public.user_friend_invites;
begin
  if not exists (
    select 1 from public.users member where member.id = p_user_id and member.account_status = 'active'
  ) then
    raise exception using errcode = '42501', message = 'active_account_required';
  end if;
  -- Invitations past their time are dropped.
  delete from public.user_friend_invites gone where gone.expires_at <= now();
  select * into held from public.user_friend_invites mine where mine.user_id = p_user_id;
  if held.user_id is null then
    insert into public.user_friend_invites (user_id, invite_token, expires_at)
    values (
      p_user_id,
      replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''),
      now() + make_interval(hours => p_valid_hours))
    returning * into held;
  end if;
  return jsonb_build_object('token', held.invite_token, 'expires_at', held.expires_at);
end;
$function$;

revoke all on function public.soolgyul_friend_invite_for(uuid, integer) from public, anon, authenticated;
grant execute on function public.soolgyul_friend_invite_for(uuid, integer) to service_role;

-- Whose invitation a link's token is, for the page the link opens: the
-- inviting member's name. Null when the
-- invitation is gone or past its time.
create function public.soolgyul_friend_invite_of(p_token text)
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select jsonb_build_object('user_id', member.id, 'name', nullif(btrim(member.display_name), ''))
  from public.user_friend_invites held
  join public.users member on member.id = held.user_id and member.account_status = 'active'
  where held.invite_token = p_token and held.expires_at > now()
$function$;

revoke all on function public.soolgyul_friend_invite_of(text) from public, anon, authenticated;
grant execute on function public.soolgyul_friend_invite_of(text) to service_role;

-- Takes a friend invitation by its link's token. Answers
-- a status, never an error, for what a person can run into:
--   friends (made now), already, self (their own invitation), not_found
--   (none or past its time).
-- friends and already carry the friend.
create function public.soolgyul_accept_friend_invite(
  p_user_id uuid,
  p_token text
) returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  inviter public.users;
  was_friend boolean;
begin
  select member.* into inviter
  from public.user_friend_invites held
  join public.users member on member.id = held.user_id and member.account_status = 'active'
  where held.invite_token = p_token and held.expires_at > now();
  if inviter.id is null then
    return jsonb_build_object('status', 'not_found');
  end if;
  if inviter.id = p_user_id then
    return jsonb_build_object('status', 'self');
  end if;
  was_friend := exists (
    select 1 from public.user_friends pair
    where pair.user_low = least(p_user_id, inviter.id) and pair.user_high = greatest(p_user_id, inviter.id));
  if not was_friend then
    perform public.soolgyul_befriend(p_user_id, inviter.id);
  end if;
  return jsonb_build_object(
    'status', case when was_friend then 'already' else 'friends' end,
    'friend', jsonb_build_object('id', inviter.id, 'name', nullif(btrim(inviter.display_name), '')));
end;
$function$;

revoke all on function public.soolgyul_accept_friend_invite(uuid, text) from public, anon, authenticated;
grant execute on function public.soolgyul_accept_friend_invite(uuid, text) to service_role;

-- The member's friends with an active account, the newest first.
create function public.soolgyul_friends_of(p_user_id uuid)
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', friend.id,
      'name', nullif(btrim(friend.display_name), ''))
    order by pair.created_at desc, friend.id), '[]'::jsonb)
  from public.user_friends pair
  join public.users friend
    on friend.id = case when pair.user_low = p_user_id then pair.user_high else pair.user_low end
   and friend.account_status = 'active'
  where pair.user_low = p_user_id or pair.user_high = p_user_id
$function$;

revoke all on function public.soolgyul_friends_of(uuid) from public, anon, authenticated;
grant execute on function public.soolgyul_friends_of(uuid) to service_role;

-- Ends a friendship.
create function public.soolgyul_end_friendship(p_user_id uuid, p_other uuid)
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
end;
$function$;

revoke all on function public.soolgyul_end_friendship(uuid, uuid) from public, anon, authenticated;
grant execute on function public.soolgyul_end_friendship(uuid, uuid) to service_role;
