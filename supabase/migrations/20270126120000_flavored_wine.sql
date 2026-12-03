-- 상그리아·스프리츠·벨리니·글뤼바인은 와인에 과일·과즙·향신료·다른 술·탄산수를 섞은 술인데
-- 레드·화이트·로제·스파클링 와인으로 분류돼 있어서, 카드가 "이 레드 와인은 …"처럼 일반 와인으로 읽었다.
-- 가향 와인(flavored_wine) 종류를 만들고 이 병들을 옮긴다. 이름에 스프리츠가 들어가도 그냥 스파클링 와인인
-- 두 병(Chronic Cellars Spritz & Giggles: 피노·샤르도네 스파클링, Cinzano To-Spritz: 스프리츠 바탕용 와인)은
-- 그대로 둔다. 키나토는 주정 강화 와인이라 이미 제자리다.
-- 분류표 행은 사전을 tools/catalog/enrichment/materialize_catalog_terms.py로 옮겨 적은 것이다.

begin;

-- 분류 검사는 와인 주종 줄(alcohol_categories)을 찾는데, 그 줄은 카탈로그 동기화가 넣어서
-- 마이그레이션만 돌린 새 DB에는 없다. 그럴 때만 baseline처럼 검사를 잠깐 멈춘다.
do $$
begin
  if not exists (
    select 1 from public.alcohol_categories where category_key = 'wine' and is_active
  ) then
    alter table public.catalog_taxonomy disable trigger catalog_taxonomy_assignment_validate;
  end if;
end $$;

insert into public.catalog_taxonomy (
  term_type, term_key, label_ko, label_en, synonyms, parent_term_key,
  applicable_sections, metadata, taxonomy_version, sort_order, is_active
)
values
  ('style', 'flavored_wine', '가향 와인', 'Flavored wine', array[]::text[], null, array['style']::text[], '{"applies_to_categories":["wine"],"category_key":"wine","definition":"와인에 과일·과즙·향신료·다른 술·탄산수를 섞거나 우려 만든 와인 음료(상그리아, 스프리츠, 벨리니, 글뤼바인). 일반 레드·화이트·스파클링 와인과 구별한다."}'::jsonb, '2.0.0', 360, true)
on conflict (term_type, term_key) do update
set label_ko = excluded.label_ko,
    label_en = excluded.label_en,
    synonyms = excluded.synonyms,
    parent_term_key = excluded.parent_term_key,
    applicable_sections = excluded.applicable_sections,
    metadata = excluded.metadata,
    taxonomy_version = excluded.taxonomy_version,
    sort_order = excluded.sort_order,
    is_active = excluded.is_active;

set constraints all immediate;
alter table public.catalog_taxonomy enable trigger catalog_taxonomy_assignment_validate;

update public.alcohol_items i
set style_key = 'flavored_wine'
from public.alcohol_categories c
where c.id = i.alcohol_category_id
  and c.category_key = 'wine'
  and i.style_key in ('red_wine', 'white_wine', 'rose_wine', 'sparkling_wine')
  and (
    i.name_ko ~ '상그리아|스프리츠|스프릿츠|벨리니|글루바인|글뤼바인|뱅쇼'
    or i.name_en ~* 'sangria|spritz|sfritz|bellini|gl(u|ü)hwein|vin chaud'
  )
  and coalesce(i.name_en, '') !~* '^(chronic cellars spritz|cinzano t[eo] spritz)';

commit;
