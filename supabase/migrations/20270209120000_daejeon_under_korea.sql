-- 대전 sat under 서귀포시 with 대정·대정읍 (a Jeju town) as its other names, so
-- Daejeon city's bottles read as Jeju ones. It sits under 한국 again, named
-- only as itself. 로렌스버그 is the Kentucky town; "MGP Indiana" named the
-- plant in Lawrenceburg, Indiana, so it is no longer one of its names.

begin;

update public.catalog_taxonomy
set parent_term_key = 'kr',
    synonyms = array['Daejeon Metropolitan City', 'Taejon', '대전광역시']::text[],
    updated_at = now()
where term_type = 'region' and term_key = 'kr_daejeon';

update public.catalog_taxonomy
set synonyms = array[]::text[], updated_at = now()
where term_type = 'region' and term_key = 'us_lawrenceburg';

commit;
