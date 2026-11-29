-- An age typed the way a menu or a label writes it ("12y", "12yo", "12 years
-- old") found only the bottles whose English name happens to be written that
-- way: "글렌피딕 12y" answered the Triple Oak alone and "라프로익 10Y" only the
-- cask-strength batches, because the words said another way were tried only
-- when nothing matched as typed. Such an age is now read as its number before
-- anything is looked for. A style said in English ("single malt", "bourbon",
-- "blended") is met by the bottle's style the way the Korean word is, so
-- "Yamazaki 12Y Single Malt" finds 야마자키 12년.
set local lock_timeout = '5s';

-- The words as the catalog writes them: an age as its number ("12y", "12yo",
-- "12 years old" are 12; "21년산" is 21년) and "single malt" as one word.
create function public.soolgyul_catalog_plain_query(target_query text) returns text
language sql immutable parallel safe
set search_path to ''
as $$
  select regexp_replace(
    regexp_replace(
      regexp_replace(
        coalesce(target_query, ''),
        '(^|\s)([0-9]{1,2})\s*(years?\s+old|yrs?\s+old|years?|yrs?|y\.?o\.?|y)(?=$|\s|[[:punct:]])',
        '\1\2', 'gi'
      ),
      '(^|\s)([0-9]{1,2})년산(?=$|\s|[[:punct:]])', '\1\2년', 'g'
    ),
    '(^|\s)single\s+malt(?=$|\s|[[:punct:]])', '\1singlemalt', 'gi'
  );
$$;
revoke all on function public.soolgyul_catalog_plain_query(text) from public, anon, authenticated;

create or replace function public.soolgyul_catalog_styles_of_word(word text) returns text[]
language sql immutable parallel safe
set search_path to ''
as $$
  select case public.soolgyul_catalog_compact_text(word)
    when '막걸리' then array['takju'] when '탁주' then array['takju']
    when '약주' then array['yakju'] when '청주' then array['korean_cheongju']
    when '소주' then array['distilled_soju'] when '증류주' then array['distilled_soju']
    when '과실주' then array['korean_fruit_wine']
    when '레드' then array['red_wine'] when '화이트' then array['white_wine']
    when '로제' then array['rose_wine'] when '스파클링' then array['sparkling_wine']
    when '싱글몰트' then array['single_malt_whisky']
    when '블렌디드' then array['blended_whisky', 'blended_malt_whisky']
    when '버번' then array['bourbon']
    when 'singlemalt' then array['single_malt_whisky']
    when 'blended' then array['blended_whisky', 'blended_malt_whisky']
    when 'bourbon' then array['bourbon']
  end;
$$;

-- Beside a style word, the other words had to begin a word of the name, which
-- only the Korean name is parted into; a Latin word is now also met inside
-- the English name, so "Wild Turkey Bourbon 101" finds 와일드 터키 101.
create or replace function public.soolgyul_catalog_exact_matches(
  target_query text,
  target_limit integer,
  target_offset integer,
  target_category_keys text[] default null,
  target_country_codes text[] default null,
  target_word_starts boolean default false
) returns table(
  id uuid, name_ko text, name_en text, category_key text, style_key text,
  style_label text, abv_percent numeric, media_path text, country_code text,
  region text, spelled boolean
)
language plpgsql stable
set search_path to 'pg_catalog', 'public'
as $$
#variable_conflict use_column
begin
  return query
  with search_input as (
    select
      public.soolgyul_fold_korean_sound(target_query) as folded,
      char_length(trim(coalesce(target_query, ''))) as raw_length,
      greatest(1, least(coalesce(target_limit, 20), 20)) as result_limit,
      greatest(0, least(coalesce(target_offset, 0), 1000)) as result_offset
  ),
  said_words as materialized (
    select
      row_number() over (order by raw.place) as place,
      public.soolgyul_fold_korean_sound(raw.word) as folded,
      public.soolgyul_catalog_compact_text(raw.word) as typed,
      public.soolgyul_catalog_styles_of_word(raw.word) as styles
    from regexp_split_to_table(coalesce(target_query, ''), '\s+') with ordinality as raw(word, place)
    where public.soolgyul_fold_korean_sound(raw.word) <> ''
  ),
  said as materialized (
    select
      said_words.*,
      (select count(*) from said_words) as word_count,
      -- Such a word has to begin a word of the name.
      (
        target_word_starts
        or char_length(said_words.folded) <= 2
        or (char_length(said_words.folded) = 3 and (select count(*) from said_words) = 1)
      ) as begins_only
    from said_words
  ),
  usable_input as (
    select
      search_input.folded,
      (select count(*) from said) as word_count,
      (select said.folded from said order by said.place limit 1) as first_word,
      -- The word the index looks for: the longest, and not one a bottle's
      -- style alone can meet while another word is said.
      (
        select said.folded
        from said
        order by (said.styles is not null and said.word_count > 1), char_length(said.folded) desc, said.folded
        limit 1
      ) as index_word,
      (
        select said.begins_only
        from said
        order by (said.styles is not null and said.word_count > 1), char_length(said.folded) desc, said.folded
        limit 1
      ) as index_begins_only
    from search_input
    where search_input.raw_length between 1 and 100 and exists (select 1 from said)
  ),
  wanted_categories as (
    select array_agg(category.id) as ids
    from public.alcohol_categories as category
    where category.is_active
      and (target_category_keys is null or category.category_key = any(target_category_keys))
  ),
  index_word_producers as (
    select array_agg(producer.id) as ids
    from public.producers as producer, usable_input
    where case
      when usable_input.index_begins_only
        then ' ' || producer.search_fold_text like '% ' || usable_input.index_word || '%'
      else producer.search_fold_text like '%' || usable_input.index_word || '%'
    end
  ),
  candidates as (
    select item.id, item.name_ko, item.name_en, item.alcohol_category_id, item.style_key,
           item.region_key, item.abv_percent, item.country_code, item.vintage_year,
           item.search_fold_text, item.search_typed_text, coalesce(producer.search_fold_text, '') as producer_fold
    from public.alcohol_items as item
    left join public.producers as producer on producer.id = item.producer_id
    where (select char_length(index_word) >= 3 from usable_input)
      and item.publish_status = 'published'
      and item.alcohol_category_id = any(coalesce((select ids from wanted_categories), '{}'::uuid[]))
      and (target_country_codes is null or item.country_code = any(target_country_codes))
      and (
        item.search_fold_text like '%' || (select index_word from usable_input) || '%'
        or item.producer_id = any(coalesce((select ids from index_word_producers), '{}'::uuid[]))
      )
    union all
    -- One or two letters: no index helps, so only the rows where a word
    -- begins with them go on to be weighed.
    select item.id, item.name_ko, item.name_en, item.alcohol_category_id, item.style_key,
           item.region_key, item.abv_percent, item.country_code, item.vintage_year,
           item.search_fold_text, item.search_typed_text, coalesce(producer.search_fold_text, '') as producer_fold
    from public.alcohol_items as item
    left join public.producers as producer on producer.id = item.producer_id
    where (select char_length(index_word) < 3 from usable_input)
      and item.publish_status = 'published'
      and item.alcohol_category_id = any(coalesce((select ids from wanted_categories), '{}'::uuid[]))
      and (target_country_codes is null or item.country_code = any(target_country_codes))
      and (
        ' ' || item.search_fold_text like '% ' || (select index_word from usable_input) || '%'
        or item.producer_id = any(coalesce((select ids from index_word_producers), '{}'::uuid[]))
        or (
          (select word_count > 1 and index_word ~ '^[a-z]+$' from usable_input)
          and item.search_fold_text like '%' || (select index_word from usable_input) || '%'
        )
        or (
          (select word_count > 1 from usable_input)
          and item.search_fold_text like '%' || (select folded from usable_input) || '%'
        )
      )
  ),
  matches as (
    -- search_fold_text is fold(name_ko) ' ' fold(name_en) ' ' and then the
    -- words of name_ko folded one by one; folds hold no spaces.
    select
      candidate.*,
      -- Every word as it was typed is in the name: the right spelling.
      not exists (
        select 1
        from said
        where not (
          candidate.search_typed_text like '%' || said.typed || '%'
          or case
            when said.styles is not null and candidate.style_key = any(said.styles) then
              exists (select 1 from said as other where other.styles is null)
              and not exists (
                select 1 from said as other
                where other.styles is null
                  and ' ' || candidate.search_fold_text not like '% ' || other.folded || '%'
                  and not (
                    other.folded ~ '^[a-z0-9]+$'
                    and split_part(candidate.search_fold_text, ' ', 2) like '%' || other.folded || '%'
                  )
              )
            else false
          end
        )
      ) as spelled,
      case
        when parts.name_run = (select folded from usable_input)
          or parts.latin_run = (select folded from usable_input) then 0
        -- The name begins with what was said: its first word begins with the
        -- first word said, and the name run together goes on as said. The
        -- run alone would also take "샤도네" from "샤또 네넹".
        when (
            split_part(parts.name_words, ' ', 1) like (select first_word from usable_input) || '%'
            and parts.name_run like (select folded from usable_input) || '%'
          )
          or parts.latin_run like (select folded from usable_input) || '%' then 1
        when ' ' || candidate.search_fold_text || ' ' like '% ' || (select folded from usable_input) || ' %' then 2
        when ' ' || candidate.search_fold_text like '% ' || (select folded from usable_input) || '%' then 3
        when candidate.search_fold_text like '%' || (select folded from usable_input) || '%' then 4
        when not exists (
          select 1 from said where candidate.search_fold_text not like '%' || said.folded || '%'
        ) then 5
        else 6
      end as place,
      -- Every word said is a whole word of the name, not the start of one.
      not exists (
        select 1 from said
        where ' ' || candidate.search_fold_text || ' ' not like '% ' || said.folded || ' %'
      ) as whole_words,
      -- A wine's name without its year: the years of one wine stay together.
      case
        when candidate.vintage_year is not null
          and right(candidate.name_ko, 4) = candidate.vintage_year::text
        then rtrim(left(candidate.name_ko, char_length(candidate.name_ko) - 4))
        else candidate.name_ko
      end as base_name
    from candidates as candidate
    cross join lateral (
      select
        split_part(candidate.search_fold_text, ' ', 1) as name_run,
        split_part(candidate.search_fold_text, ' ', 2) as latin_run,
        substr(
          candidate.search_fold_text,
          char_length(split_part(candidate.search_fold_text, ' ', 1))
            + char_length(split_part(candidate.search_fold_text, ' ', 2)) + 3
        ) as name_words
    ) as parts
    where not exists (
      select 1
      from said
      where not (
        case
          when said.begins_only then
            ' ' || candidate.search_fold_text like '% ' || said.folded || '%'
            or ' ' || candidate.producer_fold like '% ' || said.folded || '%'
            -- A short Latin word among others ("opus one", "moet et chandon").
            or (
              not target_word_starts and said.word_count > 1 and said.folded ~ '^[a-z]+$'
              and parts.latin_run like '%' || said.folded || '%'
            )
          else
            parts.name_words like '%' || said.folded || '%'
            or parts.latin_run like '%' || said.folded || '%'
            or (
              parts.name_run like '%' || said.folded || '%'
              and public.soolgyul_catalog_runs_from_word(parts.name_words, said.folded)
            )
            or candidate.producer_fold like '%' || said.folded || '%'
        end
        -- A word naming a style is met by the bottle's style, but only
        -- beside words that begin words of its name: "화이트 호스" is not
        -- a white wine that holds "호스" somewhere.
        or case
          when said.styles is not null and candidate.style_key = any(said.styles) then
            exists (select 1 from said as other where other.styles is null)
            and not exists (
              select 1 from said as other
              where other.styles is null
                and ' ' || candidate.search_fold_text not like '% ' || other.folded || '%'
                and not (
                  other.folded ~ '^[a-z0-9]+$'
                  and parts.latin_run like '%' || other.folded || '%'
                )
            )
          else false
        end
      )
    )
    -- Or the words said, run together, are in the name as one word would
    -- be: a name parted where it is not ("닷 사이", "no 7" for "No.7").
    or (
      (select word_count > 1 from usable_input)
      and (
        parts.name_words like '%' || (select folded from usable_input) || '%'
        or parts.latin_run like '%' || (select folded from usable_input) || '%'
        or (
          parts.name_run like '%' || (select folded from usable_input) || '%'
          and public.soolgyul_catalog_runs_from_word(parts.name_words, (select folded from usable_input))
        )
      )
    )
  ),
  weighed as (
    select
      matches.*,
      case when signal.known then 3 else 0 end + ln(1 + coalesce(signal.picks, 0)) as weight,
      coalesce(signal.staple, false) as staple,
      bool_or(matches.spelled and matches.place <= 1) over () as some_name_begins_as_typed
    from matches
    left join public.catalog_search_signals as signal on signal.alcohol_item_id = matches.id
  ),
  page as (
    select
      weighed.*,
      -- The right spelling comes first. When no name begins as typed, a
      -- bottle people know whose name begins as the words sound stands with
      -- the spelled ones: "니카" is 닛카 before a wine that holds "니카시아".
      (
        weighed.spelled
        or (weighed.weight > 0 and weighed.place <= 1 and not weighed.some_name_begins_as_typed)
      ) as stands_first
    from weighed
    order by
      stands_first desc,
      (weighed.place = 0) desc,
      (weighed.place = 6),
      weighed.weight desc,
      weighed.spelled desc,
      weighed.place,
      weighed.staple desc,
      weighed.whole_words desc,
      char_length(weighed.base_name),
      weighed.base_name,
      weighed.vintage_year desc nulls last,
      weighed.name_ko,
      weighed.id
    limit (select result_limit from search_input)
    offset (select result_offset from search_input)
  )
  select
    page.id,
    page.name_ko,
    page.name_en,
    category.category_key,
    page.style_key,
    coalesce(style_term.label_ko, category.name_ko) as style_label,
    page.abv_percent,
    (
      select media.media_path
      from public.catalog_media_assets as media
      where media.alcohol_item_id = page.id
        and media.publish_status = 'published'
        and media.published_at is not null
    ) as media_path,
    page.country_code,
    region_term.label_ko as region,
    page.spelled
  from page
  join public.alcohol_categories as category
    on category.id = page.alcohol_category_id
  left join public.catalog_taxonomy as style_term
    on style_term.term_type = 'style'
   and style_term.term_key = page.style_key
   and style_term.is_active
  left join public.catalog_taxonomy as region_term
    on region_term.term_type = 'region'
   and region_term.term_key = page.region_key
  order by
    page.stands_first desc,
    (page.place = 0) desc,
    (page.place = 6),
    page.weight desc,
    page.spelled desc,
    page.place,
    page.staple desc,
    page.whole_words desc,
    char_length(page.base_name),
    page.base_name,
    page.vintage_year desc nulls last,
    page.name_ko,
    page.id;
end
$$;

create or replace function public.soolgyul_search_alcohol_catalog(
  target_query text,
  target_limit integer default 20,
  target_offset integer default 0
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
    select 1 from public.soolgyul_catalog_exact_matches(plain_form, 1, 0)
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
    if found or page_offset > 0 then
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
    from public.soolgyul_catalog_exact_matches(plain_query, page_limit, page_offset) as found;
  if found then
    return;
  end if;
  -- An empty page past the first may still follow matches of this kind;
  -- the kinds below never mix with them.
  if page_offset > 0 and exists (
    select 1 from public.soolgyul_catalog_exact_matches(plain_query, 1, 0)
  ) then
    return;
  end if;

  -- Nothing is named as typed: the same words said another way.
  reworded_query := public.soolgyul_catalog_reworded_query(plain_query);
  if reworded_query is distinct from plain_query and exists (
    select 1 from public.soolgyul_catalog_exact_matches(reworded_query, 1, 0)
  ) then
    return query
      select found.id, found.name_ko, found.name_en, found.category_key, found.style_key,
             found.style_label, found.abv_percent, found.media_path, found.country_code,
             found.region, case when found.spelled then 'exact' else 'sound' end
      from public.soolgyul_catalog_exact_matches(reworded_query, page_limit, page_offset) as found;
    return;
  end if;

  return query
    select found.*, 'near'::text
    from public.soolgyul_catalog_near_matches(plain_query, page_limit, page_offset) as found;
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
        select 1 from public.soolgyul_catalog_exact_matches(split_query, 1, 0, null, null, true)
      ) then
        return query
          select found.id, found.name_ko, found.name_en, found.category_key, found.style_key,
                 found.style_label, found.abv_percent, found.media_path, found.country_code,
                 found.region, 'near'::text
          from public.soolgyul_catalog_exact_matches(split_query, page_limit, page_offset, null, null, true) as found;
        return;
      end if;
    end loop;
  end if;
end
$$;
