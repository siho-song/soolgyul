-- Every bottle shows a price band, and only the band. A posted price could
-- not be found for about 42 thousand published bottles (shop searches on
-- 2026-12-19 and 2026-12-20 caught under one in five), so each of them takes
-- the middle price of similar bottles that have one: the same producer (a
-- whisky: the same producer and age statement), else the same region and
-- style, else the same country and style, else the same kind. Measured with
-- each priced bottle's own price hidden, this lands in the right band about
-- half the time and within one band about nine times in ten.
-- suggested_price_estimated marks these; a price later read on a shop page or
-- gathered from members' purchase prices replaces the value and clears it,
-- so a collection run looks at estimated bottles as well as empty ones.
set local lock_timeout = '5s';

alter table public.alcohol_items
  add column suggested_price_estimated boolean not null default false,
  add constraint alcohol_items_estimated_price_present
    check (not suggested_price_estimated or suggested_price_won is not null);

comment on column public.alcohol_items.suggested_price_estimated is
  'True when suggested_price_won is the middle price of similar bottles, not a price read for this bottle.';

with item as (
  select i.id, c.category_key as kind, i.producer_id, i.region_key, i.style_key,
         i.country_code, trunc(i.age_statement_years) as age, i.suggested_price_won as won
  from public.alcohol_items i
  join public.alcohol_categories c on c.id = i.alcohol_category_id
  where i.publish_status = 'published' and i.wine_item_id is null
),
priced as (select * from item where won is not null),
by_producer_age as (
  select kind, producer_id, age, percentile_cont(0.5) within group (order by won) as won
  from priced where kind = 'whisky' and producer_id is not null
  group by kind, producer_id, age
),
by_producer as (
  select kind, producer_id, percentile_cont(0.5) within group (order by won) as won
  from priced where producer_id is not null
  group by kind, producer_id having count(*) >= 2
),
by_region as (
  select kind, region_key, style_key, percentile_cont(0.5) within group (order by won) as won
  from priced where region_key is not null
  group by kind, region_key, style_key having count(*) >= 5
),
by_country as (
  select kind, country_code, style_key, percentile_cont(0.5) within group (order by won) as won
  from priced
  group by kind, country_code, style_key having count(*) >= 5
),
by_kind as (
  select kind, percentile_cont(0.5) within group (order by won) as won
  from priced group by kind having count(*) >= 5
),
guess as (
  select t.id,
         (round(coalesce(pa.won, pr.won, rg.won, ct.won, kd.won) / 100) * 100)::integer as won
  from item t
  left join by_producer_age pa
    on pa.kind = t.kind and pa.producer_id = t.producer_id and pa.age is not distinct from t.age
  left join by_producer pr on pr.kind = t.kind and pr.producer_id = t.producer_id
  left join by_region rg
    on rg.kind = t.kind and rg.region_key = t.region_key and rg.style_key is not distinct from t.style_key
  left join by_country ct
    on ct.kind = t.kind and ct.country_code is not distinct from t.country_code
    and ct.style_key is not distinct from t.style_key
  left join by_kind kd on kd.kind = t.kind
  where t.won is null
)
update public.alcohol_items target
set suggested_price_won = guess.won,
    suggested_price_year = 2026,
    suggested_price_estimated = true
from guess
where target.id = guess.id and guess.won > 0;
