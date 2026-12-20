-- Every wine, whisky and sake bottle under 10만원 is one price band, 1~10만원
-- (user, 2026-12-20): the web ranking and the app's 가격대별 인기 술 show
-- one chip for it. 전통주 keeps its own bands (1만원 미만, 1~3만원, 3만원 이상).
-- Each bottle keeps its place number, so the joined band takes the old
-- bands' first bottles before any second, cheapest first, as the home's
-- lists already order them.
set local lock_timeout = '5s';

update public.price_band_drinks listed
set band_key = 'lt10'
from public.alcohol_items item
join public.alcohol_categories category on category.id = item.alcohol_category_id
where item.id = listed.alcohol_item_id
  and category.category_key in ('wine', 'whisky', 'sake')
  and listed.band_key in ('lt3', '3to5', 'lt5', '5to10');

-- The lists of one 주종: each published bottle with its band, in the list's
-- order. The taste-fit function judges them for the visitor.
create or replace function public.soolgyul_get_price_band_drinks(p_kind text)
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select coalesce(jsonb_agg(
      jsonb_build_object('band', listed.band_key, 'drink', shown.drink)
      order by listed.band_key, listed.sort_order, item.suggested_price_won, item.id),
    '[]'::jsonb)
  from public.price_band_drinks listed
  join public.alcohol_items item on item.id = listed.alcohol_item_id
  join public.alcohol_categories category on category.id = item.alcohol_category_id
  cross join lateral (
    select public.soolgyul_drink_view(listed.alcohol_item_id) as drink
  ) shown
  where category.category_key = p_kind and shown.drink is not null
$function$;
