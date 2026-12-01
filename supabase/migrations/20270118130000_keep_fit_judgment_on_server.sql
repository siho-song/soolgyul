-- Which drinks of a camera or album list 최근 스캔한 술 keeps is decided by
-- the keep-fit-judgment function, which judges the list's drinks itself and
-- keeps those its verdicts show; the app sends the whole list it found and
-- no longer its own choice. The member's keep function gives way to one the
-- function's service role calls for the member.
set local lock_timeout = '5s';

drop function public.soolgyul_keep_my_fit_judgment(text, uuid[], uuid);

-- Keeps [p_drink_ids] for [p_user_id]: a new judgment without
-- [p_judgment_id], or the same one again when more photos or a searched
-- drink joined its list (its time stays). Only published drinks are kept; a
-- list left with none is not. Returns the judgment's id, or null when
-- nothing was kept.
create function public.soolgyul_keep_fit_judgment_for(
  p_user_id uuid,
  p_source text,
  p_drink_ids uuid[],
  p_judgment_id uuid default null
) returns uuid
language plpgsql
security definer
set search_path to ''
as $function$
declare
  kept_ids uuid[];
  kept_id uuid;
begin
  if p_user_id is null
     or not public.soolgyul_account_active(p_user_id)
     or not coalesce(public.soolgyul_adult_profile_complete(p_user_id), false) then
    raise exception using errcode = '42501', message = 'active_account_required';
  end if;
  if p_source is null or p_source not in ('bottle', 'menu', 'album') then
    raise exception using errcode = '22023', message = 'judgment_source_invalid';
  end if;

  -- The published ones, each once, in the order given; at most a hundred.
  select coalesce(array_agg(given.id order by given.place), '{}')
  into kept_ids
  from (
    select distinct on (asked.id) asked.id, asked.place
    from unnest(p_drink_ids) with ordinality as asked (id, place)
    join public.alcohol_items item
      on item.id = asked.id and item.publish_status = 'published'
    order by asked.id, asked.place
  ) given;
  kept_ids := kept_ids[1:100];
  if cardinality(kept_ids) = 0 then
    return null;
  end if;

  if p_judgment_id is not null then
    update public.user_fit_judgments
       set drink_ids = kept_ids
     where id = p_judgment_id
       and user_id = p_user_id
       and source = p_source
    returning id into kept_id;
    if kept_id is null then
      raise exception using errcode = 'P0002', message = 'judgment_not_found';
    end if;
    return kept_id;
  end if;

  insert into public.user_fit_judgments (user_id, source, drink_ids)
  values (p_user_id, p_source, kept_ids)
  returning id into kept_id;

  -- Only the last fifty stay.
  delete from public.user_fit_judgments old
  where old.user_id = p_user_id
    and old.id not in (
      select kept.id
      from public.user_fit_judgments kept
      where kept.user_id = p_user_id
      order by kept.judged_at desc, kept.id desc
      limit 50
    );
  return kept_id;
end
$function$;

revoke all on function public.soolgyul_keep_fit_judgment_for(uuid, text, uuid[], uuid) from public, anon, authenticated;
grant execute on function public.soolgyul_keep_fit_judgment_for(uuid, text, uuid[], uuid) to service_role;
