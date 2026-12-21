-- 한국어 이름이 같던 와인 6쌍을 회원 확인에 따라 합친다: 빈티지마다 도수가 조금 다른 같은 와인은 국내 판매 병의 도수로,
-- 피에르 모레는 부르고뉴 꼬뜨 도르로 이름이 바뀐 같은 와인, 라파주 아무르는 로제 한 가지뿐이라 화이트로 잘못 든 줄을 로제에 합친다.
-- 근거: manual-import/fill-work/collect/2026-12-21_shared_names/user_check.md.
set local lock_timeout = '5s';

create temp table m_pairs (keep uuid, dropped uuid, abv numeric, base uuid) on commit drop;
insert into m_pairs (keep, dropped, abv) values
  ('a147540c-7bd5-533f-b334-c9eab5724563'::uuid, 'a7e0afc5-db7d-5f35-9b55-28b8828076d9'::uuid, 13.5::numeric),
  ('3f61deb5-036c-5f2c-a9dd-7e91bab01083'::uuid, '0b70effe-7bf0-5b9a-8cb7-9826c7d09068'::uuid, 12::numeric),
  ('fa3af586-0a9d-580a-873a-d420cdb700b9'::uuid, '4a860c04-62fa-5228-9309-0ee0a7bd0ff7'::uuid, 12.6::numeric),
  ('905de3d9-4206-5c0a-8633-de1e7399f23b'::uuid, '8d2c725e-c6df-5cef-b447-4cb66d2ccedf'::uuid, 14::numeric),
  ('4f908469-b9b9-5882-946a-bea6526133d0'::uuid, '64bd8950-11fa-5d6b-a8c5-457f3c27b57c'::uuid, 12.5::numeric),
  ('95420404-a065-5e4e-a334-9cb9daa8d4fe'::uuid, '5bf1d7fb-52f9-558e-9584-8773b3019053'::uuid, 13::numeric);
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
    ('a147540c-7bd5-533f-b334-c9eab5724563', '퍼포먼스 까베르네 소비뇽 나파 밸리', 'Performance Cabernet Sauvignon Napa Valley'),
    ('3f61deb5-036c-5f2c-a9dd-7e91bab01083', '애쉬톤 힐스 리저브 샤르도네', 'Ashton Hills Reserve Chardonnay'),
    ('fa3af586-0a9d-580a-873a-d420cdb700b9', '피에르 모레 부르고뉴 꼬뜨 도르 샤르도네', 'Pierre Morey Bourgogne Côte d''Or Chardonnay'),
    ('905de3d9-4206-5c0a-8633-de1e7399f23b', '꽈사르 그란 레세르바 까르미네르', 'Quasar Gran Reserva Carmenere'),
    ('4f908469-b9b9-5882-946a-bea6526133d0', '아르노 마르겐 르 브뤼 프리미에 크뤼', 'Arnaud Margaine Le Brut Premier Cru'),
    ('95420404-a065-5e4e-a334-9cb9daa8d4fe', '도멘 라파주 아무르 로제', 'Domaine Lafage Amour Rose')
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

