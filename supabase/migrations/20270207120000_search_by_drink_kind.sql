-- The search screens keep their answers to one 주종 at a time: a row of
-- chips under the field picks it, and the name search, its next pages and
-- the 자주 찾는 술 before anything is typed are of that 주종 alone. The 주종
-- is a catalog category key, the same key a member's 관심 주종 is. Each
-- search takes it as one more optional argument, so a caller that sends
-- none is answered as before. The 자주 찾는 술 of one 주종 are ten bottles
-- chosen by hand for it, the same for everyone; without a 주종 the list
-- stays the five by gender.
set local lock_timeout = '5s';

drop function public.soolgyul_search_catalog(text, integer);
drop function public.soolgyul_catalog_name_search(text, integer, integer);
drop function public.soolgyul_search_alcohol_catalog(text, integer, integer);
drop function public.soolgyul_get_suggested_drinks(boolean);
drop function public.soolgyul_get_suggested_drinks_for(uuid, boolean);

-- The name search, as before, with [target_kind] keeping it to that 주종.
create function public.soolgyul_search_alcohol_catalog(
  target_query text,
  target_limit integer default 20,
  target_offset integer default 0,
  target_kind text default null
) returns table(
  id uuid, name_ko text, name_en text, category_key text, style_key text,
  style_label text, abv_percent numeric, media_path text, country_code text,
  region text, match_kind text
)
language plpgsql stable security definer
set search_path to 'pg_catalog', 'public'
as $$
declare
  plain_query text;
  plain_form text;
  kinds text[];
  countries text[];
  name_query text;
  reworded_query text;
  split_query text;
  page_limit integer := greatest(1, least(coalesce(target_limit, 20), 20));
  page_offset integer := greatest(0, least(coalesce(target_offset, 0), 1000));
  -- The one 주종 a search screen's chip keeps the answer to; null for all.
  wanted text[] := case when target_kind is null then null else array[target_kind] end;
begin
  -- "더" or "the" before a name is not looked for: people say "더 맥캘란"
  -- for bottles named "맥캘란 …", and "더 글렌리벳 …" is found without it.
  plain_query := regexp_replace(trim(coalesce(target_query, '')), '^(더|the)\s+', '', 'i');

  -- A name people use that no bottle is spelled with is looked for as what
  -- it means: all the words together, or one word among them.
  select coalesce(
    (
      select other.means
      from public.catalog_search_other_names as other
      where other.said = public.soolgyul_catalog_compact_text(plain_query)
    ),
    (
      select string_agg(coalesce(other.means, said.word), ' ' order by said.place)
      from regexp_split_to_table(plain_query, '\s+') with ordinality as said(word, place)
      left join public.catalog_search_other_names as other
        on other.said = public.soolgyul_catalog_compact_text(said.word)
      where said.word <> ''
    ),
    ''
  ) into plain_query;

  -- An age as a menu writes it is looked for as its number, unless only the
  -- words as typed name a bottle ("Springbank 10y Palo Cortado Vial").
  plain_form := public.soolgyul_catalog_plain_query(plain_query);
  if plain_form is distinct from plain_query and exists (
    select 1 from public.soolgyul_catalog_exact_matches(plain_form, 1, 0, wanted)
  ) then
    plain_query := plain_form;
  end if;

  -- Words that name a kind of drink or a country narrow the search when a
  -- name is said too; alone they list the bottles people know and pick.
  -- When the narrowed search finds nothing, every word is looked for in the
  -- names as before.
  select
    array_agg(distinct public.soolgyul_catalog_kind_of_word(word))
      filter (where public.soolgyul_catalog_kind_of_word(word) is not null),
    array_agg(distinct public.soolgyul_catalog_country_of_word(word))
      filter (where public.soolgyul_catalog_country_of_word(word) is not null),
    string_agg(word, ' ' order by place)
      filter (where public.soolgyul_catalog_kind_of_word(word) is null
        and public.soolgyul_catalog_country_of_word(word) is null)
  into kinds, countries, name_query
  from regexp_split_to_table(plain_query, '\s+') with ordinality as said(word, place)
  where word <> '';
  -- The chip's 주종 stands for any said: nothing of another is answered,
  -- and nothing typed lists the bottles people know of that 주종.
  if target_kind is not null then
    kinds := wanted;
  end if;

  if (kinds is not null or countries is not null) and name_query is null then
    return query
      select
        item.id, item.name_ko, item.name_en, category.category_key, item.style_key,
        coalesce(style_term.label_ko, category.name_ko), item.abv_percent,
        (
          select media.media_path
          from public.catalog_media_assets as media
          where media.alcohol_item_id = item.id
            and media.publish_status = 'published'
            and media.published_at is not null
        ),
        item.country_code, region_term.label_ko, 'exact'::text
      from public.catalog_search_signals as signal
      join public.alcohol_items as item on item.id = signal.alcohol_item_id
      join public.alcohol_categories as category on category.id = item.alcohol_category_id
      left join public.catalog_taxonomy as style_term
        on style_term.term_type = 'style' and style_term.term_key = item.style_key and style_term.is_active
      left join public.catalog_taxonomy as region_term
        on region_term.term_type = 'region' and region_term.term_key = item.region_key
      where item.publish_status = 'published'
        and category.is_active
        and (kinds is null or category.category_key = any(kinds))
        and (countries is null or item.country_code = any(countries))
        and (signal.known or signal.picks > 0)
      -- One maker's bottles do not fill the list: each maker's first
      -- bottle comes before anyone's second.
      order by
        row_number() over (
          partition by item.producer_id
          order by
            case when signal.known then 3 else 0 end + case when signal.staple then 1 else 0 end + ln(1 + signal.picks) desc,
            item.name_ko
        ),
        case when signal.known then 3 else 0 end + case when signal.staple then 1 else 0 end + ln(1 + signal.picks) desc,
        item.name_ko,
        item.id
      limit page_limit
      offset page_offset;
    if found or page_offset > 0 or target_kind is not null then
      return;
    end if;
  end if;

  -- A bottle named exactly as said is what is asked for, whatever kind or
  -- country its words name ("오미로제 스파클링 와인").
  if (kinds is not null or countries is not null) and name_query is not null and not exists (
    select 1
    from public.alcohol_items as item
    where item.publish_status = 'published'
      and (
        item.search_fold_text like public.soolgyul_fold_korean_sound(plain_query) || ' %'
        or item.search_fold_text like '% ' || public.soolgyul_fold_korean_sound(plain_query) || ' %'
      )
  ) and exists (
    select 1 from public.soolgyul_catalog_exact_matches(name_query, 1, 0, kinds, countries)
  ) then
    return query
      select found.id, found.name_ko, found.name_en, found.category_key, found.style_key,
             found.style_label, found.abv_percent, found.media_path, found.country_code,
             found.region, case when found.spelled then 'exact' else 'sound' end
      from public.soolgyul_catalog_exact_matches(name_query, page_limit, page_offset, kinds, countries) as found;
    return;
  end if;

  return query
    select found.id, found.name_ko, found.name_en, found.category_key, found.style_key,
           found.style_label, found.abv_percent, found.media_path, found.country_code,
           found.region, case when found.spelled then 'exact' else 'sound' end
    from public.soolgyul_catalog_exact_matches(plain_query, page_limit, page_offset, wanted) as found;
  if found then
    return;
  end if;
  -- An empty page past the first may still follow matches of this kind;
  -- the kinds below never mix with them.
  if page_offset > 0 and exists (
    select 1 from public.soolgyul_catalog_exact_matches(plain_query, 1, 0, wanted)
  ) then
    return;
  end if;

  -- Nothing is named as typed: the same words said another way.
  reworded_query := public.soolgyul_catalog_reworded_query(plain_query);
  if reworded_query is distinct from plain_query and exists (
    select 1 from public.soolgyul_catalog_exact_matches(reworded_query, 1, 0, wanted)
  ) then
    return query
      select found.id, found.name_ko, found.name_en, found.category_key, found.style_key,
             found.style_label, found.abv_percent, found.media_path, found.country_code,
             found.region, case when found.spelled then 'exact' else 'sound' end
      from public.soolgyul_catalog_exact_matches(reworded_query, page_limit, page_offset, wanted) as found;
    return;
  end if;

  -- The look-alikes are not looked for by 주종: within one, those of the
  -- first page are answered, and no page follows them.
  if target_kind is not null and page_offset > 0 then
    return;
  end if;
  return query
    select found.*, 'near'::text
    from public.soolgyul_catalog_near_matches(plain_query, page_limit, page_offset) as found
    where target_kind is null or found.category_key = target_kind;
  if found then
    return;
  end if;
  if page_offset > 0 and exists (
    select 1 from public.soolgyul_catalog_near_matches(plain_query, 1, 0)
  ) then
    return;
  end if;

  -- Two names shortened and run together ("조니블랙"): parted in two, each
  -- part has to begin a word of the name. Answered as a guess, and only
  -- when nothing looks like the word as a whole.
  if plain_query ~ '^[가-힣]{4,8}$' then
    for cut in 2 .. char_length(plain_query) - 2 loop
      split_query := left(plain_query, cut) || ' ' || substr(plain_query, cut + 1);
      if exists (
        select 1 from public.soolgyul_catalog_exact_matches(split_query, 1, 0, wanted, null, true)
      ) then
        return query
          select found.id, found.name_ko, found.name_en, found.category_key, found.style_key,
                 found.style_label, found.abv_percent, found.media_path, found.country_code,
                 found.region, 'near'::text
          from public.soolgyul_catalog_exact_matches(split_query, page_limit, page_offset, wanted, null, true) as found;
        return;
      end if;
    end loop;
  end if;
end
$$;

revoke all on function public.soolgyul_search_alcohol_catalog(text, integer, integer, text) from public, anon, authenticated;
grant execute on function public.soolgyul_search_alcohol_catalog(text, integer, integer, text) to service_role;

-- The name search with its note, for the server; [target_kind] keeps the
-- guesses to that 주종 too.
create function public.soolgyul_catalog_name_search(
  target_query text,
  target_limit integer default 20,
  target_offset integer default 0,
  target_kind text default null
) returns jsonb
language sql stable security definer
set search_path to ''
as $$
  with said as (
    select
      public.soolgyul_catalog_compact_text(target_query) as whole,
      public.soolgyul_catalog_compact_text(
        split_part(trim(coalesce(target_query, '')), ' ', 1)
      ) as first_word
  ),
  not_carried as (
    select unlisted.kind, unlisted.term = said.whole as said_alone
    from public.catalog_unlisted_terms as unlisted, said
    where (unlisted.term = said.whole or unlisted.term = said.first_word)
      and not exists (
        select 1
        from public.alcohol_items as item
        where item.publish_status = 'published'
          and public.soolgyul_catalog_compact_text(split_part(item.name_ko, ' ', 1)) = unlisted.term
      )
    order by char_length(unlisted.term) desc, unlisted.term
    limit 1
  ),
  found as (
    select row_number() over () as place, match.*
    from public.soolgyul_search_alcohol_catalog(target_query, target_limit, target_offset, target_kind) as match
  ),
  -- No name holds the words or looks like them: the drinks whose names the
  -- words say the most of, on the first page only.
  partly as (
    select row_number() over () as place, match.*, 'near'::text as match_kind
    from public.soolgyul_catalog_partial_matches(target_query, target_limit) as match
    where coalesce(target_offset, 0) = 0
      and (target_kind is null or match.category_key = target_kind)
      and not exists (select 1 from found)
      and not exists (select 1 from not_carried)
  )
  select jsonb_build_object(
    'not_carried', (select kind from not_carried),
    'results', coalesce((
      select jsonb_agg(to_jsonb(found) - 'place' order by found.place)
      from found
      where not exists (select 1 from not_carried)
        or (found.match_kind = 'exact' and not (select said_alone from not_carried))
    ), (
      select jsonb_agg(to_jsonb(partly) - 'place' order by partly.place)
      from partly
    ), '[]'::jsonb)
  );
$$;

revoke all on function public.soolgyul_catalog_name_search(text, integer, integer, text) from public, anon, authenticated;
grant execute on function public.soolgyul_catalog_name_search(text, integer, integer, text) to service_role;

-- The contract's CatalogSearchAnswer: a page of twenty of the 주종
-- [p_kind] (all when null), whether more follow, and the line to show.
create function public.soolgyul_search_catalog(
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
    select public.soolgyul_catalog_name_search(p_query, page.size, page.offset_by, p_kind) as body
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
      from public.soolgyul_search_alcohol_catalog(p_query, 1, page.offset_by + page.size, p_kind)
    )
  )
  from answer, told, page
$function$;

revoke all on function public.soolgyul_search_catalog(text, integer, text) from public;
grant execute on function public.soolgyul_search_catalog(text, integer, text) to anon, authenticated, service_role;

-- The 자주 찾는 술 of [p_user_id]. Of one 주종 [p_kind]: its ten bottles,
-- in this order, the same for everyone. Without one: the list for women to
-- a member who said she is one, the other list to everyone else. A name
-- the catalog does not publish in that 주종 is left out.
create function public.soolgyul_get_suggested_drinks_for(
  p_user_id uuid,
  p_for_everyone boolean default false,
  p_kind text default null
) returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  with list as (
    select case p_kind
      when 'whisky' then array[
        '발베니 12년 더블우드',
        '조니워커 블루 라벨',
        '조니워커 12년 블랙 라벨',
        '글렌피딕 15년',
        '히비키 하모니',
        '발렌타인 21년',
        '글렌피딕 12년',
        '그란츠 트리플 우드',
        '맥캘란 18년 셰리 오크',
        '로얄살루트 21년']
      when 'wine' then array[
        '콘차이 토로 까시예로 델 디아블로 까베르네 소비뇽',
        '몬테스 알파 까베르네 소비뇽 2016',
        'G7 까베르네 소비뇽',
        '옐로우 테일 까베르네 소비뇽',
        '디아블로 데블스 카나발 레드',
        '1865 싱글 빈야드 까베르네 소비뇽',
        '카스텔로 델 포지오 모스카토 다스티',
        '클라우디 베이 소비뇽 블랑',
        '무초 마스 레드',
        '빌라 M 모스카토']
      when 'sake' then array[
        '간바레 오또상',
        '쿠보타 준마이 다이긴죠',
        '닷사이 23 준마이 다이긴죠',
        '닷사이 45 준마이 다이긴죠',
        '오제키 스모',
        '월계관 준마이',
        '시치다 준마이',
        '핫카이산 준마이 다이긴죠',
        '쿠보타 센쥬 긴죠',
        '하쿠시카 준마이']
      when 'korean_traditional' then array[
        '일품진로 25',
        '화요 25',
        '복순도가 손막걸리',
        '경탁주',
        '원소주',
        '해창 생막걸리',
        '이강주 25',
        '한산 소곡주',
        '문배술 40',
        '경주 법주']
      else case
        when p_kind is null and not coalesce(p_for_everyone, false) and exists (
          select 1 from public.users member
          where member.id = p_user_id and member.gender = 'female'
        ) then array[
          '칸티 모스카토 다스티 DOCG',
          '몬테스 알파 샤르도네',
          '복순도가 손막걸리',
          '조니워커 블랙 라벨',
          '닷사이 준마이 다이긴죠 45']
        when p_kind is null then array[
          '발베니 더블우드 12년',
          '글렌피딕 15년',
          '화요 25',
          '조니워커 블랙 라벨',
          '닷사이 준마이 다이긴죠 45']
        else array[]::text[]
      end
    end as names
  )
  select coalesce(jsonb_agg(named.drink order by named.place), '[]'::jsonb)
  from list
  cross join lateral unnest(list.names) with ordinality as wanted (name, place)
  cross join lateral (
    select wanted.place, public.soolgyul_drink_view(item.id) as drink
    from public.alcohol_items item
    join public.alcohol_categories category on category.id = item.alcohol_category_id
    where item.name_ko = wanted.name
      and item.publish_status = 'published'
      and (p_kind is null or category.category_key = p_kind)
    order by item.id
    limit 1
  ) named
  where named.drink is not null
$function$;

revoke all on function public.soolgyul_get_suggested_drinks_for(uuid, boolean, text) from public, anon, authenticated;
grant execute on function public.soolgyul_get_suggested_drinks_for(uuid, boolean, text) to service_role;

-- The record search asks for its own list as the caller.
create function public.soolgyul_get_suggested_drinks(
  p_for_everyone boolean default false,
  p_kind text default null
)
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select public.soolgyul_get_suggested_drinks_for(auth.uid(), p_for_everyone, p_kind);
$function$;

revoke all on function public.soolgyul_get_suggested_drinks(boolean, text) from public;
grant execute on function public.soolgyul_get_suggested_drinks(boolean, text) to anon, authenticated, service_role;
