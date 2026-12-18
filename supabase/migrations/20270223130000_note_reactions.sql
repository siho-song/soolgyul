-- Light reactions on a friend's note (건배, 맛있겠다, 나도 마셔봤어, 같이 마시자):
-- one tap each, a member may set several kinds on a note, each kind once. They
-- send no notice.
set local lock_timeout = '5s';

create table public.note_reactions (
  drink_record_id uuid not null references public.drink_records (id) on delete cascade,
  user_id uuid not null references public.users (id) on delete cascade,
  kind text not null,
  created_at timestamp with time zone not null default now(),
  primary key (drink_record_id, user_id, kind),
  constraint note_reactions_kind_check check (kind in ('cheers', 'yummy', 'tried', 'drink_together'))
);
create index note_reactions_user_idx on public.note_reactions (user_id);
comment on table public.note_reactions is
  'A member''s light reaction (cheers, yummy, tried, drink_together) on a friend''s note; one row per member, note and kind.';

alter table public.note_reactions enable row level security;
revoke all on table public.note_reactions from public, anon, authenticated;
grant all on table public.note_reactions to service_role;

-- Sets the reaction, or clears it when set. Null when the member cannot see
-- the note (not a friend's shown note, or their own). Answers the note's
-- reactions as rows of kind, count and mine for the kinds anyone set.
create function public.soolgyul_toggle_note_reaction(p_user_id uuid, p_record_id uuid, p_kind text)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
begin
  if public.soolgyul_friend_note_owner(p_user_id, p_record_id) is null then
    return null;
  end if;
  delete from public.note_reactions said
  where said.drink_record_id = p_record_id and said.user_id = p_user_id and said.kind = p_kind;
  if not found then
    -- Two taps at once both find nothing to clear: the second keeps the first's row.
    insert into public.note_reactions (drink_record_id, user_id, kind) values (p_record_id, p_user_id, p_kind)
    on conflict do nothing;
  end if;
  return coalesce(public.soolgyul_note_reactions(p_user_id, array[p_record_id]) -> p_record_id::text, '[]'::jsonb);
end;
$function$;

revoke all on function public.soolgyul_toggle_note_reaction(uuid, uuid, text) from public, anon, authenticated;
grant execute on function public.soolgyul_toggle_note_reaction(uuid, uuid, text) to service_role;

-- The reactions of the notes in p_ids as {record id: [{kind, count, mine}]},
-- only the kinds someone set; [mine] says whether p_user_id set it.
create function public.soolgyul_note_reactions(p_user_id uuid, p_ids uuid[])
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select coalesce(jsonb_object_agg(per_note.record_id, per_note.kinds), '{}'::jsonb)
  from (
    select said.drink_record_id::text as record_id,
      jsonb_agg(jsonb_build_object('kind', said.kind, 'count', said.total, 'mine', said.mine) order by said.kind) as kinds
    from (
      select r.drink_record_id, r.kind, count(*)::integer as total, bool_or(r.user_id = p_user_id) as mine
      from public.note_reactions r
      where r.drink_record_id = any (p_ids)
      group by r.drink_record_id, r.kind
    ) said
    group by said.drink_record_id
  ) per_note
$function$;

revoke all on function public.soolgyul_note_reactions(uuid, uuid[]) from public, anon, authenticated;
grant execute on function public.soolgyul_note_reactions(uuid, uuid[]) to service_role;

-- Marks one notice of the member read, or every unread one when p_id is null.
drop function public.soolgyul_notices_read(uuid);
create function public.soolgyul_notices_read(p_user_id uuid, p_id uuid default null)
returns void
language sql
security definer
set search_path to ''
as $function$
  update public.user_notices set read_at = now()
  where user_id = p_user_id and read_at is null and (p_id is null or id = p_id)
$function$;

revoke all on function public.soolgyul_notices_read(uuid, uuid) from public, anon, authenticated;
grant execute on function public.soolgyul_notices_read(uuid, uuid) to service_role;
grant execute on function public.soolgyul_notices_read(uuid, uuid) to service_role;

-- A notice's push carries the notice's id, so a tap can mark that notice read:
-- writing a notice now answers {id} (the existing row's id after a repeat).
drop function public.soolgyul_add_notice(uuid, text, uuid);
create function public.soolgyul_add_notice(p_user_id uuid, p_kind text, p_actor_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  notice_id uuid;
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
  on conflict do nothing
  returning id into notice_id;
  if notice_id is null then
    select old.id into notice_id from public.user_notices old
    where old.user_id = p_user_id and old.kind = p_kind and old.actor_id = p_actor_id
    order by old.created_at desc
    limit 1;
  end if;
  return jsonb_build_object('id', notice_id);
end;
$function$;

revoke all on function public.soolgyul_add_notice(uuid, text, uuid) from public, anon, authenticated;
grant execute on function public.soolgyul_add_notice(uuid, text, uuid) to service_role;
