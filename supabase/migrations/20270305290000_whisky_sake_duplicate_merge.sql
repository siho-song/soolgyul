-- 위스키·사케 이름 검수에서 같은 술로 확인된 57쌍을 한 줄로 합친다. 남길 줄은 기록이 있는 줄(둘 다 있으면 건너뜀),
-- 이름은 국내 판매 줄의 이름, 도수는 국내에서 파는 병의 도수(버팔로 트레이스 45, 글렌피딕 21년 40 등 웹에서 확인)로 둔다.
-- 저장·검색·공유·가격대 목록은 남길 줄로 옮기고, 사진은 남길 줄에 없을 때만 옮긴다. 지운 줄의 이름은 다른 이름에 남긴다.
-- 근거: manual-import/fill-work/collect/2026-12-20_name_consistency/ (out_s_*.jsonl same_as, out_abv_1.jsonl).
set local lock_timeout = '5s';

create temp table m_pairs (keep uuid, dropped uuid, abv numeric) on commit drop;
insert into m_pairs values
  ('4513b796-78de-589c-93f4-cb548eb32e88'::uuid, '80dbe836-8c5e-53f8-99c1-f1a5b9066d07'::uuid, null::numeric),
  ('59ea2bf6-3aab-5f4d-bdc3-39745a90f0c1'::uuid, '9b1c6bd4-2f7e-54bd-a11e-1c9c0fd6c848'::uuid, null::numeric),
  ('c0333b9e-f006-5710-8aab-b5b5e83160bb'::uuid, 'd52446ad-e47e-56f7-9d97-568849fa2ff9'::uuid, null::numeric),
  ('03629f91-44fc-502a-93b4-304d2384f080'::uuid, '03eeeb9f-6a07-54c5-befc-0c93badfa72e'::uuid, null::numeric),
  ('3c44909c-3400-5ebd-b948-8a891cc9cbe0'::uuid, 'f8394218-c0b4-5cff-9e15-da48dad8d9dd'::uuid, null::numeric),
  ('0c127013-2b2c-545a-a68a-7b947027fd6c'::uuid, 'aca5a55e-fd07-522e-bec3-6ba87ba7f634'::uuid, null::numeric),
  ('fa2096c2-0cdd-50ac-b1f0-e7c18122cd34'::uuid, '3fd6d803-bef3-53ca-b573-4eb233fe57a9'::uuid, 45::numeric),
  ('97d0873f-8db9-54fe-b5d0-01f3466b0658'::uuid, '446c3fde-d2e7-58c4-8b9a-52d26ba3dada'::uuid, null::numeric),
  ('1b2799e0-3565-5a6c-a313-727c2f8d8f12'::uuid, 'adca41fb-7a2e-537b-a823-2f84d2435a24'::uuid, null::numeric),
  ('fef0ee4d-e442-566e-a1e3-3cd34be8b337'::uuid, '87e51abd-2b6f-5881-81be-8e10abaa0fb6'::uuid, null::numeric),
  ('8364ec40-299b-5d55-baf3-6a08b43af908'::uuid, '70590981-cf8c-5794-89db-01138efee36b'::uuid, null::numeric),
  ('bc8dfd63-e943-5138-8806-898cf5ec8775'::uuid, 'ceb5d1ef-4767-5d0c-8120-80cb7cd80b3b'::uuid, null::numeric),
  ('6c8415e3-c88f-5a8a-a360-2b711dd26177'::uuid, 'd42305db-f178-5c17-91d6-b516ef71187f'::uuid, null::numeric),
  ('45e57058-e348-5c10-96f5-31bd2b622081'::uuid, '32aed006-6a1c-5c76-b2d4-7ca19c078bfa'::uuid, null::numeric),
  ('98ad3967-11e6-5a12-88aa-5368f56620fa'::uuid, '566b5808-0a24-5ae9-a00b-4dcad04f769c'::uuid, 43::numeric),
  ('de913ce1-d384-57dd-b628-8b5aaf4d9aaa'::uuid, '2a5f7dd3-d1c7-51e5-b8ae-3025f2cd0560'::uuid, null::numeric),
  ('d7bf633c-19db-5525-8807-667af5de39e7'::uuid, 'ae94979e-d98b-5867-929d-0ca9d612b335'::uuid, null::numeric),
  ('a18b892c-51cd-5d69-af7d-2a6fa8d142da'::uuid, 'b0169280-d69e-526d-889b-84341542bea5'::uuid, null::numeric),
  ('9259b3b7-4633-5b7d-97c7-dc053e3e8a42'::uuid, '346c75d8-2bb3-5e3d-a017-b65daa8c572f'::uuid, null::numeric),
  ('7a8c8956-01e0-5aac-b964-7483df02d810'::uuid, '77ee644a-b524-5962-9769-b14891015e6c'::uuid, null::numeric),
  ('eed321cd-1c12-5c31-b1d2-acc6c0359843'::uuid, '8bf917ff-d66c-5caf-b035-3018e5871e60'::uuid, null::numeric),
  ('7b1af5b1-443e-5c71-ae6e-bb478b6da91f'::uuid, 'f34c85cd-d494-5efc-8f5d-ca49e4c75641'::uuid, null::numeric),
  ('709501ce-cb26-5252-87a9-0c8a7d9f873e'::uuid, '4a607be0-4617-5a2c-b544-167e5417dab7'::uuid, null::numeric),
  ('397295be-1508-5e02-9571-b5cf5198db02'::uuid, '22416176-c859-5e5b-a444-492f9ffb1338'::uuid, null::numeric),
  ('1fee9204-1ac2-5c12-8acd-ed731cae9c39'::uuid, 'f2033ecf-f33f-5ee6-acde-eb9f8f3c00ac'::uuid, null::numeric),
  ('be768074-c79d-58ff-8242-732b878c798b'::uuid, '15889ae2-c3e0-5f46-9c75-978ccd39db18'::uuid, 45.5::numeric),
  ('ab63d6b1-6ab8-5a4c-816f-7fadaf10037f'::uuid, '7665dabc-a319-5956-b436-a9aa6fa26f93'::uuid, null::numeric),
  ('b1e60e05-7a5d-594b-9be0-0a648c961436'::uuid, '26c97c94-2ba5-550b-8c7d-015bbcb0e80a'::uuid, 43.8::numeric),
  ('484983d5-0f64-5f3b-9228-11ef977f44b7'::uuid, '261cf3c8-c797-5af8-afdd-8dfd937a1c82'::uuid, null::numeric),
  ('fb7e51fc-f7de-5a7a-90ce-143ae40ffe24'::uuid, 'd8174245-ae98-5d16-9153-c7195fe39b02'::uuid, null::numeric),
  ('efec670e-a993-5fac-b260-862788a2ab49'::uuid, '31a6f3c1-979c-5511-b2fa-b56ef9570914'::uuid, null::numeric),
  ('3ed05f75-dc9a-5926-b563-3182c0dfc14c'::uuid, 'aed5ceb2-b6c2-5c2f-a4ac-83ce77baf160'::uuid, null::numeric),
  ('5295675c-0a01-518e-93e0-007e06c81e8e'::uuid, 'a5fde842-a837-5236-95c3-4c36d165cbe2'::uuid, null::numeric),
  ('767905eb-2ef8-5ab5-b8b8-246343808c77'::uuid, '7a90b84c-5ac4-5bc5-86b7-00e671d919cc'::uuid, 40::numeric),
  ('f590d7ad-5be0-51a9-85f7-c38fa4c36fde'::uuid, '06448e1b-015e-5a47-9590-51b9fab969fa'::uuid, 40::numeric),
  ('6ead16a1-ab52-5594-9b5c-911985628231'::uuid, '653925d0-d08d-544a-8b4e-f57bcaf57992'::uuid, 43::numeric),
  ('f7e29145-c57f-536b-af76-74960eb7763f'::uuid, 'c091ecbe-5fee-526a-a156-2aaf32084f07'::uuid, null::numeric),
  ('6fd482ec-7914-5e96-975e-746f3f055f9a'::uuid, '45322dc4-01cf-5829-be72-c172563fa850'::uuid, null::numeric),
  ('a82a5095-69c5-5a97-b15e-312b6f1a195d'::uuid, 'd259207c-6f9a-5999-8a01-b3b2bb7c2280'::uuid, null::numeric),
  ('ae2987fe-6ce8-5f86-95b7-4355c2c25670'::uuid, '9029ed37-915f-53f3-b071-aab5377a2dc2'::uuid, 45::numeric),
  ('610a769a-0048-54b1-8b31-21974c9e0ec7'::uuid, 'ebcf77ac-3336-57fe-a16a-6e00ddc98090'::uuid, 40::numeric),
  ('91da1a25-f273-59c9-8538-a2566894f2b0'::uuid, '862efb93-0f84-5ffe-b001-3b7be3aec530'::uuid, null::numeric),
  ('6d31cc92-5981-5894-a9bc-ff1f2d89aff0'::uuid, '71bf484a-b08c-5508-b206-cc7935efd044'::uuid, null::numeric),
  ('fbf382dc-15ed-573c-a727-9cd1a129b2e1'::uuid, '788e5aa0-8afa-528c-b434-3541add2a312'::uuid, null::numeric),
  ('c0cdd78c-96f5-548c-b527-329501197e73'::uuid, '88feef1a-9c8b-5989-a2d9-6f3ef423b30d'::uuid, null::numeric),
  ('9c0ee267-1462-5936-8b1f-3557559cc87f'::uuid, '9322cc46-bdb7-52d1-9e0c-4fe14dc26533'::uuid, null::numeric),
  ('07fc34f6-f5aa-5344-b2ef-a7ecac27725c'::uuid, '853dd516-e1f4-586f-bffd-c7cd74b48001'::uuid, null::numeric),
  ('9f0f5b5f-5a15-580e-99c8-188ec7a28817'::uuid, 'bc595d3c-b19b-5d9d-8fcc-9f1ce9f07869'::uuid, null::numeric),
  ('bbc5395f-f160-5240-b62d-56745af9ff67'::uuid, 'fb035d5c-95ea-596c-904c-adb59d7c3e70'::uuid, null::numeric),
  ('d0f4b69b-bbd7-52f3-93ab-69cc0697384d'::uuid, 'e7ac0152-a665-5f99-a8c3-b7a394bcf18b'::uuid, null::numeric),
  ('23b04990-3036-5139-8026-158cb9634c9a'::uuid, 'd2371064-8dba-514a-b2c4-98b5cb42ede2'::uuid, null::numeric),
  ('f2bd0c2a-d0a7-5ca0-9f56-3e64ae2f3037'::uuid, '7efa48e2-7884-53ae-a2b0-b63323654a29'::uuid, null::numeric),
  ('f2bd0c2a-d0a7-5ca0-9f56-3e64ae2f3037'::uuid, '761eedec-ed68-5e33-a9e9-c97e5a29d3cd'::uuid, null::numeric),
  ('f1c500a9-62d8-5f51-aa2b-a9714cac482c'::uuid, 'd9691d0a-b28d-5c48-9aac-405ff45e534d'::uuid, null::numeric),
  ('dbb343ee-3c17-52f7-8b5f-f7a99de6c10f'::uuid, '4ea9d2d0-30d4-5e77-99dc-8674f0e2dee3'::uuid, null::numeric),
  ('075f12bb-8436-59c0-95e0-f1280ac0f260'::uuid, '9d740221-c9fe-5e15-961f-337f01e02cde'::uuid, null::numeric),
  ('f0d4164f-aa2f-577b-9ebf-fede17195946'::uuid, '1b129dbb-af9d-5520-8fa6-79d814e6496e'::uuid, null::numeric);

-- Both rows must still exist.
delete from m_pairs m where not exists (select 1 from public.alcohol_items where id = m.keep)
  or not exists (select 1 from public.alcohol_items where id = m.dropped);
-- A taste record cannot change its drink: keep the row that has records; skip a pair where both have them.
update m_pairs m set keep = m.dropped, dropped = m.keep
  where exists (select 1 from public.drink_records r where r.alcohol_item_id = m.dropped)
    and not exists (select 1 from public.drink_records r where r.alcohol_item_id = m.keep);
delete from m_pairs m where exists (select 1 from public.drink_records r where r.alcohol_item_id = m.dropped);

-- The kept row: the chosen name stays the designated row's, its ABV the checked one, empty facts filled, every former name kept as an other name.
create temp table m_names on commit drop as
  select m.keep, m.dropped, m.abv, n.name_ko, n.name_en
  from m_pairs m join (select * from (values
    ('4513b796-78de-589c-93f4-cb548eb32e88', '믹터스 US*1 싱글 배럴 라이', 'Michter''s US*1 Single Barrel Rye'),
    ('59ea2bf6-3aab-5f4d-bdc3-39745a90f0c1', '컴파스 박스 그레이트 킹 스트리트 글래스고 블렌드', 'Compass Box Great King Street Glasgow Blend'),
    ('c0333b9e-f006-5710-8aab-b5b5e83160bb', '컴파스 박스 그레이트 킹 스트리트 아티스트 블렌드', 'Compass Box Great King Street Artist''s Blend'),
    ('03629f91-44fc-502a-93b4-304d2384f080', '올드 파 12년', 'Old Parr 12 Year Old'),
    ('3c44909c-3400-5ebd-b948-8a891cc9cbe0', '로얄살루트 21년 해리스 리드 핑크 에디션', 'Royal Salute 21 Year Old Harris Reed Pink Edition'),
    ('0c127013-2b2c-545a-a68a-7b947027fd6c', '톰슨 브로스 6년 TB/BSW 블렌디드 위스키', 'Thompson Bros 6 Year Old TB/BSW Blended Whisky'),
    ('fa2096c2-0cdd-50ac-b1f0-e7c18122cd34', '버팔로 트레이스', 'Buffalo Trace'),
    ('97d0873f-8db9-54fe-b5d0-01f3466b0658', '헤븐힐 7년 바틀드 인 본드', 'Heaven Hill 7 Year Old Bottled in Bond'),
    ('1b2799e0-3565-5a6c-a313-727c2f8d8f12', '미야사카 준마이 긴죠 미야마니시키', 'Miyasaka Junmai Ginjo Miyamanishiki'),
    ('fef0ee4d-e442-566e-a1e3-3cd34be8b337', '미야사카 준마이 긴죠 야마다니시키', 'Miyasaka Junmai Ginjo Yamadanishiki'),
    ('8364ec40-299b-5d55-baf3-6a08b43af908', '달달 달무낙 10년 아티스트 무니 팔도에디션 No.5 장영실', 'DalDal Dalmunach 10 Year Old Artist Mooni Paldo Edition No.5 Jang Yeong-sil'),
    ('bc8dfd63-e943-5138-8806-898cf5ec8775', '아벨라워 12년', 'Aberlour 12 Year Old'),
    ('6c8415e3-c88f-5a8a-a360-2b711dd26177', '아벨라워 아부나흐 셰리 캐스크 컬렉션 에디션 1', 'Aberlour A''bunadh Sherry Cask Collection Edition 1'),
    ('45e57058-e348-5c10-96f5-31bd2b622081', '벤리악 더 트웰브', 'BenRiach The Twelve'),
    ('98ad3967-11e6-5a12-88aa-5368f56620fa', '벤리악 더 오리지널 텐', 'BenRiach The Original Ten'),
    ('de913ce1-d384-57dd-b628-8b5aaf4d9aaa', '블라드녹 14년 올로로쏘 셰리 캐스크', 'Bladnoch 14 Year Old Oloroso Sherry Cask'),
    ('d7bf633c-19db-5525-8807-667af5de39e7', '보모어 애스턴 마틴 21년 마스터스 셀렉션 에디션 1', 'Bowmore Aston Martin 21 Year Old Masters Selection Edition 1'),
    ('a18b892c-51cd-5d69-af7d-2a6fa8d142da', '보모어 18년 셰리 캐스크', 'Bowmore 18 Year Old Sherry Cask'),
    ('9259b3b7-4633-5b7d-97c7-dc053e3e8a42', '보모어 21년 셰리 캐스크', 'Bowmore 21 Year Old Sherry Cask'),
    ('7a8c8956-01e0-5aac-b964-7483df02d810', '브룩라디 8년 더 라디', 'Bruichladdich 8 Year Old The Laddie'),
    ('eed321cd-1c12-5c31-b1d2-acc6c0359843', '옥토모어 15.3 에디션', 'Octomore 15.3 Edition'),
    ('7b1af5b1-443e-5c71-ae6e-bb478b6da91f', '옥토모어 16.2 에디션', 'Octomore 16.2 Edition'),
    ('709501ce-cb26-5252-87a9-0c8a7d9f873e', '옥토모어 16.3 에디션', 'Octomore 16.3 Edition'),
    ('397295be-1508-5e02-9571-b5cf5198db02', '옥토모어 17.1 에디션', 'Octomore 17.1 Edition'),
    ('1fee9204-1ac2-5c12-8acd-ed731cae9c39', '옥토모어 17.3 에디션', 'Octomore 17.3 Edition'),
    ('be768074-c79d-58ff-8242-732b878c798b', '카퍼도닉 25년 피티드', 'Caperdonich 25 Year Old Peated'),
    ('ab63d6b1-6ab8-5a4c-816f-7fadaf10037f', '클라이넬리시 12년 스페셜 릴리즈 2022', 'Clynelish 12 Year Old Special Release 2022'),
    ('b1e60e05-7a5d-594b-9be0-0a648c961436', '달모어 21년', 'Dalmore 21 Year Old'),
    ('484983d5-0f64-5f3b-9228-11ef977f44b7', '발레친 에드라두어 18년 캐스크 스트렝스 배치 2', 'Ballechin Edradour 18 Year Old Cask Strength Batch 2'),
    ('fb7e51fc-f7de-5a7a-90ce-143ae40ffe24', '페이블 8년 블렌디드 몰트 배치 3: 선장의 딸', 'Fable 8 Year Old Blended Malt Batch 3: The Captain''s Daughter'),
    ('efec670e-a993-5fac-b260-862788a2ab49', '글렌 기어리 파운더스 리저브 1797', 'Glen Garioch Founder''s Reserve 1797'),
    ('3ed05f75-dc9a-5926-b563-3182c0dfc14c', '글렌알라키 싱글 캐스크 2011 14년 올로로쏘 혹스헤드 #1664', 'GlenAllachie Single Cask 2011 14 Year Old Oloroso Hogshead #1664'),
    ('5295675c-0a01-518e-93e0-007e06c81e8e', '글렌피딕 오차드 익스페리멘트', 'Glenfiddich Orchard Experiment'),
    ('767905eb-2ef8-5ab5-b8b8-246343808c77', '글렌피딕 21년', 'Glenfiddich 21 Year Old'),
    ('f590d7ad-5be0-51a9-85f7-c38fa4c36fde', '글렌피딕 21년 그랑 리제르바', 'Glenfiddich 21 Year Old Gran Reserva'),
    ('6ead16a1-ab52-5594-9b5c-911985628231', '더 글렌리벳 18년', 'The Glenlivet 18 Year Old'),
    ('f7e29145-c57f-536b-af76-74960eb7763f', '글렌모렌지 더 라산타 12년', 'Glenmorangie 12 Year Old The Lasanta'),
    ('6fd482ec-7914-5e96-975e-746f3f055f9a', '글렌모렌지 14년 퀸타 루반', 'Glenmorangie 14 Year Old Quinta Ruban'),
    ('a82a5095-69c5-5a97-b15e-312b6f1a195d', '글렌모렌지 더 라산타 15년', 'Glenmorangie 15 Year Old The Lasanta'),
    ('ae2987fe-6ce8-5f86-95b7-4355c2c25670', '글렌터렛 트리플 우드', 'Glenturret Triple Wood'),
    ('610a769a-0048-54b1-8b31-21974c9e0ec7', '하이랜드 파크 12년', 'Highland Park 12 Year Old'),
    ('91da1a25-f273-59c9-8538-a2566894f2b0', '더 레이크스 노스텔지아', 'The Lakes Nostalgia'),
    ('6d31cc92-5981-5894-a9bc-ff1f2d89aff0', '라프로익 엘리먼츠 L2.0', 'Laphroaig Elements L2.0'),
    ('fbf382dc-15ed-573c-a727-9cd1a129b2e1', '로크리 플라윙 에디션 세컨드 크롭', 'Lochlea Ploughing Edition Second Crop'),
    ('c0cdd78c-96f5-548c-b527-329501197e73', '몰트락 스페셜 릴리즈 2022 더 루어 오브 더 블러드 문', 'Mortlach Special Release 2022 The Lure of the Blood Moon'),
    ('9c0ee267-1462-5936-8b1f-3557559cc87f', '스프링뱅크 10년 피노 캐스크', 'Springbank 10 Year Old Fino Cask'),
    ('07fc34f6-f5aa-5344-b2ef-a7ecac27725c', '스프링뱅크 13년 로컬 발리 캐스크 스트렝스', 'Springbank 13 Year Old Local Barley Cask Strength'),
    ('9f0f5b5f-5a15-580e-99c8-188ec7a28817', '스프링뱅크 10년 팔로 코르타도', 'Springbank 10 Year Old Palo Cortado'),
    ('bbc5395f-f160-5240-b62d-56745af9ff67', '탈리스커 스페셜 릴리즈 2023', 'Talisker Special Release 2023'),
    ('d0f4b69b-bbd7-52f3-93ab-69cc0697384d', '탈리스커 8년 스페셜 릴리즈 2018', 'Talisker 8 Year Old Special Release 2018'),
    ('23b04990-3036-5139-8026-158cb9634c9a', '탈리스커 14년 스페셜 릴리즈 2025', 'Talisker 14 Year Old Special Release 2025'),
    ('f2bd0c2a-d0a7-5ca0-9f56-3e64ae2f3037', '탈리스커 11년 스페셜 릴리즈 2022', 'Talisker 11 Year Old Special Release 2022'),
    ('f1c500a9-62d8-5f51-aa2b-a9714cac482c', '티니닉 8년 스페셜 릴리즈 2025', 'Teaninich 8 Year Old Special Release 2025'),
    ('dbb343ee-3c17-52f7-8b5f-f7a99de6c10f', '맥캘란 18년 다이아몬즈 아 포에버 55주년 릴리즈', 'Macallan 18 Year Old Diamonds Are Forever 55th Anniversary Release'),
    ('075f12bb-8436-59c0-95e0-f1280ac0f260', '툴리바딘 228 부르고뉴 캐스크 피니시', 'Tullibardine 228 Burgundy Cask Finish'),
    ('f0d4164f-aa2f-577b-9ebf-fede17195946', '툴리바딘 225 소테른 캐스크 피니시', 'Tullibardine 225 Sauternes Cask Finish')
  ) x(id, name_ko, name_en)) n on n.id::uuid in (m.keep, m.dropped);
update public.alcohol_items i set
  name_ko = n.name_ko,
  name_en = n.name_en,
  abv_percent = coalesce(n.abv, i.abv_percent, d.abv_percent),
  other_names = (select coalesce(array_agg(distinct x), '{}') from unnest(
      coalesce(i.other_names, '{}') || coalesce(d.other_names, '{}') || array[i.name_ko, i.name_en, d.name_ko, d.name_en]) x
    where x is not null and x <> '' and x <> n.name_ko and x <> n.name_en),
  country_code = coalesce(i.country_code, d.country_code),
  region_key = coalesce(i.region_key, d.region_key),
  vintage_year = coalesce(i.vintage_year, d.vintage_year),
  age_statement_years = coalesce(i.age_statement_years, d.age_statement_years),
  suggested_price_won = coalesce(i.suggested_price_won, d.suggested_price_won),
  suggested_price_year = coalesce(i.suggested_price_year, d.suggested_price_year),
  korea_sale_seen = i.korea_sale_seen or d.korea_sale_seen,
  updated_at = now()
from m_names n join public.alcohol_items d on d.id = n.dropped
where i.id = n.keep;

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
update public.alcohol_items x set wine_item_id = m.keep from m_pairs m where x.wine_item_id = m.dropped;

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
delete from public.alcohol_items i using m_pairs m where i.id = m.dropped;

