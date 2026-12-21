-- 한국어 이름이 같던 와인 중 서로 다른 와인 28병에 생산자나 색을 붙여 구분한다(꼬또 부르기뇽 → 실비 에스모냉 꼬또 부르기뇽 등).
-- 예전 이름은 다른 이름에 남기고, 이름이 그새 바뀐 줄은 건드리지 않는다. 빈티지 줄은 부모 이름 + 연도로 같이 바뀐다.
-- 근거: manual-import/fill-work/collect/2026-12-21_shared_names/ (out_*.jsonl).
set local lock_timeout = '5s';

create temp table w_ren (id uuid primary key, old_ko text, old_en text, new_ko text, new_en text) on commit drop;
insert into w_ren values
  ('e1052d33-79d8-5c76-aed3-2e6d933d3916'::uuid, '도멘 샤를로팽 모레 생 드니', 'Domaine Charlopin Morey-Saint-Denis', '도멘 샤를로팽 티시에 모레 생 드니', 'Domaine Charlopin-Tissier Morey-Saint-Denis'),
  ('dfdd8b5d-b32f-5d10-b6f9-c416c9d6b1b2'::uuid, '에쉐조 그랑 크뤼', 'Echezeaux Grand Cru', '도멘 조르주 뮈네레 지부르 에쉐조 그랑 크뤼', 'Domaine Georges Mugneret-Gibourg Echezeaux Grand Cru'),
  ('b58d9d4f-de85-5069-8ced-a59d57748c85'::uuid, '부르고뉴 오뜨 꼬뜨 드 본 루즈', 'Bourgogne Hautes Cotes de Beaune Rouge', '도멘 플로랑스 숄레 부르고뉴 오뜨 꼬뜨 드 본 루즈', 'Domaine Florence Cholet Bourgogne Hautes Côtes de Beaune Rouge'),
  ('68cde6c8-b79c-5294-af93-e9d6e3df04b8'::uuid, '도멘 샤를로팽 모레 생 드니', 'Domaine Charlopin Morey Saint Denis', '도멘 필립 샤를로팽 빠리죠 모레 생 드니', 'Domaine Philippe Charlopin Parizot Morey-Saint-Denis'),
  ('88f461cb-d957-50f9-80de-06063b2162e6'::uuid, '데르또나', 'Derthona', '라 콜롬베라 데르또나', 'La Colombera Derthona'),
  ('bd156a3b-754d-5d19-847c-b82c08847d65'::uuid, '끌로 드 부조 그랑 크뤼', 'Clos de Vougeot Grand Cru', '르루 끌로 드 부조 그랑 크뤼', 'Leroux Clos de Vougeot Grand Cru'),
  ('99441705-ff73-5086-a70b-0f81d0fc3c16'::uuid, '부르고뉴 알리고떼', 'Bourgogne Aligote', '르루 부르고뉴 알리고떼', 'Leroux Bourgogne Aligoté'),
  ('1a06d090-6756-5495-bcc3-9d33cc13d83a'::uuid, '에쉐조 그랑 크뤼', 'Echezeaux Grand Cru', '르루 에쉐조 그랑 크뤼', 'Leroux Echezeaux Grand Cru'),
  ('3d5f1816-cd77-5cf2-a8be-ef934f04f9cb'::uuid, '부르고뉴 알리고떼', 'Bourgogne Aligote', '막심 크로테 부르고뉴 알리고떼', 'Maxime Crotet Bourgogne Aligoté'),
  ('81f13651-a793-52d8-b001-0023392f1ad6'::uuid, '브라운 까베르네 소비뇽', 'Braun Cabernet Sauvignon', '바인구트 브라운 까베르네 소비뇽', 'Weingut Braun Cabernet Sauvignon'),
  ('b93410f0-67c1-5976-af27-fc0763ac12a8'::uuid, '꼭똥 샤를마뉴 그랑 크뤼', 'Corton Charlemagne Grand Cru', '브루노 꼴랭 꼭똥 샤를마뉴 그랑 크뤼', 'Bruno Colin Corton Charlemagne Grand Cru'),
  ('fd0b348a-7dea-5f87-8c16-505946e51684'::uuid, '바따르 몽라셰 그랑 크뤼', 'Batard Montrachet Grand Cru', '브루노 꼴랭 바따르 몽라셰 그랑 크뤼', 'Bruno Colin Batard Montrachet Grand Cru'),
  ('50baef7a-33f8-54b0-97c8-1247e3459a30'::uuid, '부르고뉴 알리고떼', 'Bourgogne Aligote', '브루노 꼴랭 부르고뉴 알리고떼', 'Bruno Colin Bourgogne Aligoté'),
  ('b226a87a-aeff-5181-afdb-ed592eb8c723'::uuid, '샤또 마르시아스', 'Château Marsyas', '샤또 마르시아스 루즈', 'Château Marsyas Rouge'),
  ('757bb2c7-10cb-52e5-b387-6abf4118f766'::uuid, '샤또 마르시아스', 'Château Marsyas', '샤또 마르시아스 블랑', 'Château Marsyas Blanc'),
  ('a2702c80-b40f-5f3e-8fdb-e9fdd6266748'::uuid, '랑게 네비올로', 'Langhe Nebbiolo', '세라데나리 랑게 네비올로', 'Serradenari Langhe Nebbiolo'),
  ('e378f604-0fdd-521e-b801-337874981e82'::uuid, '랑게 네비올로', 'Langhe Nebbiolo', '소티마노 랑게 네비올로', 'Sottimano Langhe Nebbiolo'),
  ('515f617e-6755-5a84-93a5-e7160b00c6ad'::uuid, '꼬또 부르기뇽', 'Coteaux Bourguignons', '실뱅 모레 꼬또 부르기뇽', 'Sylvain Morey Coteaux Bourguignons'),
  ('c6c6ea21-f09d-58e1-8190-47073dd6243c'::uuid, '부르고뉴 알리고떼', 'Bourgogne Aligote', '실뱅 모레 부르고뉴 알리고떼', 'Sylvain Morey Bourgogne Aligoté'),
  ('b0ba4b55-f8d6-548c-a0cb-d8b36c13cedf'::uuid, '꼬또 부르기뇽', 'Coteaux Bourguignons', '실비 에스모냉 꼬또 부르기뇽', 'Sylvie Esmonin Coteaux Bourguignons'),
  ('de1bfe99-0616-5b7c-9964-6b3759aa1182'::uuid, '꼬뜨 드 뉘 빌라쥬', 'Cote de Nuits Villages', '실비 에스모냉 꼬뜨 드 뉘 빌라쥬', 'Sylvie Esmonin Cote de Nuits Villages'),
  ('d5ca1077-b6e0-5ba8-b184-81c2a527cdc3'::uuid, '꼬뜨 드 뉘 빌라쥬', 'Cote de Nuits Villages', '아르노 부에 꼬뜨 드 뉘 빌라쥬', 'Arnaud Boue Cote de Nuits Villages'),
  ('6a6f4251-6a29-5d9e-8685-a50f35c1c91d'::uuid, '버터컵 피노 누아', 'Buttercup Pinot Noir', '오닐 빈트너스 버터컵 피노 누아', 'O''Neill Vintners Buttercup Pinot Noir'),
  ('f5154195-b722-5fe4-a519-f80b287a6435'::uuid, '부르고뉴 오뜨 꼬뜨 드 본 루즈', 'Bourgogne Hautes Cotes de Beaune Rouge', '이자벨 방떼 보르네 부르고뉴 오뜨 꼬뜨 드 본 루즈', 'Isabelle Vantey Bornet Bourgogne Hautes Côtes de Beaune Rouge'),
  ('93bbea9d-e72d-51d4-b3ae-f1bfb7916af9'::uuid, '버터컵 피노 누아', 'Buttercup Pinot Noir', '잼 셀러즈 버터컵 피노 누아', 'JaM Cellars Buttercup Pinot Noir'),
  ('fb4ceb9f-8f53-5388-b11f-d60c0b9ab2ff'::uuid, '데르또나', 'Derthona', '클라우디오 마리오토 데르또나', 'Claudio Mariotto Derthona'),
  ('c3901958-fe56-57ef-bf50-703d3ce4381c'::uuid, '마르코비치 피노 누아', 'Markovíc Pinot Noir', '토미슬라프 마르코비치 피노 누아', 'Tomislav Marković Pinot Noir'),
  ('16c1a57d-840a-5760-9875-776f4ab0fa63'::uuid, '피치니 메모로 로쏘', 'Piccini Memoro Rosso Vintage', '피치니 메모로 빈티지', 'Piccini Memoro Vintage');

with parents as (
  update public.alcohol_items as i
  set name_ko = v.new_ko,
      name_en = v.new_en,
      other_names = (
        select coalesce(array_agg(distinct n), '{}')
        from unnest(coalesce(i.other_names, '{}') || array[v.old_ko, v.old_en]) as n
        where n is not null and n <> '' and n <> v.new_ko and n <> v.new_en
      ),
      updated_at = now()
  from w_ren v
  where i.id = v.id
    and i.name_ko = v.old_ko
    and i.name_en is not distinct from v.old_en
  returning i.id
)
update public.alcohol_items as c
set name_ko = v.new_ko || ' ' || c.vintage_year,
    name_en = case when c.name_en = v.old_en || ' ' || c.vintage_year then v.new_en || ' ' || c.vintage_year else c.name_en end,
    other_names = (
      select coalesce(array_agg(distinct n), '{}')
      from unnest(coalesce(c.other_names, '{}') || array[c.name_ko, c.name_en]) as n
      where n is not null and n <> '' and n <> v.new_ko || ' ' || c.vintage_year and n <> v.new_en || ' ' || c.vintage_year
    ),
    updated_at = now()
from parents p join w_ren v on v.id = p.id
where c.wine_item_id = p.id
  and c.vintage_year is not null
  and c.name_ko = v.old_ko || ' ' || c.vintage_year;
