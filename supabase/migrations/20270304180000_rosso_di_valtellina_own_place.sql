-- 로쏘 디 발텔리나(DOC "Valtellina Rosso" o "Rosso di Valtellina")는 발텔리나 수페리오레(DOCG)와
-- 생산 규정이 따로인 다른 산지라, 발텔리나 수페리오레의 다른 이름에서 빼고 따로 둔다.
-- 값은 사전에서 만든 분류표(materialize_catalog_terms)와 같다. 이어서 이름에 산지가 적힌
-- 병 32개를 그 산지로 옮긴다(로쏘 디 발텔리나 11, 스포르차토 디 발텔리나 11, 발텔리나 수페리오레 10).
set local lock_timeout = '5s';

insert into public.catalog_taxonomy (
  term_type, term_key, label_ko, label_en, synonyms, parent_term_key,
  applicable_sections, metadata, taxonomy_version, sort_order, is_active
)
values (
  'region', 'it_rosso_di_valtellina', '로쏘 디 발텔리나', 'Rosso di Valtellina',
  array['Valtellina Rosso', '로소 디 발텔리나', '발텔리나 로쏘']::text[], 'it_lombardia',
  array['region']::text[], '{}'::jsonb, '2.0.0', 14695, true
)
on conflict (term_type, term_key) do nothing;

update public.catalog_taxonomy
set synonyms = array['Valtellina Superiore']::text[], updated_at = now()
where term_type = 'region' and term_key = 'it_valtellina'
  and synonyms @> array['Rosso di Valtellina']::text[];

update public.alcohol_items as i
set region_key = v.to_key, updated_at = now()
from (values
  ('3856d3a2-3abe-5c29-aa8a-00e1cac52198', 'it_valtellina', 'it_rosso_di_valtellina'),
  ('290a2a19-08f5-5bd9-b081-4786d39b26c9', 'it_lombardia', 'it_rosso_di_valtellina'),
  ('ff39b587-8469-571a-9b0d-52e73f86f424', 'it_valtellina', 'it_rosso_di_valtellina'),
  ('823a266c-bb23-515a-8f33-81f693152301', 'it_valtellina', 'it_rosso_di_valtellina'),
  ('7a4b668e-61b2-571e-8fe7-10b27e37e82c', 'it_valtellina', 'it_rosso_di_valtellina'),
  ('11940ac4-b36c-5c66-a5af-344dd8c31d8a', 'it_lombardia', 'it_rosso_di_valtellina'),
  ('63112205-099a-58cb-b322-867c5937da8d', 'it_lombardia', 'it_rosso_di_valtellina'),
  ('5ea5a1a3-b541-5f40-85e9-a1b62260375b', 'it_valtellina', 'it_rosso_di_valtellina'),
  ('8ec455f8-0010-511d-8e1c-785634039f84', 'it_lombardia', 'it_rosso_di_valtellina'),
  ('7043304a-333f-5ec0-9f68-cefe47cf6f85', 'it_valtellina', 'it_rosso_di_valtellina'),
  ('8cb6c97a-c17c-52a2-a388-88f3ea8741a6', 'it_valtellina', 'it_rosso_di_valtellina'),
  ('f59eb1c0-4074-57f6-bfd1-bf33d984a72a', 'it_lombardia', 'it_sforzato_di_valtellina'),
  ('5a167f67-6fa0-5eb7-8594-bce14fb72c7e', 'it_lombardia', 'it_sforzato_di_valtellina'),
  ('4fe1f357-a0d0-5320-bdb7-c2ec0632db39', 'it_lombardia', 'it_sforzato_di_valtellina'),
  ('fe71d6e2-e34a-5f1e-873d-6f76ed14dcef', 'it_lombardia', 'it_sforzato_di_valtellina'),
  ('098ca248-4fb2-5d49-87a8-d0d355946797', 'it_lombardia', 'it_sforzato_di_valtellina'),
  ('4f1fafaa-0dfd-5bfc-9fad-09d41abf1a04', 'it_valtellina', 'it_sforzato_di_valtellina'),
  ('0c2e711a-b473-572a-a479-f25c9412ed6a', 'it_valtellina', 'it_sforzato_di_valtellina'),
  ('6ddc6c1e-7c49-5961-bc88-8288e7cb918b', 'it_valtellina', 'it_sforzato_di_valtellina'),
  ('ad087cea-7d93-5eeb-8fa0-fbc79399d093', 'it_lombardia', 'it_sforzato_di_valtellina'),
  ('92db3df7-148f-5aa5-b3d8-baa5a24d0f50', 'it_lombardia', 'it_sforzato_di_valtellina'),
  ('fd425d3d-b348-51a8-9109-2d718235c8c5', 'it_lombardia', 'it_sforzato_di_valtellina'),
  ('9e1bdbb2-eae3-57d9-a8c2-d8a97e5edfe6', 'it_lombardia', 'it_valtellina'),
  ('b06f526e-d975-52fc-ab51-41e1ec1151df', 'it_lombardia', 'it_valtellina'),
  ('0f69cae1-2de2-5632-8364-9e450d90b363', 'it_lombardia', 'it_valtellina'),
  ('b6823a48-1d18-560f-b4c2-e59f898e824b', 'it_lombardia', 'it_valtellina'),
  ('a6e390a4-8c53-5063-a5d1-6dd1584c24b0', 'it_lombardia', 'it_valtellina'),
  ('a29d2524-a74b-54d0-a200-cb3c5410f10b', 'it_lombardia', 'it_valtellina'),
  ('14c5c09b-b07c-531e-9fb7-5adc7a3469cf', 'it_lombardia', 'it_valtellina'),
  ('965a3271-e75b-5344-8f50-0912a8aac509', 'it_lombardia', 'it_valtellina'),
  ('ad7b4101-0dad-5d75-9da9-cf64c8cb6943', 'it_lombardia', 'it_valtellina'),
  ('cc5bacd4-65c4-5227-9f73-ed8af4fac56b', 'it_lombardia', 'it_valtellina')
) as v(id, from_key, to_key)
where i.id = v.id::uuid and i.region_key = v.from_key;
