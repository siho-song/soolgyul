-- A name is looked for in every 주종, whichever 주종 chip is on (user,
-- 2026-12-20: "기본적으로는 전체 주종내에서 검색이되어야한다"). A web visitor has
-- no 관심 주종, so the first chip, 와인, was on, and 아드벡 answered nothing.
-- The chip now picks only the 자주 찾는 술 shown before anything is typed.
set local lock_timeout = '5s';

-- The contract's CatalogSearchAnswer: a page of twenty, whether more
-- follow, and the line to show. A typed name is looked for in every 주종;
-- [p_kind] is kept for the callers that still send it and is not used.
create or replace function public.soolgyul_search_catalog(
  p_query text,
  p_offset integer default 0,
  p_kind text default null
)
 returns jsonb
 language sql
 stable
 security definer
 set search_path to ''
as $function$
  with page as (
    select greatest(coalesce(p_offset, 0), 0) as offset_by, 20 as size
  ),
  answer as (
    select public.soolgyul_catalog_name_search(p_query, page.size, page.offset_by, null) as body
    from page
  ),
  found as (
    select row.value, row.place
    from answer
    cross join lateral jsonb_array_elements(answer.body -> 'results') with ordinality as row (value, place)
  ),
  told as (
    select coalesce((
      select found.value ->> 'match_kind' <> 'exact'
      from found
      order by found.place
      limit 1
    ), false) as guesses
  )
  select jsonb_build_object(
    'drinks', coalesce((
      select jsonb_agg(public.soolgyul_drink_json(
        (found.value ->> 'id')::uuid,
        found.value ->> 'name_ko',
        found.value ->> 'name_en',
        found.value ->> 'category_key',
        found.value ->> 'style_key',
        found.value ->> 'style_label',
        (found.value ->> 'abv_percent')::numeric,
        found.value ->> 'media_path',
        found.value ->> 'country_code',
        found.value ->> 'region') order by found.place)
      from found
    ), '[]'::jsonb),
    'note', public.soolgyul_catalog_search_note(answer.body ->> 'not_carried', told.guesses),
    'guesses', told.guesses,
    -- A full page has more when the search answers past it.
    'has_more', (select count(*) from found) = page.size and exists (
      select 1
      from public.soolgyul_search_alcohol_catalog(p_query, 1, page.offset_by + page.size, null)
    )
  )
  from answer, told, page
$function$;

revoke all on function public.soolgyul_search_catalog(text, integer, text) from public;
