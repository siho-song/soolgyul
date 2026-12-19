-- 분류표에 세 항목을 넣고, 품종처럼 들어가 있던 블렌드 표시를 뺀다.
-- 앙세스트랄 방식(ancestral_method): 펫낫처럼 한 번의 발효를 병 안에서 마치는 스파클링 제법.
--   이름에 펫낫·페티앙 나튀렐·메토드 앙세스트랄이 적혔거나, 스파클링인데 이름에 앙세스트랄이 적힌
--   와인 97병에 붙인다. 그중 병내 2차 발효가 붙어 있던 병은 그 표시를 뺀다(다른 제법이다).
--   이름에 앙세스트랄이 있어도 스틸 레드·화이트(토레스 클로 안세스트랄 등)는 상표 이름이라 붙이지 않는다.
-- 감미료 첨가(sweetener_added)·무감미료(no_sweetener_added): 전통주에 감미료를 넣었는지 적는 항목.
--   비어 있으면 모른다는 뜻이라 둘을 따로 둔다. 이름에 무감미료가 적힌 병이 없어 이번엔 붙이는 병이 없다.
-- 블렌드 표시: white_blend·red_blend 같은 키 8가지가 와인 26병의 품종 칸에 품종처럼 들어가 있었다.
--   사전에 없는 키라 아무도 읽지 않았고, 품종을 모른다는 뜻이라 뺀다.
set local lock_timeout = '5s';

do $$
begin
  if not exists (
    select 1 from public.alcohol_categories where category_key = 'wine' and is_active
  ) or not exists (
    select 1 from public.alcohol_categories where category_key = 'korean_traditional' and is_active
  ) then
    alter table public.catalog_taxonomy disable trigger catalog_taxonomy_assignment_validate;
  end if;
end $$;

insert into public.catalog_taxonomy (
  term_type, term_key, label_ko, label_en, synonyms, parent_term_key,
  applicable_sections, metadata, taxonomy_version, sort_order, is_active
)
values
  ('process', 'ancestral_method', '앙세스트랄 방식', 'Méthode ancestrale', array['메토드 앙세스트랄', '펫낫']::text[], null,
   array['production']::text[], '{"applies_to_categories": ["wine"], "definition": "A single fermentation finished in the bottle (pét-nat, méthode ancestrale) is explicitly documented, by the label or by its name.", "kind_key": "carbonation", "process_stage": "carbonation"}'::jsonb, '2.0.0', 335, true),
  ('process', 'sweetener_added', '감미료 첨가', 'Sweetener added', array['감미료']::text[], null,
   array['production']::text[], '{"applies_to_categories": ["korean_traditional"], "definition": "A sweetener (aspartame, sucralose, acesulfame potassium, stevia and the like) is listed among the product''s ingredients.", "excludes_term_keys": ["no_sweetener_added"], "kind_key": "other", "process_stage": "other"}'::jsonb, '2.0.0', 381, true),
  ('process', 'no_sweetener_added', '무감미료', 'No sweetener added', array['감미료 무첨가']::text[], null,
   array['production']::text[], '{"applies_to_categories": ["korean_traditional"], "definition": "The label or maker states that no sweetener is added, or the full ingredient line lists none.", "excludes_term_keys": ["sweetener_added"], "kind_key": "other", "process_stage": "other"}'::jsonb, '2.0.0', 382, true)
on conflict (term_type, term_key) do nothing;

set constraints all immediate;
alter table public.catalog_taxonomy enable trigger catalog_taxonomy_assignment_validate;

update public.alcohol_items as i
set production_process_keys =
      array_remove(i.production_process_keys, 'bottle_secondary_fermentation') || array['ancestral_method']::text[],
    updated_at = now()
from (values
  ('0539c2d0-5c0a-5003-bebf-7c92580da5a0'::uuid),
  ('093bce1a-b88a-5b9c-80e3-5505c087f2a7'::uuid),
  ('09a95213-3c57-5738-9886-690da597dcb5'::uuid),
  ('09ae33e9-0060-5b17-b5f9-4b79af60d469'::uuid),
  ('0be4f112-c5b7-5865-a735-0595517480b3'::uuid),
  ('0de9b370-28a9-5abe-a1fa-5810fa9d709e'::uuid),
  ('1300b553-1b22-5abf-af01-ec9884b14f44'::uuid),
  ('13702974-f964-5ace-a5bc-661d89e18563'::uuid),
  ('1466d716-e42d-5de6-b94e-821a78a17794'::uuid),
  ('18ca9940-d3cf-5a70-98fe-e395d0043426'::uuid),
  ('1b3582c5-036b-56ba-9ede-33b7437d8342'::uuid),
  ('1bf92773-abf7-5524-bb79-b99dc2e6a550'::uuid),
  ('1fdcde00-c134-5435-b228-deaa7aa00891'::uuid),
  ('213fe900-847b-5c7d-aa60-57046d7d1030'::uuid),
  ('27895402-7427-50f1-9765-792c8a5991f6'::uuid),
  ('27affe21-8ef0-5d80-a6f9-b6237855eb9d'::uuid),
  ('28d311a3-6a55-59e7-a113-e8341fd4fe27'::uuid),
  ('2a26b4ef-1ee2-5c24-8fe7-62b1f097121c'::uuid),
  ('2b0ff18f-6e8b-51cc-a265-ff611c004393'::uuid),
  ('30e17b09-69bd-5a16-a3f3-230ff8722066'::uuid),
  ('37101bd8-c4be-586e-b0fe-ea34c95b072c'::uuid),
  ('38e9a73b-5e15-538e-93d4-61bd4e64f4ba'::uuid),
  ('3a301a91-ea65-5525-9fa8-bf4b84facb5d'::uuid),
  ('44b4bc2f-490c-5772-b894-7b76db9512f4'::uuid),
  ('46544709-cd7b-5d21-bac0-3d4cf08a46af'::uuid),
  ('4805babc-a63f-5ece-91a3-293a7200b67c'::uuid),
  ('4845506c-df93-59c8-bdd3-0065650731e8'::uuid),
  ('487ffed9-b3ce-5813-b41a-e7f16906515f'::uuid),
  ('48b403c4-1ce0-5c0e-b887-4c787bbdc663'::uuid),
  ('49344c9f-b345-59e1-8658-5547a394fb27'::uuid),
  ('49e7a434-6789-5eff-b32e-d982fe41f8fa'::uuid),
  ('4bbd1ad1-28b0-5ede-80af-029fbbcd8893'::uuid),
  ('4f8d8700-ba79-567c-b52c-02e6310b5d57'::uuid),
  ('5244b40b-6c6f-5e55-9b0b-244b6d137707'::uuid),
  ('5536dfb9-b585-54a4-a0f9-c4b634b70d66'::uuid),
  ('5bee97d7-9411-567f-aa89-28522a7407fa'::uuid),
  ('5d4b848c-0786-5ccd-a72e-7a6aefd55f2f'::uuid),
  ('5e794f5f-b067-541f-9905-c558a9c7e575'::uuid),
  ('610757c0-e542-5333-bdc8-7f70da52610b'::uuid),
  ('61c9804c-9439-57f7-b0dd-f0e13905af31'::uuid),
  ('62cdb1c0-699c-54a6-b5e9-045ffda8c445'::uuid),
  ('66fc2a51-1f5d-5b31-a1d1-1157e0ad8423'::uuid),
  ('68e50568-a4c0-5c70-b310-be044d617113'::uuid),
  ('691ca153-226b-5148-97ea-6d5a80f90e38'::uuid),
  ('6cef09ed-1496-5b64-a993-2813769e4250'::uuid),
  ('6fd734ba-74fa-529d-9627-fcaa1999faff'::uuid),
  ('710fe4e2-2113-5120-85f6-7e0467f7d2f4'::uuid),
  ('738a0738-b975-5a6c-a03a-101c2dee9029'::uuid),
  ('746cb99f-6128-55e5-9f1c-5ae981b437b8'::uuid),
  ('76578b51-cba9-5b43-8fba-df2416429cdf'::uuid),
  ('79fb65d6-5418-5dc5-b1e7-5f9b96bf16ac'::uuid),
  ('7f343fc0-57fe-5ede-9d77-638928f972db'::uuid),
  ('85214953-135d-5bec-845d-a7cc2f364aff'::uuid),
  ('8825c242-4813-51b7-8f3f-449d7fccb11b'::uuid),
  ('88987f6c-b4c8-558e-b843-ce0cf186a586'::uuid),
  ('8b5ea761-0b95-5244-9d92-e9f7e411f23c'::uuid),
  ('8eaf6f1a-1c22-59d5-9807-06a9c73f4ea0'::uuid),
  ('9173ace0-77c5-5a70-bada-c9e5d24c212e'::uuid),
  ('9252822a-8715-5622-9b5e-7e661a66dd3b'::uuid),
  ('946a652b-e693-5aa9-961f-67b43d0daaf7'::uuid),
  ('9521c667-492c-526c-b901-c32b4c090032'::uuid),
  ('9581c4f4-fbf4-57ba-a880-7e95e9b0c5a9'::uuid),
  ('9f82bdaf-deaa-5e80-9b4d-0dcf46b5e443'::uuid),
  ('a1aa9359-45ef-5c69-8878-37c7b8b4c164'::uuid),
  ('a232db82-7913-500a-b223-278a0fde28ad'::uuid),
  ('a3f87be9-23a2-5246-aa56-a2374668b4bb'::uuid),
  ('abedbd8d-e8c4-5647-92ac-d50d7ff214aa'::uuid),
  ('abfe3c5f-7bb4-56c6-95f2-80d8968c6bf3'::uuid),
  ('acc37b47-2596-52e7-bcaf-d6004e80e5fd'::uuid),
  ('ad001077-a688-5d34-8ebc-f3dc8aa8b242'::uuid),
  ('b04d9787-7c5a-5a73-bd35-8e0a6e67d236'::uuid),
  ('b369b97b-72bc-5252-a5b4-1db9897acf05'::uuid),
  ('b74aad39-7287-5c1a-bd09-312e0dca2ab7'::uuid),
  ('b9138ba9-e853-5fcd-9212-04386cc1823e'::uuid),
  ('b9a465c5-0ff6-5c5f-9397-746d442870fd'::uuid),
  ('c3ca29bb-faed-5f93-ac3e-c7c83d857971'::uuid),
  ('d0d30ffe-af40-5be8-8002-b133ded4d119'::uuid),
  ('d1d3914c-9b96-57d4-bf83-20710446fe44'::uuid),
  ('d5339798-6c04-5b0e-83f4-4cb7bfa52fff'::uuid),
  ('d839f3fc-135b-5036-a8b6-429cd9bcbab0'::uuid),
  ('dea2cb70-aaf2-54e3-a91e-1c3096a81e89'::uuid),
  ('debed9f1-20a3-59b5-83d9-e0d6442a2dba'::uuid),
  ('e06c55bf-97e3-5a4b-9059-556efdc69f71'::uuid),
  ('e0f79e7a-980d-5af6-8a12-729fb388d3ae'::uuid),
  ('e11f8702-b714-5934-8c7a-3b534806a0e5'::uuid),
  ('e8f31118-f1c1-5264-8215-a56e3d008691'::uuid),
  ('eb5540ea-d966-5618-90f0-3cc0e7c6e4e7'::uuid),
  ('eca2c255-e9a2-5454-a48a-48b9f76e5c6e'::uuid),
  ('ed17f2d5-fe88-52b3-85d3-fb486679cd3b'::uuid),
  ('f01df03e-72c4-5b29-81b1-19268b75ee3f'::uuid),
  ('f06c6e98-17c2-54aa-8240-d27e8a73634c'::uuid),
  ('f14fbb79-ad44-5e3a-a33d-349d1fd63c1a'::uuid),
  ('f1a28da7-f596-5bd9-9633-748165054e5e'::uuid),
  ('f354f8e8-0cf6-558e-9f9f-21099a87ba92'::uuid),
  ('f479f60a-a441-58bd-89ef-31de84ea6adc'::uuid),
  ('fee69307-9b1f-534a-885d-ab6ae1661f18'::uuid),
  ('ff9472e9-f894-5469-9924-2a6533947aa5'::uuid)
) as v(id)
where i.id = v.id
  and not ('ancestral_method' = any(i.production_process_keys));

update public.alcohol_items as i
set grape_variety_keys = array(
      select k from unnest(i.grape_variety_keys) as k
      where k not in ('white_blend', 'red_blend', 'rose_blend', 'champagne_blend', 'field_blend',
                      'bordeaux_blend_red', 'bordeaux_red_blend', 'tokaji_blend')
    ),
    updated_at = now()
from (values
  ('057db6b3-c25c-52f0-9a6e-4dc6b59d3415'::uuid),
  ('2535a1e1-f82c-539e-8422-8024f2b512c8'::uuid),
  ('3243da5e-8696-5e09-8e7f-c822c983bb91'::uuid),
  ('42b1de9a-e333-546f-8147-929b6369ea46'::uuid),
  ('4805048a-42e1-5bfb-8c7f-ede8ac69cfb3'::uuid),
  ('5b099486-a976-59b9-89a8-9ebaba96a3f1'::uuid),
  ('66b0fe43-573a-535e-8ba5-46cf564ed57c'::uuid),
  ('688b5354-0d89-57a3-984d-25d88669a17d'::uuid),
  ('72a3396a-81f4-5464-881d-81f7b0d040c3'::uuid),
  ('751d2574-92b5-5d28-9810-a5bf210cfb35'::uuid),
  ('7b77ce76-91cf-5903-959b-04807273e550'::uuid),
  ('96238083-60d5-5f4d-b0c8-1debdd91bd78'::uuid),
  ('a006a901-2d1f-53da-b2a8-5bc130a6da19'::uuid),
  ('a19afb82-ba5e-5095-a28b-1d8547e96329'::uuid),
  ('a29f3b03-88de-5a59-a612-1db32950d3d9'::uuid),
  ('a55c5ada-c649-5b51-804d-86dc08c2d8d4'::uuid),
  ('a56bec99-95f4-57bd-8d31-f22e57b96dd8'::uuid),
  ('caa33c44-3db4-5b7f-bc6d-0942494cb997'::uuid),
  ('d3cb1c4e-ba4f-52c8-911a-64d62f32f62d'::uuid),
  ('d6a0c663-80d1-50b6-b340-a2bf309a1dc2'::uuid),
  ('d7307f06-2156-5c8b-9e14-d7d03c38813c'::uuid),
  ('e294ab6f-0e7a-5cbd-b219-aa50e3d8cde7'::uuid),
  ('e79a86d8-7872-5d3d-8f7c-191c71ba9ec1'::uuid),
  ('eb1335c2-6d2b-5168-b443-3345819ed6f5'::uuid),
  ('eb61cc67-1524-555b-ba94-452eabb0a68c'::uuid),
  ('eb66bb10-5f81-531b-990d-71c01ce8d6d1'::uuid)
) as v(id)
where i.id = v.id
  and i.grape_variety_keys && array['white_blend', 'red_blend', 'rose_blend', 'champagne_blend', 'field_blend',
                                    'bordeaux_blend_red', 'bordeaux_red_blend', 'tokaji_blend'];
