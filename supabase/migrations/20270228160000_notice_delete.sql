-- 알림함: a member deletes a notice of theirs (swiped away in the app), and a
-- friend request's notice goes once the two are friends, by an accept, by
-- asking back or by a share link: the request has been answered. Request
-- notices kept after an accept are removed now.
set local lock_timeout = '5s';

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
  delete from public.user_notices notice
  where notice.kind = 'friend_request'
    and ((notice.user_id = p_one and notice.actor_id = p_other)
      or (notice.user_id = p_other and notice.actor_id = p_one));
  return true;
end;
$function$;

delete from public.user_notices notice
where notice.kind = 'friend_request'
  and exists (
    select 1 from public.user_friends pair
    where pair.user_low = least(notice.user_id, notice.actor_id)
      and pair.user_high = greatest(notice.user_id, notice.actor_id));

-- Deletes the member's notice p_id; another member's notice or none is no error.
create function public.soolgyul_delete_notice(p_user_id uuid, p_id uuid)
returns void
language sql
security definer
set search_path to ''
as $function$
  delete from public.user_notices notice where notice.user_id = p_user_id and notice.id = p_id
$function$;

revoke all on function public.soolgyul_delete_notice(uuid, uuid) from public, anon, authenticated;
grant execute on function public.soolgyul_delete_notice(uuid, uuid) to service_role;
