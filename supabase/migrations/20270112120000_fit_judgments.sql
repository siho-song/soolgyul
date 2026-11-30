-- 최근 판정한 술: each time a member has the camera or an album photo judge
-- bottles (a bottle's label, a menu, a saved photo), the drinks it found are
-- kept as one judgment, so the home and its 더보기 lead back to the list.
-- Kept on the account so the app and the web show the same; the photos are
-- never kept, only the catalog drinks found, in the order found. The faces
-- are drawn from the member's cards when a list is shown, so no badge is
-- stored. The last fifty judgments stay.
--
-- It replaces 20270111120000_recent_fit_drinks (one row per bottle opened,
-- by any way), which never reached production: its table and functions go.
set local lock_timeout = '5s';

drop function if exists public.soolgyul_note_my_fit_view(uuid);
drop function if exists public.soolgyul_my_recent_fit_drinks(integer);
drop function if exists public.soolgyul_clear_my_recent_fit_drinks();
drop table if exists public.user_recent_fit_drinks;

create table public.user_fit_judgments (
  id uuid not null default gen_random_uuid(),
  user_id uuid not null references public.users (id) on delete cascade,
  -- bottle: the label camera; menu: a menu shot; album: a photo picked
  -- from the album.
  source text not null,
  drink_ids uuid[] not null,
  judged_at timestamp with time zone not null default now(),
  constraint user_fit_judgments_pkey primary key (id),
  constraint user_fit_judgments_source_check check (source in ('bottle', 'menu', 'album')),
  constraint user_fit_judgments_drinks_check
    check (cardinality(drink_ids) between 1 and 100)
);

comment on table public.user_fit_judgments is
  'Private owner-only list of the drinks each camera or album judgment found, newest kept.';

create index user_fit_judgments_owner_recent_idx
  on public.user_fit_judgments (user_id, judged_at desc);

-- No client reads or writes the table itself: the functions below do.
alter table public.user_fit_judgments enable row level security;
revoke all on table public.user_fit_judgments from public, anon, authenticated;
grant all on table public.user_fit_judgments to service_role;

-- Keeps a judgment's drinks: a new one without [p_judgment_id], or the same
-- one again when more photos or a searched drink joined its list (its time
-- stays). Only published drinks are kept; a list left with none is not.
-- Returns the judgment's id, or null when nothing was kept.
create function public.soolgyul_keep_my_fit_judgment(
  p_source text,
  p_drink_ids uuid[],
  p_judgment_id uuid default null
) returns uuid
language plpgsql
security definer
set search_path to ''
as $function$
declare
  target_user_id uuid := auth.uid();
  kept_ids uuid[];
  kept_id uuid;
begin
  if target_user_id is null then
    raise exception using errcode = '28000', message = 'authentication_required';
  end if;
  if not public.soolgyul_my_account_ready() then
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
       and user_id = target_user_id
       and source = p_source
    returning id into kept_id;
    if kept_id is null then
      raise exception using errcode = 'P0002', message = 'judgment_not_found';
    end if;
    return kept_id;
  end if;

  insert into public.user_fit_judgments (user_id, source, drink_ids)
  values (target_user_id, p_source, kept_ids)
  returning id into kept_id;

  -- Only the last fifty stay.
  delete from public.user_fit_judgments old
  where old.user_id = target_user_id
    and old.id not in (
      select kept.id
      from public.user_fit_judgments kept
      where kept.user_id = target_user_id
      order by kept.judged_at desc, kept.id desc
      limit 50
    );
  return kept_id;
end
$function$;

-- Takes out the judgments the member picked; one not there is no error.
create function public.soolgyul_delete_my_fit_judgments(p_judgment_ids uuid[]) returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  target_user_id uuid := auth.uid();
begin
  if target_user_id is null then
    raise exception using errcode = '28000', message = 'authentication_required';
  end if;
  if not public.soolgyul_account_active(target_user_id) then
    raise exception using errcode = '42501', message = 'active_account_required';
  end if;
  delete from public.user_fit_judgments
  where id = any (p_judgment_ids) and user_id = target_user_id;
end
$function$;

create function public.soolgyul_clear_my_fit_judgments() returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  target_user_id uuid := auth.uid();
begin
  if target_user_id is null then
    raise exception using errcode = '28000', message = 'authentication_required';
  end if;
  if not public.soolgyul_account_active(target_user_id) then
    raise exception using errcode = '42501', message = 'active_account_required';
  end if;
  delete from public.user_fit_judgments where user_id = target_user_id;
end
$function$;

-- One page of the owner's judgments, newest first, one source or all. Each
-- carries its drinks still published, in the order found, as search result
-- rows so the app lists them like one; a judgment left with none is skipped.
create function public.soolgyul_my_fit_judgments(
  p_source text default null,
  p_offset integer default 0,
  p_limit integer default 20
) returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  with mine as (
    select judgment.id, judgment.source, judgment.judged_at, judgment.drink_ids
    from public.user_fit_judgments judgment
    where judgment.user_id = auth.uid()
      and public.soolgyul_account_active(auth.uid())
      and (p_source is null or judgment.source = p_source)
      and exists (
        select 1
        from public.alcohol_items item
        where item.id = any (judgment.drink_ids)
          and item.publish_status = 'published'
      )
  ),
  page as (
    select mine.*
    from mine
    order by mine.judged_at desc, mine.id desc
    offset greatest(coalesce(p_offset, 0), 0)
    limit least(greatest(coalesce(p_limit, 20), 0), 50)
  ),
  rows as (
    select
      page.id as judgment_id,
      found.place,
      jsonb_build_object(
        'id', item.id::text,
        'name_ko', item.name_ko,
        'name_en', item.name_en,
        'category_key', category.category_key,
        'style_key', item.style_key,
        'style_label', coalesce(style_term.label_ko, category.name_ko),
        'abv_percent', item.abv_percent,
        'media_path', (
          select media.media_path
          from public.catalog_media_assets media
          where media.alcohol_item_id = item.id
            and media.publish_status = 'published'
            and media.published_at is not null
        ),
        'country_code', item.country_code,
        'region', region_term.label_ko
      ) as drink
    from page
    cross join lateral unnest(page.drink_ids) with ordinality as found (id, place)
    join public.alcohol_items item
      on item.id = found.id and item.publish_status = 'published'
    join public.alcohol_categories category
      on category.id = item.alcohol_category_id
    left join public.catalog_taxonomy style_term
      on style_term.term_type = 'style'
      and style_term.term_key = item.style_key
      and style_term.is_active
    left join public.catalog_taxonomy region_term
      on region_term.term_type = 'region'
      and region_term.term_key = item.region_key
  )
  select jsonb_build_object(
    'total', (select count(*) from mine),
    'judgments', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'id', page.id::text,
          'source', page.source,
          'judged_at', page.judged_at,
          'drinks', (
            select jsonb_agg(rows.drink order by rows.place)
            from rows
            where rows.judgment_id = page.id
          )
        )
        order by page.judged_at desc, page.id desc
      )
      from page
    ), '[]'::jsonb)
  );
$function$;

revoke all on function public.soolgyul_keep_my_fit_judgment(text, uuid[], uuid) from public, anon;
revoke all on function public.soolgyul_delete_my_fit_judgments(uuid[]) from public, anon;
revoke all on function public.soolgyul_clear_my_fit_judgments() from public, anon;
revoke all on function public.soolgyul_my_fit_judgments(text, integer, integer) from public, anon;
grant execute on function public.soolgyul_keep_my_fit_judgment(text, uuid[], uuid) to authenticated, service_role;
grant execute on function public.soolgyul_delete_my_fit_judgments(uuid[]) to authenticated, service_role;
grant execute on function public.soolgyul_clear_my_fit_judgments() to authenticated, service_role;
grant execute on function public.soolgyul_my_fit_judgments(text, integer, integer) to authenticated, service_role;
