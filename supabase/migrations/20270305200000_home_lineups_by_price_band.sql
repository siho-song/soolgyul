-- The home's 인기 술 are each 주종's popular bottles by price band (user,
-- 2026-12-20), in place of the mart, izakaya and convenience-store lists:
-- one card a 주종, whose page lets the member pick a band. A card's bottles
-- are its 주종's price_band_drinks, so the popular lists live in one place
-- and home_lineup_drinks goes. A lineup gives its bottles each band's first
-- before any band's second (cheapest band first among equals), and the band
-- of each, which the taste-fit function names and filters by.
set local lock_timeout = '5s';

delete from public.home_lineups;

insert into public.home_lineups (lineup_key, alcohol_category_id, note, sort_order)
select category.category_key, category.id, '가격대별 인기 술', picked.sort_order
from (values
  ('whisky', 1),
  ('sake', 2),
  ('wine', 3),
  ('korean_traditional', 4)
) as picked (category_key, sort_order)
join public.alcohol_categories category on category.category_key = picked.category_key;

-- The published bottles of a lineup's 주종 lists with their band, in the
-- lineup's order.
create function public.soolgyul_home_lineup_bottles(p_category_id uuid)
returns table (band text, drink jsonb, place bigint)
language sql
stable
security definer
set search_path to ''
as $function$
  select listed.band_key, shown.drink,
         row_number() over (order by listed.sort_order, item.suggested_price_won, item.id)
  from public.price_band_drinks listed
  join public.alcohol_items item on item.id = listed.alcohol_item_id
  cross join lateral (
    select public.soolgyul_drink_view(listed.alcohol_item_id) as drink
  ) shown
  where item.alcohol_category_id = p_category_id and shown.drink is not null
$function$;

revoke all on function public.soolgyul_home_lineup_bottles(uuid) from public, anon, authenticated;
grant execute on function public.soolgyul_home_lineup_bottles(uuid) to service_role;

-- The home's cards: each shown lineup that has a published bottle, with how
-- many it has and the photos of its first three that have one.
create or replace function public.soolgyul_get_home_lineups()
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select coalesce(jsonb_agg(jsonb_build_object(
      'key', lineup.lineup_key,
      'kind', category.category_key,
      'note', lineup.note,
      'count', bottles.count,
      'photos', bottles.photos
    ) order by lineup.sort_order), '[]'::jsonb)
  from public.home_lineups lineup
  join public.alcohol_categories category on category.id = lineup.alcohol_category_id
  cross join lateral (
    select count(*) as count,
      coalesce((
        select jsonb_agg(photo.url order by photo.place)
        from (
          select bottle.drink -> 'photo_url' as url, bottle.place
          from public.soolgyul_home_lineup_bottles(lineup.alcohol_category_id) bottle
          where bottle.drink ->> 'photo_url' is not null
          order by bottle.place
          limit 3
        ) photo), '[]'::jsonb) as photos
    from public.soolgyul_home_lineup_bottles(lineup.alcohol_category_id)
  ) bottles
  where lineup.is_shown and bottles.count > 0
$function$;

-- One shown lineup with its published bottles as Drinks in the lineup's
-- order and the band of each (bands[i] is drinks[i]'s); null for a key
-- that is not one. The taste-fit function judges them.
create or replace function public.soolgyul_get_home_lineup_for(p_key text)
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select jsonb_build_object(
    'key', lineup.lineup_key,
    'kind', category.category_key,
    'note', lineup.note,
    'drinks', coalesce((
      select jsonb_agg(bottle.drink order by bottle.place)
      from public.soolgyul_home_lineup_bottles(lineup.alcohol_category_id) bottle
    ), '[]'::jsonb),
    'bands', coalesce((
      select jsonb_agg(bottle.band order by bottle.place)
      from public.soolgyul_home_lineup_bottles(lineup.alcohol_category_id) bottle
    ), '[]'::jsonb))
  from public.home_lineups lineup
  join public.alcohol_categories category on category.id = lineup.alcohol_category_id
  where lineup.lineup_key = p_key and lineup.is_shown
$function$;

drop table public.home_lineup_drinks;
