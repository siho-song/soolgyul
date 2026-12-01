-- The camera, menu and album lists are held by the server: each photo or
-- drink a member adds goes to the server under the judgment's id, which the
-- app makes when the judgment begins, and the server answers the whole list.
-- A judgment remembers whether drinks were found that it does not show, and
-- counts its changes so the app can tell the newest of two answers. A
-- judgment that found only drinks it does not show has no drinks and stays
-- off 최근 스캔한 술. A label the camera found or missed is counted by the
-- server, which knows what it searched by.

alter table public.user_fit_judgments
  add column left_out boolean not null default false,
  add column revision integer not null default 0;

alter table public.user_fit_judgments
  drop constraint user_fit_judgments_drinks_check;
alter table public.user_fit_judgments
  add constraint user_fit_judgments_drinks_check
    check (cardinality(drink_ids) <= 100);

drop function public.soolgyul_keep_fit_judgment_for(uuid, text, uuid[], uuid);
-- photo-drinks no longer reads its drinks itself: the list does.
drop function public.soolgyul_catalog_drinks(uuid[]);

-- One judgment's list as the fit list starts from it: the published drinks
-- in the order found.
create function public.soolgyul_fit_list_view(p_judgment public.user_fit_judgments)
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select jsonb_build_object(
    'judgment_id', p_judgment.id,
    'revision', p_judgment.revision,
    'left_out', p_judgment.left_out,
    'drinks', coalesce((
      select jsonb_agg(drink.view order by found.place)
      from unnest(p_judgment.drink_ids) with ordinality as found (id, place)
      cross join lateral (select public.soolgyul_drink_view(found.id) as view) drink
      where drink.view is not null
    ), '[]'::jsonb)
  );
$function$;

revoke all on function public.soolgyul_fit_list_view(public.user_fit_judgments) from public, anon, authenticated;

-- Adds [p_drink_ids] (the published ones not on it yet, in the order given)
-- to the member's judgment [p_judgment_id], making it when it is new. The
-- list after, as soolgyul_fit_list_view gives it.
create function public.soolgyul_add_to_fit_list_for(
  p_user_id uuid,
  p_judgment_id uuid,
  p_source text,
  p_drink_ids uuid[],
  p_left_out boolean
) returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  added uuid[];
  held public.user_fit_judgments;
begin
  if p_user_id is null
     or not public.soolgyul_account_active(p_user_id)
     or not coalesce(public.soolgyul_adult_profile_complete(p_user_id), false) then
    raise exception using errcode = '42501', message = 'active_account_required';
  end if;
  if p_source is null or p_source not in ('bottle', 'menu', 'album') then
    raise exception using errcode = '22023', message = 'judgment_source_invalid';
  end if;
  if p_judgment_id is null then
    raise exception using errcode = 'P0002', message = 'judgment_not_found';
  end if;

  select coalesce(array_agg(given.id order by given.place), '{}')
  into added
  from (
    select distinct on (asked.id) asked.id, asked.place
    from unnest(coalesce(p_drink_ids, '{}')) with ordinality as asked (id, place)
    join public.alcohol_items item
      on item.id = asked.id and item.publish_status = 'published'
    order by asked.id, asked.place
  ) given;

  select * into held
  from public.user_fit_judgments
  where id = p_judgment_id
  for update;

  if found then
    if held.user_id <> p_user_id or held.source <> p_source then
      raise exception using errcode = 'P0002', message = 'judgment_not_found';
    end if;
  elsif cardinality(added) = 0 and not coalesce(p_left_out, false) then
    -- Nothing to keep: the list stays unmade.
    held.id := p_judgment_id;
    held.drink_ids := '{}';
    held.left_out := false;
    held.revision := 0;
    return public.soolgyul_fit_list_view(held);
  else
    insert into public.user_fit_judgments (id, user_id, source, drink_ids)
    values (p_judgment_id, p_user_id, p_source, '{}')
    on conflict (id) do nothing;
    select * into held
    from public.user_fit_judgments
    where id = p_judgment_id
    for update;
    if held.user_id <> p_user_id or held.source <> p_source then
      raise exception using errcode = 'P0002', message = 'judgment_not_found';
    end if;
    -- Only the last fifty stay.
    delete from public.user_fit_judgments old
    where old.user_id = p_user_id
      and old.id <> p_judgment_id
      and old.id not in (
        select kept.id
        from public.user_fit_judgments kept
        where kept.user_id = p_user_id
        order by kept.judged_at desc, kept.id desc
        limit 50
      );
  end if;

  update public.user_fit_judgments
     set drink_ids = (
           held.drink_ids || array(
             select new_id
             from unnest(added) with ordinality as fresh (new_id, place)
             where not new_id = any (held.drink_ids)
             order by place
           )
         )[1:100],
         left_out = held.left_out or coalesce(p_left_out, false),
         revision = held.revision + 1
   where id = p_judgment_id
  returning * into held;
  return public.soolgyul_fit_list_view(held);
end
$function$;

revoke all on function public.soolgyul_add_to_fit_list_for(uuid, uuid, text, uuid[], boolean) from public, anon, authenticated;
grant execute on function public.soolgyul_add_to_fit_list_for(uuid, uuid, text, uuid[], boolean) to service_role;

-- The member's judgment [p_judgment_id] as soolgyul_fit_list_view gives it.
create function public.soolgyul_get_fit_list_for(
  p_user_id uuid,
  p_judgment_id uuid
) returns jsonb
language plpgsql
stable
security definer
set search_path to ''
as $function$
declare
  held public.user_fit_judgments;
begin
  if p_user_id is null or not public.soolgyul_account_active(p_user_id) then
    raise exception using errcode = '42501', message = 'active_account_required';
  end if;
  select * into held
  from public.user_fit_judgments
  where id = p_judgment_id and user_id = p_user_id;
  if not found then
    raise exception using errcode = 'P0002', message = 'judgment_not_found';
  end if;
  return public.soolgyul_fit_list_view(held);
end
$function$;

revoke all on function public.soolgyul_get_fit_list_for(uuid, uuid) from public, anon, authenticated;
grant execute on function public.soolgyul_get_fit_list_for(uuid, uuid) to service_role;

-- A label the camera found or missed is counted by the server, which knows
-- what it searched by; the member's own events still come from the app.
create function public.soolgyul_record_discovery_event_for(
  p_user_id uuid,
  event_kind text,
  event_surface text,
  target_alcohol_item_id uuid default null,
  event_query text default null
) returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  member uuid;
  cleaned text := nullif(left(btrim(regexp_replace(
    coalesce(event_query, ''), '\s+', ' ', 'g')), 120), '');
begin
  if p_user_id is not null then
    -- A reader on the way out is no longer counted.
    -- Nor is an account that has not finished signing up.
    if not public.soolgyul_account_active(p_user_id)
      or not public.soolgyul_adult_profile_complete(p_user_id) then
      return;
    end if;
    member := p_user_id;
    if (select count(*) from public.drink_discovery_events
        where user_id = member
          and occurred_at > statement_timestamp() - interval '1 hour') >= 300 then
      return;
    end if;
  elsif (select count(*) from public.drink_discovery_events
         where user_id is null
           and occurred_at > statement_timestamp() - interval '1 minute') >= 600 then
    return;
  end if;
  insert into public.drink_discovery_events
    (kind, surface, alcohol_item_id, query_text, user_id)
  values (event_kind, event_surface, target_alcohol_item_id, cleaned, member);
exception
  when check_violation or foreign_key_violation then
    raise exception 'discovery_event_invalid' using errcode = '22023';
end;
$function$;

revoke all on function public.soolgyul_record_discovery_event_for(uuid, text, text, uuid, text) from public, anon, authenticated;
grant execute on function public.soolgyul_record_discovery_event_for(uuid, text, text, uuid, text) to service_role;

create or replace function public.soolgyul_record_discovery_event(
  event_kind text,
  event_surface text,
  target_alcohol_item_id uuid default null,
  event_query text default null
) returns void
language sql
security definer
set search_path to ''
as $function$
  select public.soolgyul_record_discovery_event_for(
    auth.uid(), event_kind, event_surface, target_alcohol_item_id, event_query
  );
$function$;
