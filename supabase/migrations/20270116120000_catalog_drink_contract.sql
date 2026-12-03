-- The app receives every catalog drink as the contract's Drink
-- (contracts/openapi.yaml), built here once: its category for the record
-- questions and its photo URL are decided by the server, not by the app.
-- The search answers its own note, whether its drinks are guesses and
-- whether another page follows; the 자주 찾는 술 are chosen here; the label
-- searches answer Drinks; saved drinks and 최근 스캔한 술 list Drinks. A
-- drink is saved through the save-drink function, which judges the fit
-- itself, so the app no longer sends a badge. The functions the app no
-- longer calls are closed to it.
set local lock_timeout = '5s';

-- What the record questions call a drink, by its 주종 and kind.
create function public.soolgyul_drink_category(p_category_key text, p_style_key text)
 returns text
 language sql
 immutable
 set search_path to ''
as $function$
  select case p_category_key
    when 'wine' then case p_style_key
      when 'red_wine' then 'red_wine'
      when 'white_wine' then 'white_wine'
      when 'sparkling_wine' then 'sparkling_wine'
      else 'other' end
    when 'whisky' then 'whisky'
    when 'sake' then 'sake'
    when 'korean_traditional' then 'korean_traditional'
    else 'other' end
$function$;

-- The contract's Drink from a catalog read's fields.
create function public.soolgyul_drink_json(
  p_id uuid,
  p_name text,
  p_name_en text,
  p_category_key text,
  p_style_key text,
  p_style_label text,
  p_abv numeric,
  p_media_path text,
  p_country_code text,
  p_region text
)
 returns jsonb
 language sql
 immutable
 set search_path to ''
as $function$
  select jsonb_build_object(
    'id', p_id,
    'name', p_name,
    'name_en', nullif(btrim(p_name_en), ''),
    'category', public.soolgyul_drink_category(p_category_key, p_style_key),
    'category_key', p_category_key,
    'style_key', p_style_key,
    'style_label', nullif(p_style_label, ''),
    'abv', p_abv,
    'country_code', nullif(btrim(p_country_code), ''),
    'region', nullif(btrim(p_region), ''),
    'photo_url', public.soolgyul_catalog_photo_url(p_media_path))
$function$;

-- One published drink as the contract's Drink; null for any other.
create function public.soolgyul_drink_view(p_item_id uuid)
 returns jsonb
 language sql
 stable
 set search_path to ''
as $function$
  select public.soolgyul_drink_json(
    item.id, item.name_ko, item.name_en, category.category_key, item.style_key,
    coalesce(style_term.label_ko, category.name_ko), item.abv_percent,
    (
      select media.media_path
      from public.catalog_media_assets media
      where media.alcohol_item_id = item.id
        and media.publish_status = 'published'
        and media.published_at is not null
    ),
    item.country_code, region_term.label_ko)
  from public.alcohol_items item
  join public.alcohol_categories category on category.id = item.alcohol_category_id
  left join public.catalog_taxonomy style_term
    on style_term.term_type = 'style'
    and style_term.term_key = item.style_key
    and style_term.is_active
  left join public.catalog_taxonomy region_term
    on region_term.term_type = 'region'
    and region_term.term_key = item.region_key
  where item.id = p_item_id
    and item.publish_status = 'published'
$function$;

-- The published drinks of [p_ids] as Drinks, in that order, each once: the
-- drinks a photo's list named, for the photo-drinks function.
create function public.soolgyul_catalog_drinks(p_ids uuid[])
 returns jsonb
 language sql
 stable
 security definer
 set search_path to ''
as $function$
  select coalesce(jsonb_agg(asked.drink order by asked.place), '[]'::jsonb)
  from (
    select distinct on (wanted.id) wanted.place, public.soolgyul_drink_view(wanted.id) as drink
    from unnest(p_ids) with ordinality as wanted (id, place)
    order by wanted.id, wanted.place
  ) asked
  where asked.drink is not null
$function$;

revoke all on function public.soolgyul_drink_category(text, text) from public, anon, authenticated;
revoke all on function public.soolgyul_drink_json(uuid, text, text, text, text, text, numeric, text, text, text) from public, anon, authenticated;
revoke all on function public.soolgyul_drink_view(uuid) from public, anon, authenticated;
revoke all on function public.soolgyul_catalog_drinks(uuid[]) from public, anon, authenticated;
grant execute on function public.soolgyul_catalog_drinks(uuid[]) to service_role;

-- The line a search shows with its answer: that the catalog does not carry
-- the drink, or that the drinks are only like what was typed.
create function public.soolgyul_catalog_search_note(p_not_carried text, p_guesses boolean)
 returns text
 language sql
 immutable
 set search_path to ''
as $function$
  select case
    when p_not_carried = 'not_listed' then '찾으시는 술은 아직 술결에 등록되지 않았어요.'
    when kind.subject is not null then '술결은 와인, 위스키, 사케, 전통주를 다뤄요. ' || kind.subject || ' 다루지 않아요.'
    when p_guesses then '입력하신 이름과 비슷한 술이에요.'
  end
  from (
    select case p_not_carried
      when 'beer' then '맥주는'
      when 'soju' then '일반 소주는'
      when 'liqueur' then '리큐르는'
      when 'gin' then '진은'
      when 'vodka' then '보드카는'
      when 'rum' then '럼은'
      when 'tequila' then '테킬라는'
      when 'brandy' then '브랜디와 코냑은'
      when 'baijiu' then '고량주와 백주는'
      when 'mass_market' then '마트에서 흔히 파는 막걸리·청주·매실주는'
    end as subject
  ) kind
$function$;

revoke all on function public.soolgyul_catalog_search_note(text, boolean) from public, anon, authenticated;

-- The name search as rows stays for the server (the photo-drinks
-- function); the app asks the contract's searchCatalog below.
alter function public.soolgyul_search_catalog(text, integer, integer)
  rename to soolgyul_catalog_name_search;
revoke all on function public.soolgyul_catalog_name_search(text, integer, integer) from public, anon, authenticated;
grant execute on function public.soolgyul_catalog_name_search(text, integer, integer) to service_role;

-- The contract's CatalogSearchAnswer: a page of twenty, whether more
-- follow, and the line to show.
create function public.soolgyul_search_catalog(p_query text, p_offset integer default 0)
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
    select public.soolgyul_catalog_name_search(p_query, page.size, page.offset_by) as body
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
      from public.soolgyul_search_alcohol_catalog(p_query, 1, page.offset_by + page.size)
    )
  )
  from answer, told, page
$function$;

revoke all on function public.soolgyul_search_catalog(text, integer) from public;
grant execute on function public.soolgyul_search_catalog(text, integer) to anon, authenticated, service_role;

-- The 자주 찾는 술 before anything is typed: three bottles from what each
-- group buys more of (card and convenience-store sales: single malts for
-- men in their 20s; moscato, chardonnay and takju for women), then two
-- shared ones. A guest, a member of no stated gender and the first
-- record's search for everyone see the men's list. A name the catalog does
-- not carry is left out.
create function public.soolgyul_get_suggested_drinks(p_for_everyone boolean default false)
 returns jsonb
 language sql
 stable
 security definer
 set search_path to ''
as $function$
  with list as (
    select case
      when not coalesce(p_for_everyone, false) and exists (
        select 1 from public.users member
        where member.id = auth.uid() and member.gender = 'female'
      ) then array[
        '칸티 모스카토 다스티 DOCG',
        '몬테스 알파 샤르도네',
        '복순도가 손막걸리',
        '조니워커 블랙 라벨',
        '닷사이 준마이 다이긴죠 45']
      else array[
        '발베니 더블우드 12년',
        '글렌피딕 15년',
        '화요 25',
        '조니워커 블랙 라벨',
        '닷사이 준마이 다이긴죠 45']
    end as names
  )
  select coalesce(jsonb_agg(named.drink order by named.place), '[]'::jsonb)
  from list
  cross join lateral unnest(list.names) with ordinality as wanted (name, place)
  cross join lateral (
    select wanted.place, public.soolgyul_drink_view(item.id) as drink
    from public.alcohol_items item
    where item.name_ko = wanted.name
      and item.publish_status = 'published'
    order by item.id
    limit 1
  ) named
  where named.drink is not null
$function$;

revoke all on function public.soolgyul_get_suggested_drinks(boolean) from public;
grant execute on function public.soolgyul_get_suggested_drinks(boolean) to anon, authenticated, service_role;

-- The label searches as the contract's LabelLineDrink and LabelWordDrink.
-- The row functions they read stay for the label bench (service role).
create function public.soolgyul_find_label_line_drinks(p_lines text[])
 returns jsonb
 language sql
 stable
 security definer
 set search_path to ''
as $function$
  select coalesce(jsonb_agg(jsonb_build_object(
    'line', found.query_index - 1,
    'drink', public.soolgyul_drink_json(
      found.id, found.name_ko, found.name_en, found.category_key, found.style_key,
      found.style_label, found.abv_percent, found.media_path, found.country_code,
      found.region),
    'label_facts', found.label_facts) order by found.ordinality), '[]'::jsonb)
  from public.soolgyul_search_alcohol_catalog_by_label(p_lines[1:8], 20) with ordinality as found
$function$;

create function public.soolgyul_find_label_word_drinks(
  p_words text[],
  p_also_ids uuid[],
  p_limit integer
)
 returns jsonb
 language sql
 stable
 security definer
 set search_path to ''
as $function$
  select coalesce(jsonb_agg(jsonb_build_object(
    'drink', public.soolgyul_drink_json(
      found.id, found.name_ko, found.name_en, found.category_key, found.style_key,
      found.style_label, found.abv_percent, found.media_path, found.country_code,
      found.region),
    'label_facts', found.label_facts,
    -- A word whose rarity is not known yet says nothing.
    'name_rarity', jsonb_strip_nulls(coalesce(found.name_rarity, '{}'::jsonb)),
    'found', coalesce(found.found, 0)) order by found.ordinality), '[]'::jsonb)
  from public.soolgyul_search_alcohol_catalog_by_label_words(
    coalesce(p_words, '{}'),
    coalesce(p_also_ids, '{}'),
    least(greatest(coalesce(p_limit, 300), 1), 300)
  ) with ordinality as found
$function$;

revoke all on function public.soolgyul_find_label_line_drinks(text[]) from public;
revoke all on function public.soolgyul_find_label_word_drinks(text[], uuid[], integer) from public;
grant execute on function public.soolgyul_find_label_line_drinks(text[]) to anon, authenticated, service_role;
grant execute on function public.soolgyul_find_label_word_drinks(text[], uuid[], integer) to anon, authenticated, service_role;

revoke all on function public.soolgyul_search_alcohol_catalog_batch(text[], integer) from anon, authenticated;
revoke all on function public.soolgyul_search_alcohol_catalog_by_label(text[], integer) from anon, authenticated;
revoke all on function public.soolgyul_search_alcohol_catalog_by_label_words(text[], uuid[], integer) from anon, authenticated;

-- Saved drinks. The badge kept beside a saved drink is the one the
-- save-drink function judges at that moment; the app sends none.
drop function public.soolgyul_save_my_drink(uuid, text);

create function public.soolgyul_save_drink_for(
  p_user_id uuid,
  p_drink_id uuid,
  p_fit_badge text
) returns void
language plpgsql
security definer
set search_path to ''
as $function$
begin
  if p_user_id is null
     or not public.soolgyul_account_active(p_user_id)
     or not coalesce(public.soolgyul_adult_profile_complete(p_user_id), false) then
    raise exception using errcode = '42501', message = 'active_account_required';
  end if;
  if p_fit_badge is not null
     and p_fit_badge not in ('star', 'neutral', 'unfamiliar', 'caution', 'no_info') then
    raise exception using errcode = '22023', message = 'fit_badge_invalid';
  end if;
  if not exists (
    select 1
    from public.alcohol_items item
    where item.id = p_drink_id
      and item.publish_status = 'published'
  ) then
    raise exception using errcode = 'P0002', message = 'drink_not_found';
  end if;

  -- Saving again keeps the first day and the badge judged then.
  insert into public.user_saved_drinks (user_id, alcohol_item_id, fit_badge)
  values (p_user_id, p_drink_id, p_fit_badge)
  on conflict (user_id, alcohol_item_id) do nothing;
end
$function$;

revoke all on function public.soolgyul_save_drink_for(uuid, uuid, text) from public, anon, authenticated;
grant execute on function public.soolgyul_save_drink_for(uuid, uuid, text) to service_role;

drop function public.soolgyul_unsave_my_drink(uuid);

create function public.soolgyul_unsave_my_drink(p_drink_id uuid) returns void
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

  -- Taking out a bottle that is not there is no error.
  delete from public.user_saved_drinks
  where user_id = target_user_id and alcohol_item_id = p_drink_id;
end
$function$;

revoke all on function public.soolgyul_unsave_my_drink(uuid) from public, anon;
grant execute on function public.soolgyul_unsave_my_drink(uuid) to authenticated, service_role;

-- The contract's SavedDrinksAnswer: thirty a page, newest first.
drop function public.soolgyul_my_saved_drinks(integer, integer);

create function public.soolgyul_get_my_saved_drinks(p_offset integer default 0)
 returns jsonb
 language sql
 stable
 security definer
 set search_path to ''
as $function$
  with saved as (
    select kept.alcohol_item_id, kept.created_at as saved_at
    from public.user_saved_drinks kept
    join public.alcohol_items item
      on item.id = kept.alcohol_item_id
      and item.publish_status = 'published'
    where kept.user_id = auth.uid()
      and public.soolgyul_account_active(auth.uid())
  ),
  page as (
    select saved.*
    from saved
    order by saved.saved_at desc, saved.alcohol_item_id desc
    offset greatest(coalesce(p_offset, 0), 0)
    limit 30
  )
  select jsonb_build_object(
    'total', (select count(*) from saved),
    'drinks', coalesce((
      select jsonb_agg(public.soolgyul_drink_view(page.alcohol_item_id)
        order by page.saved_at desc, page.alcohol_item_id desc)
      from page
    ), '[]'::jsonb)
  );
$function$;

revoke all on function public.soolgyul_get_my_saved_drinks(integer) from public, anon;
grant execute on function public.soolgyul_get_my_saved_drinks(integer) to authenticated, service_role;

-- The contract's FitJudgmentsAnswer: each judgment's drinks still
-- published, as Drinks in the order found; a judgment left with none is
-- skipped.
drop function public.soolgyul_my_fit_judgments(text, integer, integer);

create function public.soolgyul_get_my_fit_judgments(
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
  )
  select jsonb_build_object(
    'total', (select count(*) from mine),
    'judgments', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'id', page.id,
          'source', page.source,
          'judged_at', page.judged_at,
          'drinks', (
            select jsonb_agg(drink.view order by found.place)
            from unnest(page.drink_ids) with ordinality as found (id, place)
            cross join lateral (select public.soolgyul_drink_view(found.id) as view) drink
            where drink.view is not null
          )
        )
        order by page.judged_at desc, page.id desc
      )
      from page
    ), '[]'::jsonb)
  );
$function$;

revoke all on function public.soolgyul_get_my_fit_judgments(text, integer, integer) from public, anon;
grant execute on function public.soolgyul_get_my_fit_judgments(text, integer, integer) to authenticated, service_role;
