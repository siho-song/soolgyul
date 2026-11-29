-- What people typed that the name search did not answer, and the drink they
-- went on to choose: the list other names and missing bottles are found
-- from. Read-only; run it with the live-deploy skill's query command
-- (`remote.py query production tools/catalog/search_misses.sql`). The other
-- names are read through to_jsonb so that it also runs where that column is
-- not there yet.
--
-- Two kinds of rows, the last 90 days:
--   empty   words whose search found nothing. Words typed on the way to a
--           longer search, or left while deleting one (the same member,
--           within 30 seconds), are left out.
--           `then_chose` is what that member picked within the next five
--           minutes, when anything.
--   guessed words a drink was picked for although neither its names nor its
--           maker's hold one of them as typed: the search went by sound or
--           guessed, and the reader said which drink it was.
with event as (
  select e.id, e.kind, e.user_id, e.occurred_at, e.alcohol_item_id,
    lower(btrim(regexp_replace(e.query_text, '\s+', ' ', 'g'))) as said
  from public.drink_discovery_events as e
  where e.occurred_at > now() - interval '90 days'
    and e.kind in ('search_empty', 'search_pick')
    and e.query_text is not null
    -- A lone consonant or vowel is a keystroke, not a word.
    and e.query_text !~ '^[ㄱ-ㅎㅏ-ㅣ]+$'
),
empty as (
  select event.*
  from event
  where event.kind = 'search_empty'
    and not exists (
      select 1
      from event as later
      where later.user_id = event.user_id
        and later.occurred_at between event.occurred_at - interval '30 seconds'
          and event.occurred_at + interval '30 seconds'
        and char_length(later.said) > char_length(event.said)
        and left(later.said, char_length(event.said) - 1) = left(event.said, char_length(event.said) - 1)
    )
),
empty_row as (
  select 'empty'::text as kind, empty.said,
    count(*) as times,
    count(distinct empty.user_id) as members,
    (
      select string_agg(distinct item.name_ko, ' / ')
      from empty as again
      join public.drink_discovery_events as chosen
        on chosen.user_id = again.user_id
       and chosen.kind in ('search_pick', 'label_pick')
       and chosen.occurred_at > again.occurred_at
       and chosen.occurred_at <= again.occurred_at + interval '5 minutes'
      join public.alcohol_items as item on item.id = chosen.alcohol_item_id
      where again.said = empty.said
    ) as then_chose,
    max(empty.occurred_at)::date as last_day
  from empty
  group by empty.said
),
guessed_row as (
  select 'guessed'::text, event.said,
    count(*), count(distinct event.user_id),
    string_agg(distinct item.name_ko, ' / '),
    max(event.occurred_at)::date
  from event
  join public.alcohol_items as item on item.id = event.alcohol_item_id
  left join public.producers as producer on producer.id = item.producer_id
  where event.kind = 'search_pick'
    and exists (
      select 1
      from regexp_split_to_table(event.said, ' ') as word(value)
      where char_length(word.value) >= 2
        and position(word.value in replace(lower(concat_ws(' ',
          item.name_ko, item.name_en, to_jsonb(item) ->> 'other_names',
          producer.name_ko, producer.name_en, producer.name_native,
          to_jsonb(producer) ->> 'other_names'
        )), ' ', '')) = 0
    )
  group by event.said
)
select * from empty_row
union all
select * from guessed_row
order by 1, 3 desc, 2;
