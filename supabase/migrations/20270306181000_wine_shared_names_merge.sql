-- 한국어 이름이 같던 와인 중 같은 와인으로 확인된 25쌍을 한 줄로 합친다(같은 집의 생산자 줄이 둘이던 경우 등).
-- 두 줄의 도수가 다르면 웹에서 확인한 도수로 두고, 확인하지 못한 쌍은 합치지 않았다. 빈티지 줄과 회원 사용 기록은 남길 줄로 옮긴다.
-- 근거: manual-import/fill-work/collect/2026-12-21_shared_names/ (out_*.jsonl, out_research_*.jsonl).
set local lock_timeout = '5s';

create temp table m_pairs (keep uuid, dropped uuid, abv numeric, base uuid) on commit drop;
insert into m_pairs (keep, dropped, abv) values
  ('18642b4f-d495-51c8-aa95-cc88634ccaed'::uuid, 'c87d36ca-b022-5212-b744-6af39571b4d5'::uuid, null::numeric),
  ('e8531101-674f-5b15-98a7-449dee93d25d'::uuid, '18719f90-ed6a-58f2-943b-f2d708301bfc'::uuid, null::numeric),
  ('8e4a4ee3-3e19-54a2-870b-f34be3e87fc6'::uuid, 'ba1af0aa-2412-5bf4-9dde-52c7d64f88a4'::uuid, null::numeric),
  ('5a417e61-d5f0-5dc4-82dc-49daf78eae5b'::uuid, '55d0da82-1dec-5c6e-9e6b-67f05ff58792'::uuid, null::numeric),
  ('04f81b85-3316-559a-9d25-d3907cd0c852'::uuid, 'e33196cb-31b8-51ab-a08c-aee090968f9e'::uuid, null::numeric),
  ('e13cbe20-2f31-55d8-b96d-386612a67348'::uuid, '3ff8be5b-561f-5741-95f5-1e42a93d24de'::uuid, null::numeric),
  ('fcaef9e0-b4ff-514e-b466-2fac19eb04de'::uuid, '8ed14f91-4bf2-5975-877b-8bd814aa1b74'::uuid, null::numeric),
  ('4865efba-b977-5931-892d-f2ae5f2ecc5a'::uuid, '6fc5bec2-b807-553d-99ab-1210b96716ca'::uuid, null::numeric),
  ('78a61831-280f-575b-b3cf-a17d42a73a4d'::uuid, '9067b944-233d-51b1-b784-0b28a4a7b17e'::uuid, null::numeric),
  ('c96f83fb-f349-5a32-83f9-e3c1d94d0466'::uuid, '268dbcbb-2386-5adb-be78-7cb197aaf86b'::uuid, null::numeric),
  ('5d0537d2-60fd-50e8-b760-7ba8d00ee361'::uuid, 'e1f2d18e-109c-5384-a7ff-a6068bea940c'::uuid, null::numeric),
  ('b66bc7df-de39-5272-aa0f-93a9b0c4bb97'::uuid, '8c099795-a4d4-5843-8637-a38973b5d2ef'::uuid, null::numeric),
  ('0d6dec4d-9e7f-5931-a190-985e7e7bb8d4'::uuid, '0fa083a1-5ee6-5670-93cd-21ec0ac01510'::uuid, null::numeric),
  ('40dfb5ca-6bdd-539a-b4ed-ccf5c8eef9ba'::uuid, '410cb02d-8143-534b-a361-94bfcb14316b'::uuid, null::numeric),
  ('3d47cd0a-7040-5757-a310-984f273c89a8'::uuid, '73b64104-bfd5-59a5-9b0a-c6e829f9ea68'::uuid, 13.5::numeric),
  ('7692dffd-b92a-574d-b7db-fda65660022d'::uuid, '1515d291-56c4-55d2-8328-7fa4b44dc951'::uuid, null::numeric),
  ('41377352-01aa-5bed-857d-923a2d2be143'::uuid, 'e3b13311-c564-5b81-b6b3-e3da2ea521da'::uuid, 7::numeric),
  ('ddcddf85-bda3-504e-9f0f-e5965083e0ce'::uuid, 'aef887ce-7726-51d1-82fa-fc80df489f72'::uuid, null::numeric),
  ('3be99b4a-e2ce-5b08-8e68-984bb18348a2'::uuid, '2956f5c2-d29c-5f19-80a0-6c16da97c5de'::uuid, 13::numeric),
  ('57c13953-4c21-55a1-a9a5-301fb743f9dd'::uuid, '7267def7-ee07-5efb-b48f-e1b58e6c0d75'::uuid, 14.5::numeric),
  ('df1fea92-87ad-5326-ae6c-263c5438ecce'::uuid, '05353cb7-820b-5b1d-a92b-88da39a7a6cb'::uuid, null::numeric),
  ('dfc22980-c400-5a90-a343-c7b27cb2a32e'::uuid, '532ce8fc-ea3e-5e7c-82a6-f098ad2e9537'::uuid, 13::numeric),
  ('e8b682da-a6b8-5a0f-9c0d-06a862e35c5f'::uuid, '6b2491c6-fb92-5204-a0cf-f347dee81391'::uuid, null::numeric),
  ('298e34e8-d3f3-5af8-a650-a07a412919a1'::uuid, 'e3d2f61d-7c97-5fab-b4bb-9fefd55b9dc8'::uuid, null::numeric),
  ('3e6d77b1-07c3-5f41-9509-21043ce11226'::uuid, '63a90369-176e-53ff-a203-275b1bbcba71'::uuid, 13.5::numeric);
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
    ('18642b4f-d495-51c8-aa95-cc88634ccaed', '1865 셀렉티드 빈야드 메를로', '1865 Selected Vineyard Merlot'),
    ('e8531101-674f-5b15-98a7-449dee93d25d', '치아치 파비우스', 'Ciacci Fabivs'),
    ('8e4a4ee3-3e19-54a2-870b-f34be3e87fc6', '발비 소프라니 갈라 로사', 'Balbi Soprani Gala Rosa'),
    ('5a417e61-d5f0-5dc4-82dc-49daf78eae5b', '사이먼 패밀리 나파 밸리 골든 오르 소비뇽 블랑', 'Simon Family Estate Golden Ore Sauvignon Blanc'),
    ('04f81b85-3316-559a-9d25-d3907cd0c852', '에밀리아나 에코 발란스 까베르네 소비뇽', 'Emiliana Ecobalance Cabernet Sauvignon'),
    ('e13cbe20-2f31-55d8-b96d-386612a67348', '크리스티앙 고세 크루아 꾸르셀 블랑 드 피노 누아 그랑 크뤼', 'Christian Gosset Croix-Courcelles Blancs de Pinot Noir Grand Cru'),
    ('fcaef9e0-b4ff-514e-b466-2fac19eb04de', '다나 에스테이트 허쉬 빈야드 까베르네 소비뇽', 'Dana Estates Hershey Vineyards Cabernet Sauvignon'),
    ('4865efba-b977-5931-892d-f2ae5f2ecc5a', '모알라 부르고뉴 오트 코트 드 뉘 레 비뉴 오트', 'Moillard Bourgogne Hautes-Côtes de Nuits Les Vignes Hautes'),
    ('78a61831-280f-575b-b3cf-a17d42a73a4d', '벨비 파비용 메를로', 'Bellevie Pavillon Merlot'),
    ('c96f83fb-f349-5a32-83f9-e3c1d94d0466', '시로 파첸티 브루넬로 디 몬탈치노 베키에 비녜', 'Siro Pacenti Brunello di Montalcino Vecchie Vigne'),
    ('5d0537d2-60fd-50e8-b760-7ba8d00ee361', '장 끌로드 부아세 샤블리', 'Jean-Claude Boisset Chablis'),
    ('b66bc7df-de39-5272-aa0f-93a9b0c4bb97', '탈라몬티 트레 사지', 'Talamonti Tre Saggi Montepulciano d''Abruzzo'),
    ('0d6dec4d-9e7f-5931-a190-985e7e7bb8d4', '줄리엣 빅토르 브뤼 나튀르', 'Juliet Victor Brut Nature'),
    ('40dfb5ca-6bdd-539a-b4ed-ccf5c8eef9ba', '파워스 쉐리던 까베르네 소비뇽 리저브', 'Powers Sheridan Cabernet Sauvignon Reserve'),
    ('3d47cd0a-7040-5757-a310-984f273c89a8', '도멘 드 몽티유 뉘 생 조르주 프리미에 크뤼 오 토레', 'Domaine de Montille Nuits-Saint-Georges 1er Cru Aux Thorey'),
    ('7692dffd-b92a-574d-b7db-fda65660022d', '아르노 에 소피 본 로마네 하모니', 'Arnaud et Sophie Vosne-Romanee Harmonie'),
    ('41377352-01aa-5bed-857d-923a2d2be143', '골든버블 모스카토', 'Golden Bubbles Moscato'),
    ('ddcddf85-bda3-504e-9f0f-e5965083e0ce', '놀렌 에르벤 리슬링 드라이', 'Nollen Erben Riesling Dry'),
    ('3be99b4a-e2ce-5b08-8e68-984bb18348a2', '카발로또 피너', 'Cavallotto Pinner'),
    ('57c13953-4c21-55a1-a9a5-301fb743f9dd', '풀리니 브루넬로 디 몬탈치노', 'Fuligni Brunello di Montalcino'),
    ('df1fea92-87ad-5326-ae6c-263c5438ecce', '달바 콜헤이타 블랑코', 'Dalva Colheita Branco'),
    ('dfc22980-c400-5a90-a343-c7b27cb2a32e', '레 볼테 델 오르넬라이아', 'Le Volte dell''Ornellaia'),
    ('e8b682da-a6b8-5a0f-9c0d-06a862e35c5f', '미라벤토 모스카토 다스티', 'Miravento Moscato d''Asti'),
    ('298e34e8-d3f3-5af8-a650-a07a412919a1', '레뚜알 뒤 레장', 'L''Etoile du Raisin'),
    ('3e6d77b1-07c3-5f41-9509-21043ce11226', '미티크 랑그독 루즈', 'Mythique Languedoc Rouge')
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

