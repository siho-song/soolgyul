-- 병 라벨이 BOURGOGNE CÔTE D'OR인 행의 한글·영문 이름을 별도 아펠라시옹으로 바로잡는다.
-- https://nuiton-beaunoy.fr/produit/bourgogne-cote-dor/ — “L’élevage se fait sur lies en fûts de chêne français pendant 10 mois.”
-- https://nuiton-beaunoy.fr/produit/bourgogne-chardonnay/ — “L’élevage se poursuit en cuve inox sur lies.”
-- https://www.enotria.com/products/pdf/nuiton-beaunoy-bourgogne-cote-d-or-chardonnay-2024 — “ABV | 12.5%”.
-- 일반 부르고뉴 샤르도네의 13%는 국내 수입사 시트에서 확인했다.
-- https://www.chikovino.com/_files/ugd/47aee3_0dea61ec8d8445a8ae7f3b7da0eeb255.pdf — “Alcohol 알코올”, “13 %”.
set local lock_timeout = '5s';

create temp table w_ren (id uuid primary key, old_ko text, old_en text, new_ko text, new_en text) on commit drop;
insert into w_ren values
  ('f2bddf7e-de73-53bf-afd9-22bf7bf63de3'::uuid, '뉘통 보누아 부르고뉴 샤르도네', 'Nuiton-Beaunoy Bourgogne Chardonnay', '뉘통 보누아 부르고뉴 꼬뜨 도르 샤르도네', 'Nuiton-Beaunoy Bourgogne Côte d''Or Chardonnay');

with parents as (
  update public.alcohol_items as i
  set name_ko = v.new_ko,
      name_en = v.new_en,
      other_names = (
        select coalesce(array_agg(distinct n), '{}')
        from unnest(coalesce(i.other_names, '{}') || array[v.old_ko, v.old_en]) as n
        where n is not null and n <> '' and n <> v.new_ko and n <> v.new_en
      ),
      updated_at = now()
  from w_ren v
  where i.id = v.id
    and i.name_ko = v.old_ko
    and i.name_en is not distinct from v.old_en
  returning i.id
)
update public.alcohol_items as c
set name_ko = v.new_ko || ' ' || c.vintage_year,
    name_en = case when c.name_en = v.old_en || ' ' || c.vintage_year then v.new_en || ' ' || c.vintage_year else c.name_en end,
    other_names = (
      select coalesce(array_agg(distinct n), '{}')
      from unnest(coalesce(c.other_names, '{}') || array[c.name_ko, c.name_en]) as n
      where n is not null and n <> '' and n <> v.new_ko || ' ' || c.vintage_year and n <> v.new_en || ' ' || c.vintage_year
    ),
    updated_at = now()
from parents p join w_ren v on v.id = p.id
where c.wine_item_id = p.id
  and c.vintage_year is not null
  and c.name_ko = v.old_ko || ' ' || c.vintage_year;
-- 같은 킨즈마라울리 마라니 크바렐리를 합치고 국내에서 확인된 13% 병의 행을 남긴다.
-- https://www.wine21.com/13_search/wine_view.html?Idx=175371 — “Kindzmarauli Marani, Kvareli”, “13~14 %”.
-- 와인21 병 사진 라벨은 2019년. https://gall.dcinside.com/mgallery/board/view/?id=wine&no=93052 — “ABV: 13%”.
-- https://www.alcozon.ge/products/kindzmarauli-marani-kvareli-dry-red-wine-750ml-13-5-2020 — “Kindzmarauli Marani Kvareli Dry Red Wine 750ml 13.5% 2020 (Georgia)”.
set local lock_timeout = '5s';

create temp table m_pairs (keep uuid, dropped uuid, abv numeric, base uuid) on commit drop;
insert into m_pairs (keep, dropped, abv) values
  ('8d8834ab-932f-565d-99ff-c129d14df6b2'::uuid, 'e6b46c8a-f583-5d69-95fe-6c5badb255e1'::uuid, 13::numeric);
update m_pairs set base = dropped;

-- Both rows must still exist.
delete from m_pairs m where not exists (select 1 from public.alcohol_items where id = m.keep)
  or not exists (select 1 from public.alcohol_items where id = m.dropped);
-- A taste record cannot change its drink: keep the row that has records; skip a pair where both have them.
update m_pairs m set keep = m.dropped, dropped = m.keep
  where exists (select 1 from public.drink_records r where r.alcohol_item_id = m.dropped)
    and not exists (select 1 from public.drink_records r where r.alcohol_item_id = m.keep);
delete from m_pairs m where exists (select 1 from public.drink_records r where r.alcohol_item_id = m.dropped);

-- Vintage rows: a dropped wine's vintage that the kept wine also has becomes a pair of its own.
insert into m_pairs (keep, dropped, abv, base)
  select kc.id, dc.id, null, m.base
  from m_pairs m
  join public.alcohol_items dc on dc.wine_item_id = m.dropped
  join public.alcohol_items kc on kc.wine_item_id = m.keep and kc.vintage_year = dc.vintage_year;
update m_pairs m set keep = m.dropped, dropped = m.keep
  where m.base <> m.dropped and m.base <> m.keep
    and exists (select 1 from public.drink_records r where r.alcohol_item_id = m.dropped)
    and not exists (select 1 from public.drink_records r where r.alcohol_item_id = m.keep);
-- If a vintage pair cannot merge, the whole wine pair is skipped.
delete from m_pairs m where m.base in (
  select c.base from m_pairs c where exists (select 1 from public.drink_records r where r.alcohol_item_id = c.dropped));

create temp table m_old on commit drop as
  select m.dropped, d.name_ko, d.name_en from m_pairs m join public.alcohol_items d on d.id = m.dropped;

-- The kept wine: the chosen name, the checked ABV, empty facts filled, every former name kept as an other name.
create temp table m_names on commit drop as
  select m.keep, m.dropped, m.abv, n.name_ko, n.name_en
  from m_pairs m join (select * from (values
    ('8d8834ab-932f-565d-99ff-c129d14df6b2', '킨즈마라울리 마라니 크바렐리', 'Kindzmarauli Marani Kvareli')
  ) x(id, name_ko, name_en)) n on n.id::uuid in (m.keep, m.dropped)
  where m.base = m.dropped or m.base = m.keep;
update public.alcohol_items i set
  name_ko = n.name_ko,
  name_en = n.name_en,
  abv_percent = coalesce(n.abv, i.abv_percent, d.abv_percent),
  other_names = (select coalesce(array_agg(distinct x), '{}') from unnest(
      coalesce(i.other_names, '{}') || coalesce(d.other_names, '{}') || array[i.name_ko, i.name_en, d.name_ko, d.name_en]) x
    where x is not null and x <> '' and x <> n.name_ko and x <> n.name_en),
  country_code = coalesce(i.country_code, d.country_code),
  region_key = coalesce(i.region_key, d.region_key),
  style_key = coalesce(i.style_key, d.style_key),
  producer_id = coalesce(i.producer_id, d.producer_id),
  grape_variety_keys = case when coalesce(cardinality(i.grape_variety_keys),0)=0 then d.grape_variety_keys else i.grape_variety_keys end,
  ingredient_keys = case when coalesce(cardinality(i.ingredient_keys),0)=0 then d.ingredient_keys else i.ingredient_keys end,
  production_process_keys = case when coalesce(cardinality(i.production_process_keys),0)=0 then d.production_process_keys else i.production_process_keys end,
  grape_shares = coalesce(i.grape_shares, d.grape_shares),
  making_amounts = coalesce(i.making_amounts, d.making_amounts),
  serving_temp_low_c = coalesce(i.serving_temp_low_c, d.serving_temp_low_c),
  serving_temp_high_c = coalesce(i.serving_temp_high_c, d.serving_temp_high_c),
  age_statement_years = coalesce(i.age_statement_years, d.age_statement_years),
  suggested_price_won = coalesce(i.suggested_price_won, d.suggested_price_won),
  suggested_price_year = coalesce(i.suggested_price_year, d.suggested_price_year),
  korea_sale_seen = i.korea_sale_seen or d.korea_sale_seen,
  updated_at = now()
from m_names n join public.alcohol_items d on d.id = n.dropped
where i.id = n.keep;
-- A kept vintage row keeps its name and takes the other's names, ABV and sale mark.
update public.alcohol_items i set
  abv_percent = coalesce(i.abv_percent, d.abv_percent),
  other_names = (select coalesce(array_agg(distinct x), '{}') from unnest(
      coalesce(i.other_names, '{}') || coalesce(d.other_names, '{}') || array[d.name_ko, d.name_en]) x
    where x is not null and x <> '' and x <> i.name_ko and x is distinct from i.name_en),
  korea_sale_seen = i.korea_sale_seen or d.korea_sale_seen,
  updated_at = now()
from m_pairs m join public.alcohol_items d on d.id = m.dropped
where i.id = m.keep and m.base <> m.dropped and m.base <> m.keep;

update public.alcohol_tasting_profiles p set
  sweetness = coalesce(p.sweetness, d.sweetness),
  acidity = coalesce(p.acidity, d.acidity),
  bitterness = coalesce(p.bitterness, d.bitterness),
  astringency = coalesce(p.astringency, d.astringency),
  body = coalesce(p.body, d.body),
  carbonation = coalesce(p.carbonation, d.carbonation),
  aroma_intensity = coalesce(p.aroma_intensity, d.aroma_intensity),
  finish_length = coalesce(p.finish_length, d.finish_length),
  finish_character = coalesce(p.finish_character, d.finish_character),
  updated_at = now()
from m_pairs m join public.alcohol_tasting_profiles d on d.alcohol_item_id = m.dropped
where p.alcohol_item_id = m.keep;

-- Members' uses move to the kept row.
update public.drink_discovery_events x set alcohol_item_id = m.keep from m_pairs m where x.alcohol_item_id = m.dropped;
update public.label_reads x set alcohol_item_id = m.keep from m_pairs m where x.alcohol_item_id = m.dropped;
update public.bottle_shares x set alcohol_item_id = m.keep from m_pairs m where x.alcohol_item_id = m.dropped;
update public.user_saved_drinks x set alcohol_item_id = m.keep from m_pairs m where x.alcohol_item_id = m.dropped
  and not exists (select 1 from public.user_saved_drinks y where y.user_id = x.user_id and y.alcohol_item_id = m.keep);
update public.user_fit_judgments f set drink_ids = (select array_agg(distinct coalesce(m.keep, d)) from unnest(f.drink_ids) d left join m_pairs m on m.dropped = d)
  where f.drink_ids && (select array_agg(dropped) from m_pairs);
update public.price_band_drinks x set alcohol_item_id = m.keep from m_pairs m where x.alcohol_item_id = m.dropped
  and not exists (select 1 from public.price_band_drinks y where y.alcohol_item_id = m.keep);
insert into public.catalog_search_signals (alcohol_item_id, known, staple, picks, updated_at)
  select m.keep, bool_or(s.known), bool_or(s.staple), sum(s.picks), now()
  from public.catalog_search_signals s join m_pairs m on m.dropped = s.alcohol_item_id group by m.keep
  on conflict (alcohol_item_id) do update set known = catalog_search_signals.known or excluded.known,
    staple = catalog_search_signals.staple or excluded.staple, picks = catalog_search_signals.picks + excluded.picks, updated_at = now();

-- The dropped wine's other vintage rows move under the kept wine and take its name.
update public.alcohol_items x set wine_item_id = m.keep, updated_at = now()
  from m_pairs m where x.wine_item_id = m.dropped and m.base = m.dropped
  and not exists (select 1 from m_pairs c where c.dropped = x.id);
update public.alcohol_items x set wine_item_id = m.keep, updated_at = now()
  from m_pairs m where x.wine_item_id = m.dropped and m.base = m.keep
  and not exists (select 1 from m_pairs c where c.dropped = x.id);
update public.alcohol_items c set
  name_ko = k.name_ko || ' ' || c.vintage_year,
  name_en = case when c.name_en = o.name_en || ' ' || c.vintage_year then k.name_en || ' ' || c.vintage_year else c.name_en end,
  other_names = (select coalesce(array_agg(distinct x), '{}') from unnest(coalesce(c.other_names, '{}') || array[c.name_ko, c.name_en]) x
    where x is not null and x <> '' and x <> k.name_ko || ' ' || c.vintage_year),
  updated_at = now()
from m_pairs m join m_old o on o.dropped = m.dropped join public.alcohol_items k on k.id = m.keep
where (m.base = m.dropped or m.base = m.keep) and c.wine_item_id = m.keep and c.vintage_year is not null
  and c.name_ko = o.name_ko || ' ' || c.vintage_year;

-- Photo: the kept row's stays; the dropped row's moves over only when the kept row has none.
update public.catalog_media_assets a set alcohol_item_id = m.keep, updated_at = now()
  from m_pairs m where a.alcohol_item_id = m.dropped
  and not exists (select 1 from public.catalog_media_assets b where b.alcohol_item_id = m.keep);
update public.catalog_photo_vectors v set alcohol_item_id = m.keep
  from m_pairs m where v.alcohol_item_id = m.dropped
  and exists (select 1 from public.catalog_media_assets a where a.alcohol_item_id = m.keep and a.media_path = v.media_path);

delete from public.catalog_search_signals s using m_pairs m where s.alcohol_item_id = m.dropped;
delete from public.price_band_drinks s using m_pairs m where s.alcohol_item_id = m.dropped;
delete from public.catalog_photo_vectors v using m_pairs m where v.alcohol_item_id = m.dropped;
delete from public.catalog_media_assets a using m_pairs m where a.alcohol_item_id = m.dropped;
delete from public.alcohol_tasting_profiles p using m_pairs m where p.alcohol_item_id = m.dropped;
delete from public.alcohol_items i using m_pairs m where i.id = m.dropped and m.base <> m.dropped and m.base <> m.keep;
delete from public.alcohol_items i using m_pairs m where i.id = m.dropped;
