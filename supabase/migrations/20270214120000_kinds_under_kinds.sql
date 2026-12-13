-- 몇몇 종류는 법이나 국제 규정에서 다른 종류 안에 든다. 포트·셰리·마데이라는 EU 등록 문서에
-- '리큐어 와인'(주정강화 와인) 범주의 원산지 이름으로 올라 있고, 베르무트는 EU 251/2014에서
-- 가향 와인의 한 판매 명칭이며, 테네시 위스키는 USMCA에서 "테네시주에서만 만들 수 있는
-- 스트레이트 버번"이고, 과하주는 주세법 별표의 약주 4)(정해진 술을 섞은 25도 미만 약주)에 든다.
-- 병의 종류 값은 라벨에 적힌 이름(Porto, Tennessee Whiskey …) 그대로 두고, 분류표에 위 종류만
-- 잇는다. 분류표 행은 사전을 tools/catalog/enrichment/materialize_catalog_terms.py로 옮겨 적은 것이다.
-- 위 종류만 바뀌는 수정은 분류 검사 트리거가 보지 않는다(메타데이터·활성·섹션이 그대로).
set local lock_timeout = '5s';

update public.catalog_taxonomy as term
set parent_term_key = above.parent
from (values
  ('port_wine', 'fortified_wine'),
  ('sherry_wine', 'fortified_wine'),
  ('madeira_wine', 'fortified_wine'),
  ('vermouth', 'flavored_wine'),
  ('tennessee_whisky', 'bourbon'),
  ('gwahaju', 'yakju')
) as above(kind, parent)
where term.term_type = 'style' and term.term_key = above.kind;
