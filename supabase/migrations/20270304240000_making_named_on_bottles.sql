-- 병 이름에 제법이 뚜렷이 적혀 있는데 그 표시가 빠진 병 504개에 표시를 붙인다(이름만 근거, 웹 검색 없음).
-- 낱말은 뜻이 하나로 읽히는 것만 골랐다: 캐스크 스트렝스, 싱글 캐스크, 스몰 배치, 피티드·언피티드, 트리플 디스틸드,
-- 언칠필터드, 맥주 통, 사케 히이레·나마자케, 와인 오가닉·바이오다이나믹·내추럴, 메토도 클라시코·메토드 트라디시오넬,
-- 샤르마, 언필터드, 암포라·크베브리, 솔레라, 논빈티지. 피트 통·피트 피니시(피트 위스키를 담았던 통), 버번 배럴
-- 프루프(도수), 보리 와인 통(맥주), 제품 이름일 수 있는 부르고뉴 'Amphores'는 뺐다. 함께 붙을 수 없는 표시가
-- 이미 있는 병은 건너뛴다.
set local lock_timeout = '5s';

-- sake pasteurised: 23병 (히이레)
update public.alcohol_items as i
set production_process_keys = i.production_process_keys || array['pasteurised']::text[], updated_at = now()
from (values
  ('915c0d49-b425-53b4-b5c9-00c0e878a39d'::uuid),
  ('5668b90b-9611-57f5-9851-d2a54a0f0bfc'::uuid),
  ('67fdef63-f08f-52d1-9fc8-a241012a7171'::uuid),
  ('73581ba7-fbb3-5c3c-9257-c0087d7f582e'::uuid),
  ('6336dbca-5c0f-5424-a78e-54db46e41bc0'::uuid),
  ('14109291-fd1c-5fe6-a29d-4684ba71bff1'::uuid),
  ('f19af9dc-6c59-5fe5-bc9c-01e14f608757'::uuid),
  ('f25648f5-42ba-511e-8027-0887a177e6d2'::uuid),
  ('3b68dfe5-42cf-5820-9659-134010ddfdfb'::uuid),
  ('02817fe3-4122-501c-b2ed-56ef13300bf8'::uuid),
  ('8563bd91-bd33-5875-b52c-bf4a76a4362c'::uuid),
  ('42b8fbfe-83d5-588d-bce3-0a98bf67e15e'::uuid),
  ('36f363c1-7290-5242-9fb1-8a81cffa82f6'::uuid),
  ('2beeda3d-e60c-533a-acc6-b155a09156c7'::uuid),
  ('d3beee66-fc3c-5573-a4df-27d596f585e8'::uuid),
  ('f85362af-b6bb-5f4c-90c4-87189f2f06ae'::uuid),
  ('2573c80d-f8ff-5e13-b15a-510d6f31c10f'::uuid),
  ('aa2eb55d-5d05-59d4-9d93-5c6bed3fbd11'::uuid),
  ('7debd277-c6fa-536a-bf32-d7cd9d018ba6'::uuid),
  ('761d8122-4c1e-55c8-8274-e37b34342cde'::uuid),
  ('10593f48-212b-586e-ae91-b3648555d14a'::uuid),
  ('cce984d2-26dd-575d-98dc-dd6401b078aa'::uuid),
  ('e54d3e1b-0bf4-5f34-a555-a7bdb10a1391'::uuid)
) as v(id)
where i.id = v.id
  and not i.production_process_keys && array['pasteurised', 'unpasteurised']::text[];

-- sake unpasteurised: 1병 (namazake, 나마자케)
update public.alcohol_items as i
set production_process_keys = i.production_process_keys || array['unpasteurised']::text[], updated_at = now()
from (values
  ('8b342321-80b6-503d-8640-ce1c2b200493'::uuid)
) as v(id)
where i.id = v.id
  and not i.production_process_keys && array['unpasteurised', 'pasteurised']::text[];

-- whisky cask_strength: 22병 (cask strength, 캐스크 스트렝스)
update public.alcohol_items as i
set production_process_keys = i.production_process_keys || array['cask_strength']::text[], updated_at = now()
from (values
  ('187f2594-e3c1-5174-a235-d7c92d0fa1f9'::uuid),
  ('49d23d05-6d89-53f2-8e5b-35739c080923'::uuid),
  ('f741742f-1d05-5b3a-b8d7-dbd4320b4d30'::uuid),
  ('308b347d-6a96-578a-a50b-00230ba20346'::uuid),
  ('4b78da9c-6b8f-5a01-97cf-e3e273d0c605'::uuid),
  ('8bfc3173-a31c-59d1-9dd9-4d0c8bb9c7e7'::uuid),
  ('2ff32bea-f96a-5e3d-a797-60b22bf83911'::uuid),
  ('78c781d3-4268-54fa-95bb-28db9aadbea1'::uuid),
  ('4477f36d-8dfc-5ce3-80ba-753c67cb6261'::uuid),
  ('aee1777a-cbdb-5de7-a8e2-4e44294213fb'::uuid),
  ('8df97a45-542e-549d-ba58-e456bee534cd'::uuid),
  ('3e25a27f-3362-5d92-ab2b-2d63e891698b'::uuid),
  ('caad01ae-f32c-59b6-a278-75a4fa1bcf7f'::uuid),
  ('ee4455d9-e6a1-52e7-aa3b-48276de9eda7'::uuid),
  ('62c22a69-ee37-53d2-8f6b-67dfa0a99f9a'::uuid),
  ('df634128-1723-5f71-a4db-6c47ef46bdf6'::uuid),
  ('842d792f-c394-50c4-b919-07986886302b'::uuid),
  ('04f50ec7-7a05-58d0-a5de-2973f3ffdf7b'::uuid),
  ('2f03645d-2d72-5514-bc53-dd2252bd92d3'::uuid),
  ('ae532d0d-e21e-50f8-9a00-bb5d094e650c'::uuid),
  ('86ebd64e-d03c-5463-ad35-a90647767a87'::uuid),
  ('16c1b784-1c01-57cf-a882-f181b90f99e4'::uuid)
) as v(id)
where i.id = v.id
  and not i.production_process_keys && array['cask_strength']::text[];

-- whisky ex_beer_cask: 2병 (beer cask, stout cask, 스타우트 캐스크)
update public.alcohol_items as i
set production_process_keys = i.production_process_keys || array['ex_beer_cask']::text[], updated_at = now()
from (values
  ('35d89ebd-bc80-5aa1-bc03-1c804cbd8429'::uuid),
  ('55ae8d28-a65d-5e5a-b31a-18ebf536e2d9'::uuid)
) as v(id)
where i.id = v.id
  and not i.production_process_keys && array['ex_beer_cask']::text[];

-- whisky non_chill_filtered: 3병 (unchillfiltered, 언칠필터드)
update public.alcohol_items as i
set production_process_keys = i.production_process_keys || array['non_chill_filtered']::text[], updated_at = now()
from (values
  ('6808e5f8-f626-5aa8-b3ad-27afa2f3d14f'::uuid),
  ('2557993c-2510-5636-8b7f-49a4289028e6'::uuid),
  ('0ba0002c-5b97-5736-9f73-1f4e5e6c7a0b'::uuid)
) as v(id)
where i.id = v.id
  and not i.production_process_keys && array['non_chill_filtered', 'chill_filtration']::text[];

-- whisky peated_malt: 27병 (heavily peated, peated, 피티드, 헤빌리 피티드)
update public.alcohol_items as i
set production_process_keys = i.production_process_keys || array['peated_malt']::text[], updated_at = now()
from (values
  ('c839c92c-4b1c-59b0-b4ab-6adee6986292'::uuid),
  ('367e8b49-3e76-51ae-8221-fafa50615b74'::uuid),
  ('34b13a02-e4ef-5d29-a998-dc80bd76edaf'::uuid),
  ('bd8eaad8-fe5d-5ee6-ada6-cc3a5f18c55e'::uuid),
  ('985fe233-513f-5db1-896d-741cefeaa103'::uuid),
  ('7cac6244-9555-54cf-82d3-a33c119dffcc'::uuid),
  ('15b9d674-7457-52ce-abc8-866964daf980'::uuid),
  ('f1296399-e1d1-5c9e-baea-c5e7e373413d'::uuid),
  ('a897462c-27db-5692-bd6c-921efbd52d5a'::uuid),
  ('637ed464-96d8-55df-8ae4-d295358f7b0d'::uuid),
  ('78fcc07c-faa5-5f43-adee-f052688514bc'::uuid),
  ('4924ae1f-eeaa-592e-96bb-9f124033a3b7'::uuid),
  ('1edc7c25-fc1a-58a5-9d23-3d164fddb5ba'::uuid),
  ('10877011-5529-5973-94e9-e4b62254e1b5'::uuid),
  ('55548ae5-8406-5c4d-ae6a-0566a087bccd'::uuid),
  ('6aa6e302-d7cd-551b-93b7-1fec1f92e687'::uuid),
  ('635f9113-9cf7-5ea5-a3e6-dde174e7abbd'::uuid),
  ('a693929b-5726-503d-b795-9f603d6ad624'::uuid),
  ('8fba6959-f68a-5c57-88e2-fdae2785c15b'::uuid),
  ('9c527fbc-9fd9-578f-8a30-b99c1045beec'::uuid),
  ('272c9158-1be1-5499-a6b3-b4cd0ecab889'::uuid),
  ('caf69721-e09b-55bd-b632-12a0687f1dbc'::uuid),
  ('15889ae2-c3e0-5f46-9c75-978ccd39db18'::uuid),
  ('48227fba-2271-5bfa-9b54-0b8abecf8eff'::uuid),
  ('3dacd1fc-766d-58cc-827f-637ba19029d7'::uuid),
  ('c2f72db8-67ca-5082-9732-c3822e2561b9'::uuid),
  ('2e0fd2e7-8c80-5106-8ee1-3b2e8e03c28b'::uuid)
) as v(id)
where i.id = v.id
  and not i.production_process_keys && array['peated_malt', 'unpeated_malt']::text[];

-- whisky single_cask_maturation: 6병 (single barrel, single cask, 싱글 캐스크, 싱글배럴)
update public.alcohol_items as i
set production_process_keys = i.production_process_keys || array['single_cask_maturation']::text[], updated_at = now()
from (values
  ('8ef32c4e-5651-50cc-aff6-45a8f0253f35'::uuid),
  ('479a29d3-6669-550f-876d-ddceb88a482a'::uuid),
  ('e56f3be3-1561-57ef-bfad-9139e6171a90'::uuid),
  ('096c528e-66c4-563f-b65a-ddf3a0f00789'::uuid),
  ('9665300c-ea52-59ce-94ca-376de7773cc5'::uuid),
  ('ee4455d9-e6a1-52e7-aa3b-48276de9eda7'::uuid)
) as v(id)
where i.id = v.id
  and not i.production_process_keys && array['single_cask_maturation']::text[];

-- whisky small_batch: 13병 (small batch, 스몰 배치, 스몰배치)
update public.alcohol_items as i
set production_process_keys = i.production_process_keys || array['small_batch']::text[], updated_at = now()
from (values
  ('b9c103d8-0696-5af7-bc3e-b0f371f2fffb'::uuid),
  ('664ef8a7-eb83-54f3-84dc-dbfe6a7f6271'::uuid),
  ('969bdd87-4c94-59ec-9829-2d6ef86ec7e9'::uuid),
  ('c76452f5-51e7-5f99-9bd6-dd8d04b5588c'::uuid),
  ('bc12a895-f10d-5a32-8325-0133468f2835'::uuid),
  ('427d5317-9bfc-501b-b5d2-256c4d3fcfe4'::uuid),
  ('a29eb51f-00f1-5aac-8ff1-a350bfcedfc7'::uuid),
  ('8ad3e4ab-ffab-58ce-898d-4d1d0945cb1b'::uuid),
  ('38a244b5-d3b6-596f-89e3-c5e7f51c83a5'::uuid),
  ('e1002673-10e6-5ba6-bf8f-cc8681938cb7'::uuid),
  ('126bb45e-82c9-525d-9bae-8737e537fea2'::uuid),
  ('b7591577-a366-52ce-8fa1-c30993beab6f'::uuid),
  ('64a2dc5e-7bb8-5319-a96c-fa5958837afa'::uuid)
) as v(id)
where i.id = v.id
  and not i.production_process_keys && array['small_batch']::text[];

-- whisky triple_distillation: 6병 (triple distilled, 트리플 디스틸드)
update public.alcohol_items as i
set production_process_keys = i.production_process_keys || array['triple_distillation']::text[], updated_at = now()
from (values
  ('05cb114f-7644-52c4-b17d-86db0f7d3246'::uuid),
  ('d78cc5c0-6fec-5e2d-ad55-775c25f830ca'::uuid),
  ('cf8b9510-1df3-5040-8cf0-2db1f00e89d4'::uuid),
  ('d8dca75d-6afa-5793-b320-bd7a28c13953'::uuid),
  ('66462b18-007a-5408-9022-dfec8df096a1'::uuid),
  ('6a7e79aa-a4d5-50a8-ae00-4b621bf1bbed'::uuid)
) as v(id)
where i.id = v.id
  and not i.production_process_keys && array['triple_distillation']::text[];

-- whisky unpeated_malt: 8병 (non peated, unpeated, 논 피티드, 언피티드)
update public.alcohol_items as i
set production_process_keys = i.production_process_keys || array['unpeated_malt']::text[], updated_at = now()
from (values
  ('0a08886f-88f3-5a4d-9228-a2864cc56a8d'::uuid),
  ('5a21b645-018c-588f-8642-71edd19e695a'::uuid),
  ('a1084a4d-5ac5-55cd-a12e-8bd7e5fd8ecf'::uuid),
  ('9ec8e8d8-7b2e-5dfe-905a-834523b2b89a'::uuid),
  ('d0e32da3-6014-4b65-ba39-14ffcadb1f79'::uuid),
  ('52e037c2-33b4-5719-a483-b9a033d645af'::uuid),
  ('b5010747-0fd8-53c0-a712-d5ed190430af'::uuid),
  ('6ad323f1-eb11-565d-bb8d-778560179cdf'::uuid)
) as v(id)
where i.id = v.id
  and not i.production_process_keys && array['unpeated_malt', 'peated_malt']::text[];

-- wine amphora_vessel: 30병 (amphora, anfora, qvevri, 암포라, 크베브리)
update public.alcohol_items as i
set production_process_keys = i.production_process_keys || array['amphora_vessel']::text[], updated_at = now()
from (values
  ('e84fde17-1f4a-5bc1-b977-87d1dcbba729'::uuid),
  ('9144fd95-9b8c-5a69-a924-49eb41e79145'::uuid),
  ('6aadee31-49bb-5c3f-be96-73668a7722db'::uuid),
  ('57d11d2b-e4ce-526a-a3f2-8f15173dbb29'::uuid),
  ('678cf5a2-8be5-50de-808f-7b5892600559'::uuid),
  ('ecd7df3a-6f43-5546-9b7b-6a05d2d99946'::uuid),
  ('091bf83f-2512-5602-aee5-ccf447f77034'::uuid),
  ('7dafc5eb-86d8-5f6d-a69d-5014ba63ffde'::uuid),
  ('2849f9d5-76e6-55d0-92c2-78fbd9d4ab46'::uuid),
  ('544b0e6a-39e4-5358-901f-fdf1448d19ca'::uuid),
  ('bfc57e18-afac-5e63-bc35-d20fdc8d6592'::uuid),
  ('1a085e4d-29f5-5c03-8eda-f8371e121c03'::uuid),
  ('ef00c29f-ce5b-508d-9016-12c9c60c5fc0'::uuid),
  ('4643fd46-2ae0-56bf-9281-19f2dcea42dd'::uuid),
  ('e921ebe4-23fa-58f6-a338-783eccfba5b1'::uuid),
  ('34370426-f67b-5ef9-ba80-4db901e8f86a'::uuid),
  ('58372bca-b94d-5c87-b577-f8b10875bf79'::uuid),
  ('b7a6cdfa-7a7f-57e1-a273-1195e9062e10'::uuid),
  ('04fc9136-0974-58fb-a560-5f48081d8ac4'::uuid),
  ('f7d3df24-0c53-5412-ab99-47b99ec62428'::uuid),
  ('d9a306cc-79e5-5096-814a-1fc636ecf9eb'::uuid),
  ('f3f71561-f535-57ab-b1a0-a1f4df4c2c06'::uuid),
  ('bac7e454-ef53-56a7-b075-e3e9d03d919d'::uuid),
  ('9e8f315a-ebf0-5079-89cf-5dc41610940a'::uuid),
  ('2f726ccc-033a-5406-985f-f304c9ef2754'::uuid),
  ('68adca57-053a-54d2-8e44-4217310df8b6'::uuid),
  ('0ad35560-e8aa-5b38-8ec7-de33faf0fbca'::uuid),
  ('a3651b24-e043-5595-8896-327b76c46e11'::uuid),
  ('d724d743-5482-5ce8-beff-89229831a4bf'::uuid),
  ('8c2dd368-18f1-5e42-93a0-17b9d3dee640'::uuid)
) as v(id)
where i.id = v.id
  and not i.production_process_keys && array['amphora_vessel']::text[];

-- wine biodynamic_certified: 2병 (biodynamic, demeter, 바이오다이나믹)
update public.alcohol_items as i
set production_process_keys = i.production_process_keys || array['biodynamic_certified']::text[], updated_at = now()
from (values
  ('d01d8558-2b68-5c4e-9c76-ec95e1be207e'::uuid),
  ('8d5ee7a4-13c8-5563-b8d1-eb527b717fd9'::uuid)
) as v(id)
where i.id = v.id
  and not i.production_process_keys && array['biodynamic_certified']::text[];

-- wine bottle_secondary_fermentation: 23병 (methode traditionnelle, metodo classico, méthode champenoise, méthode traditionnelle)
update public.alcohol_items as i
set production_process_keys = i.production_process_keys || array['bottle_secondary_fermentation']::text[], updated_at = now()
from (values
  ('cc12d5ab-e02e-5db3-a1e3-60106b74735a'::uuid),
  ('61e78d01-94fe-5dbe-a8a3-521b74eeb17a'::uuid),
  ('537dbe25-3c7e-54e6-ac50-be6fd4a83520'::uuid),
  ('01cb98d9-f9df-5854-99d1-cfa6e2fa4612'::uuid),
  ('3b0ed6ef-e606-5111-a015-98fcdb70633f'::uuid),
  ('90d84810-263e-51e7-8c26-258a9e81059f'::uuid),
  ('7576d339-a195-52fd-9d49-1bd0663de321'::uuid),
  ('1a3560de-e934-5d38-bb0d-90ca70dcb0a5'::uuid),
  ('bad7f90e-f7ba-5afa-a2df-ec3f38de08d9'::uuid),
  ('a44b38b3-3b07-5e14-9430-c62b6a5fe17c'::uuid),
  ('df887e5e-3214-5b41-a956-af085a1472f9'::uuid),
  ('a938ddbe-0702-5c58-9a43-76661433c5ab'::uuid),
  ('0211e57e-6a0b-51e2-bd7d-2bfb6c2c9ac6'::uuid),
  ('ceef572d-269f-5f70-b0c5-bab59c366328'::uuid),
  ('fdbf29aa-cf0d-5c0c-be0a-d383af96d40d'::uuid),
  ('6a66d3e4-5e73-50dc-81d1-675737f105a8'::uuid),
  ('2e0c151e-340e-5158-9da0-b91c73f088ec'::uuid),
  ('e4f2c42a-d698-5043-b7cf-4b09f979ffb5'::uuid),
  ('9d9b3358-c1f3-50cd-926d-218954cfca5f'::uuid),
  ('5c2972db-f015-5c0b-99e7-eb3ecb351996'::uuid),
  ('9da66bd2-297a-584f-aebd-ee5747b8a36b'::uuid),
  ('76573ca3-7226-51e7-a652-c178176e6040'::uuid),
  ('e639fcd3-f865-54c2-9038-c8e65de183b2'::uuid)
) as v(id)
where i.id = v.id
  and not i.production_process_keys && array['bottle_secondary_fermentation']::text[];

-- wine multi_vintage_blend: 1병 (non vintage, 논 빈티지)
update public.alcohol_items as i
set production_process_keys = i.production_process_keys || array['multi_vintage_blend']::text[], updated_at = now()
from (values
  ('791cd882-1b30-5379-baec-a87d1846b371'::uuid)
) as v(id)
where i.id = v.id
  and not i.production_process_keys && array['multi_vintage_blend']::text[];

-- wine natural_wine_claim: 3병 (natural wine, vin nature, 내추럴 와인)
update public.alcohol_items as i
set production_process_keys = i.production_process_keys || array['natural_wine_claim']::text[], updated_at = now()
from (values
  ('70f883ce-c0d0-5d50-a1c7-7aea915e0832'::uuid),
  ('ec3b4c1a-c343-58ce-a1f1-863adae56ab4'::uuid),
  ('091f6059-55c2-57bd-8080-40cb9dc172ff'::uuid)
) as v(id)
where i.id = v.id
  and not i.production_process_keys && array['natural_wine_claim']::text[];

-- wine organic_certified: 271병 (organic, 오가닉, 유기농)
update public.alcohol_items as i
set production_process_keys = i.production_process_keys || array['organic_certified']::text[], updated_at = now()
from (values
  ('e2aa8c8c-3e04-57c8-8ed5-0e8c9ad8d238'::uuid),
  ('d8a57278-abd3-57c1-9f6f-b2c2d756a63e'::uuid),
  ('96882bd9-3719-541b-b309-f21601592e10'::uuid),
  ('2904c495-5245-58ca-bc7c-3be93023aa66'::uuid),
  ('6495524c-fc32-53ac-a4aa-76d1af7f05cd'::uuid),
  ('a1ffb33f-36b4-54ce-98af-43076a17ad8a'::uuid),
  ('ac85e2f8-7b0f-52a6-bacf-e751158dbaf9'::uuid),
  ('f73f9878-894f-5e6b-96e3-1c4ecf44f5db'::uuid),
  ('a256cf5e-594d-5ba6-a5de-224232e35c14'::uuid),
  ('f02cdb8a-cfc8-5f39-994b-481d9c03f10f'::uuid),
  ('daa9f0c9-74fa-5bdf-b6a7-51448eb07cbb'::uuid),
  ('0b876ba1-2179-5cac-bd8b-98e4013d9445'::uuid),
  ('d59ffd82-d1a6-517b-bbc1-88273ebeae30'::uuid),
  ('0de80b71-2adb-5d03-8315-b1c43439950e'::uuid),
  ('169e4817-02d0-5f9e-8653-9aadf7f9c613'::uuid),
  ('1e622112-a975-5c59-926d-bae187642c2a'::uuid),
  ('388d0dbc-8068-5ed0-a011-9ce21b806865'::uuid),
  ('abf841da-e833-5cce-a2b8-c07b8a9001f8'::uuid),
  ('e1faaf67-26a8-56db-be8e-a0ea3ee67233'::uuid),
  ('3b05df7d-4383-5ca9-a5e6-50351c0adac4'::uuid),
  ('4fae2687-ba8a-5ef4-b614-c6049f760bd1'::uuid),
  ('76bbeb33-dec5-54f2-a0f9-b480ed6c3c3e'::uuid),
  ('da42994b-a0d6-5c2f-b184-4a02f84f1e40'::uuid),
  ('8923d2df-25ff-5c83-8cb9-680fc95dd6b6'::uuid),
  ('05412a26-f3f6-5606-9000-1bacbc3a0658'::uuid),
  ('ec80377a-04c6-5b27-ad4a-1d6ef74937d0'::uuid),
  ('8d5ee7a4-13c8-5563-b8d1-eb527b717fd9'::uuid),
  ('f917202e-a9cc-5726-8739-d6b90efd5e28'::uuid),
  ('669f97db-b0ee-50ef-a973-234a22e470d4'::uuid),
  ('a1e8f46e-833e-56fa-b988-8454e8b37a4a'::uuid),
  ('a7d5f757-f1ec-5bd8-b402-336ab816746a'::uuid),
  ('5560ac6c-a552-5482-a3d3-9601932b0e96'::uuid),
  ('31beda81-1f73-501c-8e8c-a6abcf55e5ae'::uuid),
  ('7b03797d-eea3-5b3c-9e81-f2012bf5207c'::uuid),
  ('dbaa3ffc-b869-5b9a-b783-11ec702ee49a'::uuid),
  ('99b11e0a-ddba-57be-8752-3f3b55764023'::uuid),
  ('4bdc5279-c545-5dd8-b823-af0583496e10'::uuid),
  ('e394080b-efc7-55e7-a68c-a027f30e8e30'::uuid),
  ('8f12f14d-e9b6-571c-a8bc-939008a462f2'::uuid),
  ('0efb4a71-2786-571f-ba75-955c1fec1418'::uuid),
  ('6904ac19-0fc3-545f-89de-c894183a8e16'::uuid),
  ('20deb303-ff5d-56e5-8280-328c91d1296d'::uuid),
  ('25692720-4991-5075-ab75-dcb96218e8a1'::uuid),
  ('416a701a-9731-5225-891c-fd84d242bddf'::uuid),
  ('0d8e13fe-cd6e-5b63-99b5-67055ce9a630'::uuid),
  ('f2669d5b-20b8-5806-aeac-8e179061e124'::uuid),
  ('ff480747-5d95-5965-804e-02ce660c2934'::uuid),
  ('e72672ef-bad8-5f0d-bc8f-4b79bba5556c'::uuid),
  ('779044e6-2b16-501b-b102-085006c88f77'::uuid),
  ('271c53e3-70fb-594e-bd42-5c89bfb69a31'::uuid),
  ('61504c57-5213-589f-9aad-b7bb653fac3a'::uuid),
  ('df824f59-a49c-50ee-adf8-d960ba573d2a'::uuid),
  ('76c5dc1f-2539-5162-9198-dd10c0b8c2c1'::uuid),
  ('75aa7434-3165-51db-acba-c348db0aebe8'::uuid),
  ('a108a4f4-85b9-5aca-98ea-a4867fc1b404'::uuid),
  ('941d440c-d269-553f-96f6-dbb33662ec42'::uuid),
  ('4c258e49-36b7-513d-8a32-1c72e58238b4'::uuid),
  ('8f9c74fe-4500-5e4e-9410-36435fe35ea4'::uuid),
  ('5107d9a7-b8d1-5bfd-872f-440df033002a'::uuid),
  ('a6a2794d-04fc-5165-ad40-a247a06c88c0'::uuid),
  ('b6f9c472-5e90-541a-a685-d2f6d7f2ca20'::uuid),
  ('cccfc72d-6314-5c4a-b57d-9fc92a4456ee'::uuid),
  ('dad3e12e-9370-5b0a-8ea2-668b621d2bbc'::uuid),
  ('3370c61f-3cbe-536f-97cb-8709016c5c2e'::uuid),
  ('b125b4a4-0c98-5107-b77e-7f0e5bb11d48'::uuid),
  ('13438d3a-67ce-5ba0-b61f-b26f152ff100'::uuid),
  ('0b551bc7-06a7-5c8c-9a72-00dbb5364860'::uuid),
  ('4d6658b6-d9e3-5637-bf7b-08d0a6128c8b'::uuid),
  ('215d2ed9-d4b3-5989-abed-7a898eaa1e96'::uuid),
  ('63e17571-9104-5168-8303-71c67b90401c'::uuid),
  ('74fd8a66-0d63-5932-b3cd-3964299caee9'::uuid),
  ('b6d04484-a0bc-5b4e-8fae-cdfe6ee7436f'::uuid),
  ('4bbd1ad1-28b0-5ede-80af-029fbbcd8893'::uuid),
  ('95811958-7585-515e-a939-5ec7eb6a1df5'::uuid),
  ('5a1be8bc-b64b-5252-9a9a-1ec93793075a'::uuid),
  ('0ea72be2-9530-537d-86fd-1a4ef88ad4ca'::uuid),
  ('df3bbe4e-7791-527c-9992-7fc33613256d'::uuid),
  ('ab97aca0-c4c7-59e4-a223-dbf5e7bce1f0'::uuid),
  ('5b8e4611-bbaf-5c46-994b-b751a0b21d29'::uuid),
  ('69e05c47-552d-502f-a5d6-d24de95fd65d'::uuid),
  ('9c6b3b96-4b12-5e05-bb4f-de406de7edd4'::uuid),
  ('a85020d7-0ef1-5176-875f-55f66ebd5820'::uuid),
  ('9ea5718f-d17d-5d17-b285-2e8422aaed46'::uuid),
  ('716651db-7127-56a1-ae59-4955cd6c0c95'::uuid),
  ('22923856-dbdb-59ec-a8f9-87a3b9f606d9'::uuid),
  ('18e8b431-0f5b-5a28-9000-ab68a38fc6c9'::uuid),
  ('d48b1321-2d01-5014-b2b2-10833f70b3be'::uuid),
  ('8421b20b-5934-5b47-a485-1b360fcbe867'::uuid),
  ('e42f0cd2-61af-5dd1-bac2-a60b1f332e09'::uuid),
  ('67201a14-0f7d-5f91-894f-78b2dee65456'::uuid),
  ('3de0f6fe-2157-5ae4-b19d-a9321f10db6c'::uuid),
  ('5363994c-f0f9-5b5c-8d83-25d729c55070'::uuid),
  ('517d2950-f728-5b39-a358-a8157f683b05'::uuid),
  ('55631208-9153-5301-af84-9d7315330846'::uuid),
  ('2f36970c-f76a-5806-b9b7-be565c683ea5'::uuid),
  ('122615a7-3d16-50e7-9c79-91632fdd3869'::uuid),
  ('272fce19-3962-57f0-8b66-b328537f25de'::uuid),
  ('0f6e358b-65d6-57e5-bef9-433d77dff603'::uuid),
  ('28795387-b008-5b01-95b8-d6a2af1b31e6'::uuid),
  ('243d0b69-163b-52ec-b869-89ef10f9de22'::uuid),
  ('25c0122e-2e60-5c59-9ce8-70c8e58dabbf'::uuid),
  ('c6e91ca5-58b4-55f9-aa36-c951ee131777'::uuid),
  ('2fb0ef24-5c76-5461-942f-5e0a8d2393ca'::uuid),
  ('804444dd-e82e-5d5b-86cd-0a4cbb6239a8'::uuid),
  ('99dabbb9-8e5b-5a1f-98ad-13ccb05e43de'::uuid),
  ('d131ebab-d3ac-565c-9f1f-cecb4e43f54b'::uuid),
  ('b6c8a8f5-82a0-544b-9f59-09d47a985d4c'::uuid),
  ('5eacb79a-bbdc-552b-bc69-74c6c015277e'::uuid),
  ('72d6ab42-c33a-53ff-bbc2-5a4deca27691'::uuid),
  ('1e9f4fd3-3c5e-50d7-848b-f17675cde36d'::uuid),
  ('52e54e7b-43c8-542b-8abb-4323b95dea3f'::uuid),
  ('f727508b-bf94-5a66-9bda-da827627614c'::uuid),
  ('ffac1944-87d8-593d-a72a-c67069842f11'::uuid),
  ('b71decf2-41aa-50fe-9dcb-215b1e1ac869'::uuid),
  ('a5d6ad45-69be-5c50-a044-621516f97cdb'::uuid),
  ('0560b5eb-9b45-5cb0-8813-40a6a9919a31'::uuid),
  ('8717eb94-f0e7-523e-8200-4477bd5d6603'::uuid),
  ('a6197977-d7b1-5219-8bad-13acf1792498'::uuid),
  ('90407861-1808-5360-9e2a-32c04260ae05'::uuid),
  ('7a84dc19-d8e3-5cfa-9766-5fcf16ef8bbe'::uuid),
  ('46c42c87-65c8-59f0-b51c-efafa1de97ce'::uuid),
  ('89e637f1-8d27-5561-afe8-fed0a1fd04cc'::uuid),
  ('09164e3d-47b1-5587-ba00-a9b68ed132cf'::uuid),
  ('da15bf5c-acfb-5811-bf6c-27dbe94a9159'::uuid),
  ('d8ba02bf-80b4-5134-af8e-aa840dfdd863'::uuid),
  ('2a26823e-9d3f-5b3d-945e-4ec071bdf8ae'::uuid),
  ('25e64d83-7435-5630-8ffe-594bdaa68a0d'::uuid),
  ('ea3018ed-9086-5df2-9aff-463bcff5e56a'::uuid),
  ('406ba15e-3a0d-54d5-be02-63a890f84007'::uuid),
  ('e0bb921c-46ac-5e64-913a-c3c71923a73c'::uuid),
  ('b7202aa6-c5ec-5ae5-8efa-6fe95b13f4f4'::uuid),
  ('4d73bcaa-c05c-5926-ac18-878649d82b95'::uuid),
  ('cdc464ad-be5d-58f3-b5c0-a67c92208835'::uuid),
  ('6f173da6-51d5-57c3-a396-c86339120054'::uuid),
  ('f55e5951-3b3e-5d97-80c5-7ff7cf26b3ff'::uuid),
  ('55f7f10d-b2e7-5bf6-a1ea-a3f439c82275'::uuid),
  ('3623bfd6-3473-59aa-91ff-d2300e9cc67b'::uuid),
  ('a9a80a12-0678-58f0-a5d2-68ead5b3437b'::uuid),
  ('c617547d-36eb-5f69-9ff9-9249fff7897c'::uuid),
  ('6549b08c-83c9-5adf-ac1b-84938f8e6cb5'::uuid),
  ('90f8935c-93ff-5d84-aa80-bb83813ca5bb'::uuid),
  ('570df358-dfa2-59f7-b9e0-74b7278eb40c'::uuid),
  ('06578d93-52c6-5084-86a0-69c2284cc3ab'::uuid),
  ('c4d4a419-d560-594b-99a9-460fd1efbc3b'::uuid),
  ('30daf14c-a082-5085-82e0-054d661d2651'::uuid),
  ('5fcc6090-fa46-51dd-b82b-ef1a786926d7'::uuid),
  ('bf73792f-c1b1-5070-8fb5-39052954d8d0'::uuid),
  ('8d701915-95bc-51a8-8798-63a703743953'::uuid),
  ('1efa685d-bf83-539f-a394-5035d50050f6'::uuid),
  ('9ea79101-7a7d-5e40-917b-69b5c397119c'::uuid),
  ('65476589-c39d-5a8c-8f3f-095e379bad95'::uuid),
  ('3634c740-79ba-51d4-aaac-6451b5e48564'::uuid),
  ('c7117db7-b7f1-5672-ab40-7235199f9bfd'::uuid),
  ('007e31f7-9960-54a8-bdb7-07559e7a147c'::uuid),
  ('438e9c82-eb65-55c2-aab6-fa5610bf3f27'::uuid),
  ('2ff12312-d6ee-504d-9665-b54f4f61e8a1'::uuid),
  ('a9155852-9db0-5ef4-a619-0cf567f1ed95'::uuid),
  ('da155897-8fc6-52f5-8a8c-1342a21d0bf4'::uuid),
  ('01c958cc-a468-5401-97c7-6408fd57425d'::uuid),
  ('188602f4-7a81-53c5-a1bb-3e84ab78012e'::uuid),
  ('181c1f71-c116-5b07-abe9-0b63126a9b6b'::uuid),
  ('61be663b-985f-588d-9fca-b262196d3350'::uuid),
  ('ab82e344-1cf5-5877-b363-bc24152f2493'::uuid),
  ('9c1163bd-ca6b-52d7-af48-fb9837f9b71b'::uuid),
  ('bc17ffc4-9f74-5795-a9ca-052683f6fd19'::uuid),
  ('2aad46e4-fcfa-5dae-abb9-f7db8fe32431'::uuid),
  ('5460a233-3156-5e9d-95c8-855cf9f00910'::uuid),
  ('70e74004-fd4d-5bdc-abf0-a99ca364f82a'::uuid),
  ('b55c487f-d81d-5e8b-8bcb-dcd1e49ebedb'::uuid),
  ('2971aade-41bb-5ef4-beb9-df3ffc480b92'::uuid),
  ('a43bd3c8-9748-5b6b-b6c2-0e905c3f014a'::uuid),
  ('15f9a22a-2f2b-50d9-b792-2baa75de946a'::uuid),
  ('4fda9e83-f769-56a5-98ad-174aa3eecfb9'::uuid),
  ('a9b39f33-5d97-541b-bd3f-be683d1381d0'::uuid),
  ('a340db11-2fd5-5bbf-a948-dbdfe7ce3110'::uuid),
  ('33184c84-ff84-5402-a137-82c6a78935bc'::uuid),
  ('84b3dfdd-f9d8-51aa-b707-19da6ebd4462'::uuid),
  ('0cd86cb2-6016-5635-b56a-8aaafa4132ac'::uuid),
  ('10441daa-3894-5a4d-a04d-23d093c75610'::uuid),
  ('ce4310ce-e3a7-58be-ae01-2885d10ba588'::uuid),
  ('ab422404-19b8-5f5b-898f-30e3373cf741'::uuid),
  ('9046febd-d089-5200-86f7-7b1a8c2616b6'::uuid),
  ('f5cacf15-a59d-5253-8d4d-5b2ece24922a'::uuid),
  ('4d19c563-1390-5112-8c45-ec5b2f2906b8'::uuid),
  ('9a822d73-c761-5138-ae43-4d8e0e0863fe'::uuid),
  ('215eab84-fa6b-5f0f-b430-5e9da9477283'::uuid),
  ('04bdf4fe-ee76-5ea3-af80-720c687b2cf8'::uuid),
  ('b8a5337a-25e4-52c8-bf8d-b0218661df60'::uuid),
  ('37c2a7ef-6206-54c8-9c23-a7beaede1b8a'::uuid),
  ('0070bfcf-0d20-5da7-b348-51c071cd0777'::uuid),
  ('d3992a06-7597-5b1a-bfb4-e562c0588627'::uuid),
  ('ac51279d-8917-5d72-8b17-898393665a64'::uuid),
  ('1f9c9e49-3db4-50ba-b6ce-0fde68b31450'::uuid),
  ('e55bbe26-b5fc-5696-be05-bb3582e559cb'::uuid),
  ('bd280d50-ee92-5e62-a992-c0b86499cdd2'::uuid),
  ('99abe7db-38b2-5231-8cce-b416dec7482f'::uuid),
  ('aa59c328-7c31-57e2-8a01-b62e473cbb11'::uuid),
  ('68b46cb3-900d-5814-b65f-477a1fb8a040'::uuid),
  ('460cd6ba-3cba-569a-aa25-4a9f2c0c84d7'::uuid),
  ('7bbc4f10-a074-559d-bb05-63aaf6c82585'::uuid),
  ('4c800152-afce-5d26-8b01-519cda64e90e'::uuid),
  ('0e3c4a9d-5fbd-5f56-93f6-79dc78f88a60'::uuid),
  ('ff2ab91f-08bc-501d-bb1c-4fd795b07dee'::uuid),
  ('848b9e64-4a7c-5558-b695-1025ac10f073'::uuid),
  ('40fdd563-4268-5ddd-b437-2bb75544f4c7'::uuid),
  ('c9f334a8-faff-5121-ad87-f75f855c4a14'::uuid),
  ('488c0e29-5756-5903-aec7-4111e3dbb95c'::uuid),
  ('0cf5d1a8-e65b-56b4-b809-8f9990c53487'::uuid),
  ('e85c80ca-a69b-5034-bc57-bba266af363b'::uuid),
  ('463544dd-f10e-5d29-8e0e-5b564bba5fec'::uuid),
  ('6e287a83-0774-5d0f-91d1-ab303d1820da'::uuid),
  ('3e10bdf8-5d0c-5723-b630-954d4809c1e1'::uuid),
  ('4c04cc61-7899-5ed8-8b94-a4f00a18fd37'::uuid),
  ('e7a9500d-41be-5101-886f-3c33341e0d5c'::uuid),
  ('4c099c96-d23f-5c75-ba07-bd8d8e790aff'::uuid),
  ('ef4b8922-b0cc-522a-a267-53f4621c4e4f'::uuid),
  ('013c0d2e-ce85-5a59-b558-3b3bf795ce44'::uuid),
  ('f2ef010d-bec3-5b03-8fe4-ad52fef58a2e'::uuid),
  ('5a4f41b1-7799-590c-ab6a-f24e85493a07'::uuid),
  ('4d031603-6289-5abd-92b6-109a32aadc18'::uuid),
  ('88fc7b50-bdeb-5798-86ab-495b6d31e5de'::uuid),
  ('d373f413-e35f-5863-9e70-a0ae3dff018f'::uuid),
  ('b0a3326e-fdc6-56a2-9630-59cf7da849fe'::uuid),
  ('9875bc98-3ced-5d3d-be26-6d391e6ad3f6'::uuid),
  ('d0cbe19c-e9c4-5c36-ae2f-25ad483eda5d'::uuid),
  ('d2104ce0-bd76-5491-b570-d164ed3a085c'::uuid),
  ('a13a93bb-b5d6-51d3-8b99-fdfabe362c7a'::uuid),
  ('7a63903c-fa16-5e5b-81fb-f2fb39dc61f5'::uuid),
  ('32e7c8a6-788c-5e82-b624-c7075553bf04'::uuid),
  ('7d35c9c7-81cc-5c04-ad56-32bfbc90a403'::uuid),
  ('15ab6fe0-fc9c-52e2-bfba-0c5b53bbc558'::uuid),
  ('d85525e2-ecbf-5f61-a49a-afcdd1ccda00'::uuid),
  ('fbd4afc9-9a3e-5fff-ad92-6de0c93babae'::uuid),
  ('735199c4-f7fa-5eb0-b60d-3759e36da205'::uuid),
  ('d252accc-b13e-5d77-9df9-1b689e0eb2b4'::uuid),
  ('0984dca9-0ebe-54e5-97d7-e4a97f1dcc34'::uuid),
  ('b7331296-46c1-5336-97fe-000522cf4719'::uuid),
  ('855d193c-5c74-5f2c-bc13-1b527277bd74'::uuid),
  ('661cf011-86af-5ff9-83c7-41344b23ba8d'::uuid),
  ('69cff4d3-443a-523c-9e18-39b13ff37be0'::uuid),
  ('270fff94-b471-5bf4-8222-9edfa51cc3be'::uuid),
  ('94f49c91-32c8-5295-98de-7b2ce9151b21'::uuid),
  ('3f2011be-a5c4-53ba-ba99-4a5d50fa550e'::uuid),
  ('cb20520a-2386-5a08-8519-6f2456301702'::uuid),
  ('00b87026-1c4a-5f32-a460-bf61ef6a4028'::uuid),
  ('67aed783-4395-51a9-964d-37d51a1d740b'::uuid),
  ('3bfddd12-1cd6-5ea3-97bd-4bad73597ba7'::uuid),
  ('7886df43-d7d3-5184-b696-79e97bbe4978'::uuid),
  ('6d805e2b-2838-5b70-9f71-1a609e400f26'::uuid),
  ('adaf8ed3-9bc2-58b2-9178-2b641729fa3e'::uuid),
  ('da8cc1a3-bf1a-53e4-b590-c79b579de4b9'::uuid),
  ('ce7391d8-7ccb-5061-b77a-6aafa5e858fe'::uuid),
  ('a8f32e33-65f5-5e0b-9877-25e26639c01a'::uuid),
  ('ce37f70d-8187-51e2-b31b-aea8eb94f12d'::uuid),
  ('30514fa2-690e-5114-90fa-97765ed81aa7'::uuid),
  ('cffc6782-d198-5cbb-b59a-67beb0c0d901'::uuid),
  ('55637cde-ccd6-5faf-8caa-49bf21b02831'::uuid),
  ('ba2c86b7-d6b8-5aa4-9316-d0c921fb244e'::uuid),
  ('374ab658-4d95-57c6-913a-c615689baa1e'::uuid),
  ('fb38cdd3-89c7-51d7-bd1c-ff0bf3626edd'::uuid),
  ('6efa9eac-d02a-592f-99ac-80ff59956d94'::uuid),
  ('0ebd393e-f113-5d7b-bfd2-6a676ba7848f'::uuid),
  ('6a826c65-0d5d-5f3f-ad25-510645e7c5fb'::uuid),
  ('08025028-83c1-580b-b07c-fdcd05469639'::uuid),
  ('5284f935-f45b-57a9-a8e4-2ce575c86180'::uuid),
  ('54478a41-b05c-5a22-b079-fe9fd52aa254'::uuid),
  ('1649b8fb-2fd6-554c-ba0d-37adc66e475c'::uuid),
  ('6cf10aba-b195-5cd0-8fd4-a6ba954fb2f1'::uuid),
  ('c9d9079a-2891-5787-8fba-d54be739f79d'::uuid),
  ('5a078cda-4025-5428-b418-17cbe833a3d3'::uuid),
  ('624c1be9-b8e9-51dd-875a-15512cb5fb07'::uuid)
) as v(id)
where i.id = v.id
  and not i.production_process_keys && array['organic_certified']::text[];

-- wine solera_blending: 37병 (solera, 솔레라)
update public.alcohol_items as i
set production_process_keys = i.production_process_keys || array['solera_blending']::text[], updated_at = now()
from (values
  ('5f265525-8f92-5f4d-b84a-67231c256cc3'::uuid),
  ('1cadc45c-da50-5808-b63e-e31d3b2145e5'::uuid),
  ('cb519b04-8c62-52bc-af25-dbca202d5da1'::uuid),
  ('0c5d96c9-da43-56e8-82a8-cce2ffcd6f8a'::uuid),
  ('b6aa3752-8c65-5193-8554-cc6f88fcf238'::uuid),
  ('88e197ca-10b9-5693-a624-d89e93f3e658'::uuid),
  ('7a5378d4-5aed-54fa-84c1-b35667191fc4'::uuid),
  ('c12465e5-bd6e-5218-8bd1-9aef8de55aa9'::uuid),
  ('670d7f65-68eb-50a8-9912-fa2dd7eef2da'::uuid),
  ('6c725bed-e2ef-5c6f-99f9-d94ae6832caa'::uuid),
  ('18f78add-da95-5688-8e53-c5dbaefe0072'::uuid),
  ('63b40ba6-8801-5669-b32d-b56fd8804158'::uuid),
  ('6674eb2a-6f88-5aab-975c-fa73ed37c73f'::uuid),
  ('1448633b-1a0d-54ed-8530-4241e977ae0f'::uuid),
  ('9bd6fc07-5a38-5722-aeb8-148bc786b000'::uuid),
  ('ef1fb616-67ae-5718-9d86-0ffa030fd348'::uuid),
  ('0a4fbdab-79f0-5720-8334-fc8124afa1c1'::uuid),
  ('953993c0-942a-5c53-b7ba-60289ff7501b'::uuid),
  ('80000967-27cb-5946-bede-ab751c216d1c'::uuid),
  ('bb6004ef-22ea-5464-9d4e-24bace0441c2'::uuid),
  ('7228a362-fe8b-5f5b-85ed-22a808894de2'::uuid),
  ('444c8dde-5bed-5341-a84b-5b913ac1f9bd'::uuid),
  ('77724ccb-2421-58b0-8f9c-ba3e660d9c26'::uuid),
  ('e9add59a-7132-52ea-9b99-2203629f59ae'::uuid),
  ('f8e76493-5e4a-55a5-b6bf-431a23ebecd9'::uuid),
  ('e50e49b5-e35b-523e-b211-f1e1326913b4'::uuid),
  ('62407a89-9822-56cc-a83e-32310a835205'::uuid),
  ('923dc3bd-40fc-519f-b41e-8f42b60c2870'::uuid),
  ('34c3437a-059a-5567-b2e5-9772179a4a37'::uuid),
  ('7b1e960b-c3d4-51d7-b5d9-45b253c6823f'::uuid),
  ('86a6f79c-515b-5380-b8c8-91e42f6d7ee7'::uuid),
  ('01e351d9-a0bc-5b72-bae5-6fd010c308ca'::uuid),
  ('cfc1f5af-8f0a-5f53-a601-f6d1ba3a38f8'::uuid),
  ('23da0ef3-a55d-5670-b824-603d4349b67e'::uuid),
  ('006ec747-4247-55e2-9004-9aa8477e93a2'::uuid),
  ('e8312de7-9718-52f6-a460-d95e40f9e883'::uuid),
  ('da4bd621-16a9-5e65-a23f-1463df2125eb'::uuid)
) as v(id)
where i.id = v.id
  and not i.production_process_keys && array['solera_blending']::text[];

-- wine tank_secondary_fermentation: 4병 (charmat)
update public.alcohol_items as i
set production_process_keys = i.production_process_keys || array['tank_secondary_fermentation']::text[], updated_at = now()
from (values
  ('e32f8259-2e20-5803-b8e2-45cb67a050c0'::uuid),
  ('25b4d1c8-4e65-54ae-bbe8-d42e2f955994'::uuid),
  ('517c46f8-de80-5cca-ad4a-32a6b4ac1bbc'::uuid),
  ('a2ce9aec-5bed-54cd-92a3-fb6457e1d898'::uuid)
) as v(id)
where i.id = v.id
  and not i.production_process_keys && array['tank_secondary_fermentation']::text[];

-- wine unfiltered_claim: 22병 (non filtre, non filtré, unfiltered, 언필터드)
update public.alcohol_items as i
set production_process_keys = i.production_process_keys || array['unfiltered_claim']::text[], updated_at = now()
from (values
  ('8ce9bc8b-5c6c-5718-8e49-8be8ba46a838'::uuid),
  ('9c86e0c8-1ff4-5745-9f71-cee5281805a1'::uuid),
  ('5c4faf5c-bdf4-5340-9579-1a24c42a5549'::uuid),
  ('b9893db4-df89-5392-b5a5-b6ef534cc6bf'::uuid),
  ('065b03cd-4d3e-506e-b419-f588042107bc'::uuid),
  ('672a6886-4683-5457-aa85-b92315f7f9e0'::uuid),
  ('4f08027c-c56d-5b91-b4a5-a8495c9d5912'::uuid),
  ('4cdda76c-7ff1-530a-9f7b-63c2ac811cbe'::uuid),
  ('9a91adc1-1437-54df-b776-c63af7b698ee'::uuid),
  ('74f8aa09-f06d-5d1d-a956-79d5a6dbc132'::uuid),
  ('a3b1efb9-dc6e-5fea-83f5-d126adcf7a42'::uuid),
  ('b66c8d2a-834b-5af3-95ba-4e7cdb6acd4d'::uuid),
  ('41f5205b-6a80-57e8-a996-d3e939f330bb'::uuid),
  ('751a1b44-73d5-5e9e-9a85-851183fc5d9b'::uuid),
  ('da8ee6d0-deff-5e85-9574-3b9843b11f2a'::uuid),
  ('9ce40b4b-ac56-54dc-ab9d-274b274c3c13'::uuid),
  ('34d838ef-52ff-5e2b-b36f-86e7fbf088e7'::uuid),
  ('64e6c286-7ef6-51ef-92f1-a12b96f44ed0'::uuid),
  ('d13dc1a6-a1cb-5db0-bc9f-30359a292989'::uuid),
  ('6a065b90-3526-5ece-9408-392649a04753'::uuid),
  ('ee39ed72-2a1a-5566-95da-d56fa1f32da3'::uuid),
  ('65627e8f-c8a7-5b97-998a-4d9dec67057b'::uuid)
) as v(id)
where i.id = v.id
  and not i.production_process_keys && array['unfiltered_claim']::text[];
