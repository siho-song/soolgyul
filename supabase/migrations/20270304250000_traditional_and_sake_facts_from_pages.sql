-- 웹 페이지로 확인한 전통주·사케 제법과 재료를 채운다(근거: manual-import/fill-work/collect/2026-12-19_bundle2/).
-- 재료: 재료가 비어 있던 전통주 68병. 술달다 상품 페이지의 원재료 줄(이름이 정확히 같고, 같은 이름의 다른 술과
-- 원재료가 엇갈리면 뺐다)과 양조장·판매처 페이지. 물만 남는 병, 향료·첨가물·감미료는 표시하지 않는다.
-- 증류: 감압 6병(일품진로 공식 페이지, 안동소주 일품 기사, 밀담 40), 상압 1병(북촌소주 기사),
-- 둘 다 2병(용 소주: 1차 감압, 2차 상압 인터뷰).
-- 사케 탄산: 병내 2차 발효 9병(양조장·관광 안내·기사), 탄산 주입 2병(쿠보타 기사, 미오 원재료 '炭酸ガス含有').
set local lock_timeout = '5s';

update public.alcohol_items as i
set ingredient_keys = v.keys, updated_at = now()
from (values
  ('8b1f59de-6b65-51e9-8c16-3a721f772e89'::uuid, array['water_material', 'rice', 'yeast']::text[]),
  ('0c617836-a5de-5a6b-8eeb-6ccca2524ea7'::uuid, array['water_material', 'rice', 'yeast']::text[]),
  ('012aff72-b6a2-5d38-9dda-5ae76acc7631'::uuid, array['apple_fruit', 'yeast']::text[]),
  ('63d75d69-714c-5250-a79d-9302b681742f'::uuid, array['grape', 'yeast']::text[]),
  ('89d45a08-d8e1-54e3-8627-0a83d98b51e8'::uuid, array['apple_fruit', 'water_material', 'honey', 'pear_fruit', 'cherry_fruit', 'yeast']::text[]),
  ('6693e9fd-b7ec-5596-8ee9-ba53ab5ea85f'::uuid, array['apple_fruit', 'yeast']::text[]),
  ('b90657ba-6b06-56a4-9aa2-4a230d5bf700'::uuid, array['plum_fruit', 'yeast']::text[]),
  ('8fe2e347-9567-5ca8-b0fe-e9a16a318336'::uuid, array['cherry_fruit', 'yeast']::text[]),
  ('2d6fc172-1d1d-5a0f-81e2-1f5eece78298'::uuid, array['rice', 'nuruk_starter', 'yeast', 'water_material']::text[]),
  ('cfe66936-2ed7-5ae2-b00d-a21625bde79c'::uuid, array['rice', 'water_material', 'yeast']::text[]),
  ('c116c885-a239-5b64-94af-fa194545587c'::uuid, array['grape', 'yeast']::text[]),
  ('28856660-1890-548a-9ebe-9581faa3dc79'::uuid, array['water_material', 'rice', 'yeast']::text[]),
  ('9d0d74e9-cf27-5d8a-9144-4bbbf2f27af8'::uuid, array['water_material', 'apple_fruit']::text[]),
  ('b1a3345e-6cf3-5708-8087-ae97a604c54c'::uuid, array['apple_fruit', 'water_material', 'honey', 'yeast']::text[]),
  ('1390c7d9-4be3-52d8-b64f-e49ddb38c030'::uuid, array['rice', 'water_material']::text[]),
  ('f533ea2f-b07f-550f-a72c-afe1bbc638e9'::uuid, array['grape', 'yeast', 'water_material']::text[]),
  ('4f8e1593-afbf-5c59-8185-dcfb573e65d8'::uuid, array['apple_fruit', 'water_material', 'strawberry_fruit', 'pear_fruit', 'yeast']::text[]),
  ('805c82eb-9bc9-51c6-845c-3a906930c4f5'::uuid, array['omija_fruit', 'water_material']::text[]),
  ('6ce6eb2a-1a40-52b5-ae2b-8aa263300aa9'::uuid, array['water_material', 'omija_fruit', 'yeast']::text[]),
  ('8ff651a0-fc5d-5d23-a5c2-c58d2da36d5d'::uuid, array['omija_fruit']::text[]),
  ('8fdd6d28-19f3-5f11-9610-8d8359bde1d6'::uuid, array['water_material', 'rice', 'glutinous_rice', 'blueberry_fruit', 'yeast']::text[]),
  ('110d15ef-509e-5123-b519-e3a824894b70'::uuid, array['water_material', 'rice', 'yeast', 'nuruk_starter', 'plum_fruit']::text[]),
  ('2a92dcc9-8475-5764-b2b2-26912fa43b99'::uuid, array['water_material', 'plum_fruit']::text[]),
  ('bd351e80-d5db-5433-98a2-6bdeb02349bf'::uuid, array['water_material', 'plum_fruit']::text[]),
  ('11f8901d-f9ec-57fb-ac12-24bd2dedf620'::uuid, array['barley', 'water_material', 'yeast']::text[]),
  ('25b69438-09b9-5026-b2c2-e4d38ab87bb3'::uuid, array['rice', 'nuruk_starter', 'water_material']::text[]),
  ('32a9145b-c5ad-58c3-9c0f-392650a84222'::uuid, array['sorghum']::text[]),
  ('1b6af1f5-7759-56e3-a1b1-bdb7249d5657'::uuid, array['sorghum']::text[]),
  ('4eeadce2-f444-510f-9259-c7d39304ef12'::uuid, array['sorghum', 'water_material']::text[]),
  ('3183a8ad-1a20-5a97-b132-159fd2d1e86a'::uuid, array['sorghum']::text[]),
  ('f3e43093-d489-5a40-a189-ef897746cc68'::uuid, array['water_material', 'glutinous_rice', 'nuruk_starter']::text[]),
  ('2005862e-909b-5498-bc60-c1b9c49d6dda'::uuid, array['glutinous_rice', 'water_material', 'grape', 'nuruk_starter']::text[]),
  ('4afe8a9d-a0b0-512b-a039-632fddd3e75b'::uuid, array['water_material', 'rice', 'wheat']::text[]),
  ('40fe1a4e-ff8b-5541-888f-a78bab0106ac'::uuid, array['rice', 'water_material', 'nuruk_starter', 'cherry_fruit', 'yeast']::text[]),
  ('a7952604-f458-56d9-ba06-76b9ed46b4d9'::uuid, array['water_material', 'rice', 'nuruk_starter']::text[]),
  ('2183bd34-6d89-5b33-be62-3926cc985a83'::uuid, array['water_material', 'rice', 'yeast']::text[]),
  ('fd6c7944-44f5-5364-8374-ba0cd6356fcd'::uuid, array['water_material', 'honey']::text[]),
  ('a0d2085f-63ec-540e-b053-41cfc5fc6325'::uuid, array['apple_fruit', 'yeast']::text[]),
  ('47f81af6-9e3b-59f5-864e-a4ae096cba35'::uuid, array['rice', 'water_material', 'nuruk_starter']::text[]),
  ('61234acf-034c-5546-b6f2-bbac4adc39ff'::uuid, array['rice', 'yeast', 'water_material']::text[]),
  ('224cd3e6-a5c8-552b-a1d5-b2df9f23f3f2'::uuid, array['grape', 'yeast']::text[]),
  ('3c2a91eb-7b4f-5334-a3f9-3416b3c82127'::uuid, array['water_material', 'rice', 'yeast']::text[]),
  ('e9456fd9-4de3-5106-8134-d323594f9764'::uuid, array['water_material', 'rice', 'yeast']::text[]),
  ('132fe3ad-c283-584b-9ef0-7dcc6a8989f7'::uuid, array['rice', 'nuruk_starter', 'water_material']::text[]),
  ('18775e08-d84d-510f-9c23-130be209e479'::uuid, array['persimmon_fruit', 'water_material']::text[]),
  ('072ed95a-98f8-526b-b531-a334e28753b4'::uuid, array['water_material', 'apple_fruit', 'honey', 'pear_fruit', 'yeast']::text[]),
  ('1ff88108-0929-52b9-b1f1-41dc7a4b6c99'::uuid, array['apple_fruit', 'water_material', 'aronia_fruit', 'grape', 'honey', 'citrus_fruit', 'yeast']::text[]),
  ('f1595294-a25b-5c09-a71a-dd4f3a547c89'::uuid, array['grape', 'yeast']::text[]),
  ('9c553911-50a2-5c5b-bbc3-13a57248fb25'::uuid, array['water_material', 'rice']::text[]),
  ('1706ddc2-2cff-5a7b-9894-4f18873d7bbd'::uuid, array['water_material', 'rice']::text[]),
  ('d080f090-e47a-5cea-b1ad-83ca7e458812'::uuid, array['water_material', 'nuruk_starter', 'yeast', 'rice']::text[]),
  ('7ed0c29e-2784-5cbb-8083-2a7d7c80bbc0'::uuid, array['rice', 'yeast', 'water_material']::text[]),
  ('34af982e-f7a5-5f68-903b-503b07dec75c'::uuid, array['water_material', 'bokbunja_fruit']::text[]),
  ('e3c2b85d-1325-5ecf-b940-048a643f5702'::uuid, array['rice', 'glutinous_rice', 'nuruk_starter', 'water_material']::text[]),
  ('6dd2ca1d-7eeb-5a51-b0d5-714919090eb9'::uuid, array['glutinous_rice', 'rice', 'nuruk_starter', 'water_material']::text[]),
  ('028360d9-5fd3-537b-8bb1-d7199cb6c8fa'::uuid, array['wheat', 'water_material', 'nuruk_starter']::text[]),
  ('fa982661-0ae2-5ee6-928c-a7e135952909'::uuid, array['honey', 'water_material', 'yeast']::text[]),
  ('0bf5c53c-bb60-55ba-970e-8a20d16cd43c'::uuid, array['blueberry_fruit', 'water_material', 'yeast']::text[]),
  ('f350573d-c87c-50c6-9c5b-47c183391414'::uuid, array['apple_fruit']::text[]),
  ('068d6580-6cbc-5a79-85f4-02b662e58a1e'::uuid, array['apple_fruit', 'peach_fruit', 'water_material', 'yeast', 'honey']::text[]),
  ('c4a05934-300f-516d-93ea-9110571cb933'::uuid, array['water_material', 'rice', 'yeast']::text[]),
  ('ea4748fb-df84-58e7-bfb8-06d469d7c92d'::uuid, array['rice', 'water_material', 'nuruk_starter']::text[]),
  ('8e61bd42-6688-5b09-96b1-ce8989470294'::uuid, array['water_material', 'glutinous_rice', 'rice', 'nuruk_starter', 'yeast', 'strawberry_fruit']::text[]),
  ('0f0edce8-33ea-5558-916e-a47a1bc134e8'::uuid, array['water_material', 'glutinous_rice', 'nuruk_starter', 'yeast', 'lactic_bacteria', 'herb_botanical']::text[]),
  ('4c8ab9c0-b35a-5d86-adb9-02f957f1cef2'::uuid, array['water_material', 'glutinous_rice', 'nuruk_starter']::text[]),
  ('49f2b4f4-86e6-5ad5-8203-1e0500cd33fd'::uuid, array['rice', 'water_material', 'nuruk_starter']::text[]),
  ('5799d3b5-5be2-5ee1-901d-30dcc38277d4'::uuid, array['yeast']::text[]),
  ('01c311d3-e19a-5597-bfcf-061c04888e24'::uuid, array['water_material', 'rice', 'omija_fruit', 'nuruk_starter']::text[])
) as v(id, keys)
where i.id = v.id and coalesce(cardinality(i.ingredient_keys), 0) = 0;

update public.alcohol_items as i
set production_process_keys = i.production_process_keys || array['vacuum_distillation']::text[], updated_at = now()
from (values
  ('7e1d5ded-bff6-5f68-af4a-5eb3f833fd07'::uuid),
  ('4150e91f-9fd4-5ebb-95cd-e5a282eea217'::uuid),
  ('4938ba04-e67e-59f2-b709-366765d95ac5'::uuid),
  ('c569c3b1-b68c-5473-b37a-ffe3fba8495a'::uuid),
  ('c47396d1-47ef-5932-ac8f-2ce2d54b7d88'::uuid),
  ('4eeadce2-f444-510f-9259-c7d39304ef12'::uuid),
  ('748bae19-67a0-562a-8bbb-a169dfadeba3'::uuid),
  ('77081c75-96e8-581f-8d62-b2ed5b9c49b6'::uuid)
) as v(id)
where i.id = v.id and not i.production_process_keys && array['vacuum_distillation']::text[];

update public.alcohol_items as i
set production_process_keys = i.production_process_keys || array['atmospheric_distillation']::text[], updated_at = now()
from (values
  ('a7952604-f458-56d9-ba06-76b9ed46b4d9'::uuid),
  ('748bae19-67a0-562a-8bbb-a169dfadeba3'::uuid),
  ('77081c75-96e8-581f-8d62-b2ed5b9c49b6'::uuid)
) as v(id)
where i.id = v.id and not i.production_process_keys && array['atmospheric_distillation']::text[];

update public.alcohol_items as i
set production_process_keys = i.production_process_keys || array['bottle_secondary_fermentation']::text[], updated_at = now()
from (values
  ('4b502627-928b-538f-a8c4-155f3b82ab3c'::uuid),
  ('4638ed61-d968-502a-b059-aa781e8cb946'::uuid),
  ('106e99f5-d5eb-53f3-9eb5-9315b79942b7'::uuid),
  ('be78cc5c-790a-54b9-b27f-54cac23ec9e3'::uuid),
  ('7b5b4e9c-6cf5-5559-a2e2-263c49914d47'::uuid),
  ('f2ee9f99-7898-5fa3-8b62-c1558726edde'::uuid),
  ('bc67c7c8-0d69-5b79-ba6e-37356dc7efce'::uuid),
  ('bdb6dd02-9074-55f0-9439-d69e847d8481'::uuid),
  ('bc8951c4-4685-5e30-afd9-ea25e8bf94ea'::uuid)
) as v(id)
where i.id = v.id and not i.production_process_keys && array['bottle_secondary_fermentation', 'tank_secondary_fermentation', 'forced_carbonation']::text[];

update public.alcohol_items as i
set production_process_keys = i.production_process_keys || array['forced_carbonation']::text[], updated_at = now()
from (values
  ('c41a01a7-6d0c-5510-8589-82db5d897e9d'::uuid),
  ('1eb8a78b-d78f-57f2-8987-25d1b9f4d59c'::uuid)
) as v(id)
where i.id = v.id and not i.production_process_keys && array['bottle_secondary_fermentation', 'tank_secondary_fermentation', 'forced_carbonation']::text[];
