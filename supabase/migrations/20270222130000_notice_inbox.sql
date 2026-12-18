-- 알림함: every notice a friend's action sends (a request, a new friend) is
-- also kept per member, so one with pushes off still sees it in the app. A
-- request notice is removed when the request is declined or taken back; once
-- accepted it stays and shows that they are friends. Ending a friendship
-- removes nothing.
set local lock_timeout = '5s';

create table public.user_notices (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users (id) on delete cascade,
  kind text not null,
  actor_id uuid not null references public.users (id) on delete cascade,
  created_at timestamp with time zone not null default now(),
  read_at timestamp with time zone,
  constraint user_notices_kind_check check (kind in ('friend_request', 'friend_made')),
  constraint user_notices_other_check check (user_id <> actor_id)
);
create index user_notices_newest_idx on public.user_notices (user_id, created_at desc, id desc);
-- One request notice per asker.
create unique index user_notices_request_once on public.user_notices (user_id, actor_id) where kind = 'friend_request';

comment on table public.user_notices is
  'A member''s inbox: one row per notice (friend_request, friend_made), newest first. actor_id is the other member.';

alter table public.user_notices enable row level security;
revoke all on table public.user_notices from public, anon, authenticated;
grant all on table public.user_notices to service_role;

-- Writes one notice to p_user_id. A request notice replaces an older one from
-- the same asker (kept after an accepted request that was later ended); a
-- repeat of a request notice writes nothing.
create function public.soolgyul_add_notice(p_user_id uuid, p_kind text, p_actor_id uuid)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
begin
  if p_kind = 'friend_request' then
    delete from public.user_notices old
    where old.user_id = p_user_id and old.actor_id = p_actor_id and old.kind = 'friend_request'
      and old.created_at < coalesce((
        select asked.created_at from public.user_friend_requests asked
        where asked.requester_id = p_actor_id and asked.target_id = p_user_id), old.created_at);
  end if;
  insert into public.user_notices (user_id, kind, actor_id)
  values (p_user_id, p_kind, p_actor_id)
  on conflict do nothing;
end;
$function$;

revoke all on function public.soolgyul_add_notice(uuid, text, uuid) from public, anon, authenticated;
grant execute on function public.soolgyul_add_notice(uuid, text, uuid) to service_role;

-- The notices a member sees: those of active members, a request only while it
-- is pending or once they are friends (a declined or taken-back one is gone).
create function public.soolgyul_visible_notices(p_user_id uuid)
returns table (
  id uuid, kind text, actor_id uuid, actor_name text,
  created_at timestamp with time zone, read_at timestamp with time zone,
  request_state text)
language sql
stable
security definer
set search_path to ''
as $function$
  select * from (
    select n.id, n.kind, n.actor_id, nullif(btrim(actor.display_name), '') as actor_name,
      n.created_at, n.read_at,
      case when n.kind = 'friend_request' then
        case
          when exists (
            select 1 from public.user_friend_requests asked
            where asked.requester_id = n.actor_id and asked.target_id = n.user_id) then 'pending'
          when exists (
            select 1 from public.user_friends pair
            where pair.user_low = least(n.user_id, n.actor_id) and pair.user_high = greatest(n.user_id, n.actor_id)) then 'friends'
        end
      end as request_state
    from public.user_notices n
    join public.users actor on actor.id = n.actor_id and actor.account_status = 'active' and actor.purged_at is null
    where n.user_id = p_user_id
  ) shown
  where shown.kind <> 'friend_request' or shown.request_state is not null
$function$;

revoke all on function public.soolgyul_visible_notices(uuid) from public, anon, authenticated;

-- A page of the inbox, the newest first: at most p_limit created before
-- p_before (every one when null), with the unread count of the whole inbox.
create function public.soolgyul_notices_of(p_user_id uuid, p_before timestamp with time zone, p_limit integer)
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select jsonb_build_object(
    'items', coalesce(jsonb_agg(jsonb_build_object(
        'id', page.id,
        'kind', page.kind,
        'created_at', page.created_at,
        'read', page.read_at is not null,
        'actor_id', page.actor_id,
        'actor_name', page.actor_name,
        'request_state', page.request_state)
      order by page.created_at desc, page.id desc), '[]'::jsonb),
    'unread', (select count(*)::integer from public.soolgyul_visible_notices(p_user_id) seen where seen.read_at is null))
  from (
    select * from public.soolgyul_visible_notices(p_user_id) seen
    where p_before is null or seen.created_at < p_before
    order by seen.created_at desc, seen.id desc
    limit p_limit
  ) page
$function$;

revoke all on function public.soolgyul_notices_of(uuid, timestamp with time zone, integer) from public, anon, authenticated;
grant execute on function public.soolgyul_notices_of(uuid, timestamp with time zone, integer) to service_role;

create function public.soolgyul_notices_unread(p_user_id uuid)
returns integer
language sql
stable
security definer
set search_path to ''
as $function$
  select count(*)::integer from public.soolgyul_visible_notices(p_user_id) seen where seen.read_at is null
$function$;

revoke all on function public.soolgyul_notices_unread(uuid) from public, anon, authenticated;
grant execute on function public.soolgyul_notices_unread(uuid) to service_role;

create function public.soolgyul_notices_read(p_user_id uuid)
returns void
language sql
security definer
set search_path to ''
as $function$
  update public.user_notices set read_at = now() where user_id = p_user_id and read_at is null
$function$;

revoke all on function public.soolgyul_notices_read(uuid) from public, anon, authenticated;
grant execute on function public.soolgyul_notices_read(uuid) to service_role;

-- Declining or taking back a request also removes its notice (only while the
-- request is there, so an accepted one's notice stays).
create or replace function public.soolgyul_drop_friend_request(p_user_id uuid, p_other uuid, p_cancel boolean)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  asker uuid := case when p_cancel then p_user_id else p_other end;
  asked_member uuid := case when p_cancel then p_other else p_user_id end;
begin
  if exists (
    select 1 from public.user_friend_requests asked
    where asked.requester_id = asker and asked.target_id = asked_member
  ) then
    delete from public.user_notices notice
    where notice.user_id = asked_member and notice.actor_id = asker and notice.kind = 'friend_request';
    delete from public.user_friend_requests asked
    where asked.requester_id = asker and asked.target_id = asked_member;
  end if;
end;
$function$;
