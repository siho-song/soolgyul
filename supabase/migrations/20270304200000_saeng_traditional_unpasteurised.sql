-- 이름에 '생막걸리·생탁주·생약주·생주'가 적혀 살균하지 않은 술인 전통주에 비살균 제법을 붙인다(19병).
-- 우곡생주는 비살균 생막걸리로 소개된 글, 한산 소곡주 생주는 열처리하지 않는 생주로 소개된 기사를 확인했다.
-- 국순당 생 백세주는 '살균하지 않은 백세주'(국순당 출시 기사)인데 살균이 붙어 있어 비살균으로 바꾼다.
-- 상표에만 '생'이 든 병(배상면 원 별생)과 근거를 못 찾은 병(산막 생유 막걸리, 산막생대덕주, 생산사춘)은 뺐다.
set local lock_timeout = '5s';

update public.alcohol_items as i
set production_process_keys = i.production_process_keys || array['unpasteurised']::text[], updated_at = now()
from (values
  ('56ae8ea5-7aa6-5347-9d8f-83756429f2f8'::uuid), -- 광양 생막걸리
  ('462d2b6c-db1c-592d-bcbc-d0dd54b16ddf'::uuid), -- 광양 생막걸리 골드
  ('65a68250-0bda-53f2-8f85-8b8c92cb25c3'::uuid), -- 나루 생막걸리 11.5도
  ('20a12202-1338-59ce-9ac4-10e91fd3e475'::uuid), -- 대대포 블루 꿀 생막걸리
  ('109996e8-51d9-5dca-ba28-0720a8b6a444'::uuid), -- 대몽재 1779 생막걸리
  ('80af64d1-dfa9-5964-aaa5-e391618193f3'::uuid), -- 도문대작 생막걸리
  ('33c17cf1-b149-5e83-8e73-92305ad67a02'::uuid), -- 백련 생막걸리 Snow
  ('6079a730-2d31-502a-92ae-99c4f1412575'::uuid), -- 삼양춘 생약주
  ('6bdf181d-3805-55fb-a4d0-fb5f53e9739f'::uuid), -- 삼양춘 생탁주
  ('e99a557c-e459-5e90-864e-3a0aea96e987'::uuid), -- 술예쁘다 생탁주
  ('8f99cd4d-dc7e-5e95-a53c-92b3c0c47855'::uuid), -- 양촌 생 동동주
  ('860927cf-769c-5ae4-aaa1-e70eb5235a5c'::uuid), -- 우곡생주
  ('7f66047f-c940-5bde-8a6d-960cf225133f'::uuid), -- 우곡생주 미나리
  ('09c0abc0-0ddf-577f-a0f9-bd803a5272b2'::uuid), -- 하얀연꽃 백련생막걸리
  ('fdb26c9d-e83e-55c1-8ca9-371f16e3ebb5'::uuid), -- 한산 소곡주 생주
  ('69de530a-a539-527b-89a2-5eb1622ee39d'::uuid), -- 한시울 블루베리 생막걸리
  ('9d9f5bfc-85a8-5cc8-818c-adba6c30e6b0'::uuid), -- 해남찹쌀생막걸리
  ('e47608fc-2ba3-557d-9112-0de2ce41178d'::uuid), -- 해창 생막걸리
  ('5209e626-1adc-57be-98db-17c929f46b1c'::uuid)  -- 화요 프리미엄 생막걸리
) as v(id)
where i.id = v.id
  and not i.production_process_keys && array['unpasteurised', 'pasteurised']::text[];

update public.alcohol_items
set production_process_keys = array_replace(production_process_keys, 'pasteurised', 'unpasteurised'), updated_at = now()
where id = 'e3ab19fc-7af6-52da-b193-279b1a4672b3'::uuid  -- 국순당 생 백세주
  and production_process_keys @> array['pasteurised']::text[];
