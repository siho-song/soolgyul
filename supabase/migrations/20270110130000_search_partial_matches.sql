-- A typed name with one word no bottle's name holds found nothing:
-- "야마자키 스모키", "Springbank 10 Fino" (the bottle is "Fino Cask"),
-- "Mumm Cordon Rouge" (now "Grand Cordon"), a menu's "글렌파클라스 105CS".
-- Menus and people add words (a cask, a year, a place) and leave words
-- out, and one such word emptied the answer. When nothing is named as
-- typed and nothing looks like it, the search now answers the drinks
-- at least half of whose name the words say, as guesses (`near`): each
-- name word counts by how rare it is, as the label search already counts
-- them, and the first name word typed has to be in the drink's name, so a
-- brand nobody carries still finds nothing. Without the half, a bottle the
-- catalog lacks was answered with unrelated ones three times as often.

-- The drinks at least half of whose name [target_query] says, the most
-- said first. [first_word_held] off drops the rule on the first word: a
-- menu line starts with a grape or a place as often as with a name.
create function public.soolgyul_catalog_partial_matches(
  target_query text,
  target_limit integer default 20,
  first_word_held boolean default true
) returns table(
  id uuid, name_ko text, name_en text, category_key text, style_key text,
  style_label text, abv_percent numeric, media_path text, country_code text,
  region text
)
language plpgsql stable security definer
set search_path to 'pg_catalog', 'public'
as $$
#variable_conflict use_column
begin
  if char_length(trim(coalesce(target_query, ''))) not between 2 and 200 then
    return;
  end if;
  perform set_config('pg_trgm.similarity_threshold', '0.4', true);
  return query
    with said as (
      select word.value, min(word.place) as place
      from unnest(string_to_array(public.soolgyul_label_fold(
        public.soolgyul_catalog_plain_query(target_query)
      ), ' ')) with ordinality as word(value, place)
      where word.value <> ''
      group by word.value
    ),
    -- A name is said from its front: the first typed word that is no
    -- number and no word thousands of names hold ("샤또") has to be in
    -- the drink's name when [first_word_held].
    first as (
      select min(said.place) as place
      from said
      where said.value !~ '^\d'
        and not exists (
          select 1 from public.catalog_label_words as common
          where common.word = said.value and common.rarity < 3.2
        )
    ),
    -- The drinks holding the rare name words the typed words are or look
    -- like, the most found first.
    pool as (
      select drink.id
      from said
      join public.catalog_label_words as vocabulary
        on vocabulary.rarity >= 3.2
       and said.value !~ '^\d'
       and (
         vocabulary.word = said.value
         or (char_length(said.value) >= 3 and vocabulary.word operator(extensions.%) said.value)
       )
      cross join lateral unnest(vocabulary.drinks) as drink(id)
      group by drink.id
      order by sum(vocabulary.rarity * case when vocabulary.word = said.value then 1
        else extensions.similarity(vocabulary.word, said.value) end) desc, drink.id
      limit 300
    ),
    -- Each word of a pooled drink's names, and the first typed word that
    -- says it: the word itself, the same number ("12" for "12년"), a word
    -- a letter or two off, or a run of it and its neighbour in the name
    -- ("조니워커블루").
    name_word as (
      select pool.id, word.key as word, coalesce(word.value::double precision, 0) as rarity,
        word.key ~ '^[0-9a-z]+$' as latin,
        word.key ~ '^\d' as number,
        (
          select min(said.place)
          from said
          where said.value = word.key
            or (word.key ~ '^\d' and substring(said.value from '^\d+') = substring(word.key from '^\d+'))
            or (char_length(said.value) >= 4 and char_length(word.key) >= 4
              and extensions.similarity(said.value, word.key) >= 0.7)
            or (said.value !~ '\d' and char_length(said.value) > char_length(word.key) and (
              (left(said.value, char_length(word.key)) = word.key
                and kept.name_rarity ? substr(said.value, char_length(word.key) + 1))
              or (right(said.value, char_length(word.key)) = word.key
                and kept.name_rarity ? left(said.value, char_length(said.value) - char_length(word.key)))
            ))
        ) as said_at
      from pool
      join public.catalog_label_name_rarity as kept on kept.alcohol_item_id = pool.id
      cross join lateral jsonb_each_text(kept.name_rarity) as word
    ),
    -- A name's Korean words and its Latin words are weighed apart: a
    -- query in one script says nothing of the other.
    side as (
      select name_word.id, name_word.latin,
        sum(name_word.rarity) filter (where name_word.said_at is not null) as held,
        sum(name_word.rarity) as whole
      from name_word
      where name_word.number or not name_word.latin or char_length(name_word.word) >= 2
      group by name_word.id, name_word.latin
    ),
    -- How much of the name is said, each word counted by its rarity, on
    -- the side that says the most of it.
    scored as (
      select distinct on (side.id) side.id, side.held,
        side.held / side.whole as share
      from side
      where side.whole > 0 and side.held > 0
      order by side.id, side.held / side.whole desc, side.held desc
    )
    select item.id, item.name_ko, item.name_en, category.category_key, item.style_key,
      coalesce(style_term.label_ko, category.name_ko), item.abv_percent,
      (
        select media.media_path
        from public.catalog_media_assets as media
        where media.alcohol_item_id = item.id
          and media.publish_status = 'published'
          and media.published_at is not null
      ),
      item.country_code, region_term.label_ko
    from scored
    join public.alcohol_items as item on item.id = scored.id and item.publish_status = 'published'
    join public.alcohol_categories as category on category.id = item.alcohol_category_id and category.is_active
    left join public.catalog_taxonomy as style_term
      on style_term.term_type = 'style' and style_term.term_key = item.style_key and style_term.is_active
    left join public.catalog_taxonomy as region_term
      on region_term.term_type = 'region' and region_term.term_key = item.region_key
    where scored.share >= 0.5
      and (not first_word_held or exists (
        select 1 from name_word, first
        where name_word.id = scored.id and name_word.said_at = first.place
      ))
    -- Bottles named alike but for a year ("돔 페리뇽 2012", "... 2013")
    -- weigh the same: the one whose name holds a number said goes first.
    order by scored.held * scored.share desc,
      (
        select count(*)
        from said
        where said.value ~ '^\d'
          and said.value = any(string_to_array(public.soolgyul_label_fold(
            coalesce(item.name_ko, '') || ' ' || coalesce(item.name_en, '')
          ), ' '))
      ) desc,
      item.name_ko, item.id
    limit greatest(1, least(coalesce(target_limit, 20), 20));
end
$$;
revoke all on function public.soolgyul_catalog_partial_matches(text, integer, boolean) from public, anon, authenticated;

create or replace function public.soolgyul_search_catalog(
  target_query text,
  target_limit integer default 20,
  target_offset integer default 0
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
    from public.soolgyul_search_alcohol_catalog(target_query, target_limit, target_offset) as match
  ),
  -- No name holds the words or looks like them: the drinks whose names the
  -- words say the most of, on the first page only.
  partly as (
    select row_number() over () as place, match.*, 'near'::text as match_kind
    from public.soolgyul_catalog_partial_matches(target_query, target_limit) as match
    where coalesce(target_offset, 0) = 0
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
