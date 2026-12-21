-- 피트 세기(약한·중간·강한 피트 맥아): 위스키 병의 맥아를 얼마나 세게 피트 처리했는지, 그 병·그 제품 줄·
-- 한 가지 스타일만 만드는 증류소에 대해 확인된 것. 상세 화면의 피트 게이지와 맞는 술 판정이 이 값을 읽는다.
-- 독립 병입 병과 여러 세기를 만드는 증류소(브룩라디, 스프링뱅크 등)는 증류소 성향으로 세기를 알 수 없어 병에 적는다.
-- 근거: manual-import/fill-work/collect/2026-12-21_whisky_peat_strength/out_*.jsonl. 페이지에서 인용문을 다시 확인했고
-- (사이트가 막힌 곳은 에이전트가 페이지를 직접 읽은 것만), 5 ppm 아래의 '약한'은 뺐고, 증류소 단위 답은
-- 한 가지 스타일만 만드는 곳이면 사전의 증류소 값으로 맞췄다. 세기가 붙은 병에는 피트 처리 맥아도 붙이고,
-- 비피트로 확인된 병에는 비피트 맥아를 붙인다(헤이즐번 21년은 피트 처리 맥아가 잘못 붙어 있어 바꾼다).
-- 롱로우 18·21년과 카덴헤드 롱로우 23년은 입력에 없었지만 같은 제품 줄 문장(롱로우는 강한 피트)으로 붙인다.
set local lock_timeout = '5s';

-- An empty database (a fresh test run) has no whisky category yet; the term check
-- would refuse the rows there, so it is off for these writes there, as in unpeated_malt.
do $$
begin
  if not exists (
    select 1 from public.alcohol_categories where category_key = 'whisky' and is_active
  ) then
    alter table public.catalog_taxonomy disable trigger catalog_taxonomy_assignment_validate;
  end if;
end $$;

insert into public.catalog_taxonomy (
  term_type, term_key, label_ko, label_en, synonyms, parent_term_key,
  applicable_sections, metadata, taxonomy_version, sort_order, is_active
)
values
  ('process', 'lightly_peated_malt', '약한 피트 맥아', 'Lightly peated malt', array['lightly peated', '라이틀리 피티드']::text[], null,
   array['production']::text[],
   '{"applies_to_categories":["whisky"],"definition":"Malt peated lightly (stated as lightly peated, or under 15 ppm phenol) is documented for the product, its line or its distillery.","excludes_term_keys":["heavily_peated_malt","medium_peated_malt","unpeated_malt"],"kind_key":"preparation","process_stage":"preparation"}'::jsonb,
   '2.0.0', 26, true),
  ('process', 'medium_peated_malt', '중간 피트 맥아', 'Medium peated malt', array['medium peated', '미디엄 피티드']::text[], null,
   array['production']::text[],
   '{"applies_to_categories":["whisky"],"definition":"Malt peated to a medium level (stated as medium or moderately peated, or 15 to 34 ppm phenol) is documented for the product, its line or its distillery.","excludes_term_keys":["heavily_peated_malt","lightly_peated_malt","unpeated_malt"],"kind_key":"preparation","process_stage":"preparation"}'::jsonb,
   '2.0.0', 27, true),
  ('process', 'heavily_peated_malt', '강한 피트 맥아', 'Heavily peated malt', array['heavily peated', '헤빌리 피티드']::text[], null,
   array['production']::text[],
   '{"applies_to_categories":["whisky"],"definition":"Malt peated heavily (stated as heavily peated, or 35 ppm phenol and above) is documented for the product, its line or its distillery.","excludes_term_keys":["lightly_peated_malt","medium_peated_malt","unpeated_malt"],"kind_key":"preparation","process_stage":"preparation"}'::jsonb,
   '2.0.0', 28, true)
on conflict (term_type, term_key) do nothing;

update public.catalog_taxonomy
set metadata = jsonb_set(metadata, '{excludes_term_keys}',
      '["heavily_peated_malt","lightly_peated_malt","medium_peated_malt","peated_malt"]'::jsonb),
    updated_at = now()
where term_type = 'process' and term_key = 'unpeated_malt';

set constraints all immediate;
alter table public.catalog_taxonomy enable trigger catalog_taxonomy_assignment_validate;

-- heavy: 145병
update public.alcohol_items as i
set production_process_keys = array(
      select distinct k from unnest(i.production_process_keys || array['peated_malt', 'heavily_peated_malt']::text[]) as k
      order by k),
    updated_at = now()
from (values
  ('6dbe9114-aeba-51eb-b02f-35b08e2f3fc2'::uuid), -- XOP 라프로익 21년 아일라 싱글 몰트
  ('6d5810c0-a0c5-56cb-a304-5f51d5becc98'::uuid), -- 고든 앤 맥페일 디스커버리 레칙 12년
  ('c839c92c-4b1c-59b0-b4ab-6adee6986292'::uuid), -- 글렌터렛 피티드 에디션
  ('5b57dc6a-b063-5a48-8a6d-6c6834c34ace'::uuid), -- 기원 배치 4 피티드
  ('2ff32bea-f96a-5e3d-a797-60b22bf83911'::uuid), -- 기원 배치 4 피티드 캐스크 스트렝스
  ('ac9aa567-3fae-5b84-a161-90da73d59029'::uuid), -- 김창수 위스키 01
  ('8c9513fe-1225-5ee6-8ff1-9ec2aff03f50'::uuid), -- 달달 화투몰트 12월 비 인치파드 6년
  ('096c528e-66c4-563f-b65a-ddf3a0f00789'::uuid), -- 더 싱글 캐스크 2010 레다이그 11년 캐스크 스트렝스 가이아나 럼 배럴 피니시
  ('04128b0c-408a-5bb3-a417-7cfe833445b2'::uuid), -- 더 위스키 테일즈 피트-니스 #2 2015 쿨일라 11년
  ('cca56742-b23a-57f5-825f-3bafcfc2c47e'::uuid), -- 더글라스 랭 라프로익 싱글 캐스크 12년 아일라 싱글 몰트
  ('da224e05-ca3d-5c2a-bef1-289376af670f'::uuid), -- 던컨 테일러 라프로익 싱글 캐스크 싱글 몰트 아일라
  ('50e2dbd0-cd89-534b-b71f-cfd9b4d0b73d'::uuid), -- 던컨 테일러 옥타브 라프로익 2011 13년
  ('cfcba72a-026d-5b41-81cf-e3bf14d20e6e'::uuid), -- 던컨 테일러 옥타브 라프로익 싱글 몰트
  ('4386d72b-6c2b-5a06-a8da-1e4423e6754f'::uuid), -- 던컨 테일러 옥타브 부나하벤 셰리 캐스크 피티드 2014 10년
  ('d8aa7e14-e763-5b01-84ba-7c0d97a049d3'::uuid), -- 던컨 테일러 옥타브 부나하벤 피티드 싱글 캐스크 싱글 몰트
  ('cb0c76f5-d8f7-53cb-95ce-07529d379c53'::uuid), -- 라프로익 10년 아일라 싱글 몰트
  ('c822d343-45ca-548d-8a11-484f03991d77'::uuid), -- 레다이그 9년 보르도 레드 와인 캐스크 매추어드 싱글 몰트
  ('7d7704be-8275-56d1-bd70-e9934effadab'::uuid), -- 레다이그 헤브리디안 문 싱글 몰트
  ('0ffc440e-9403-5669-8bae-6adebe887f9d'::uuid), -- 레칙 10년
  ('5a7d5e38-5a76-50d4-a079-594cc9f7a93b'::uuid), -- 레칙 13년
  ('37ab76ed-60db-5a96-9260-7d6a0de4b35a'::uuid), -- 레칙 18년
  ('b69e5dae-b5f7-5fc1-b825-27cdb6c15670'::uuid), -- 레칙 싱클레어
  ('40f12514-d3d1-5285-a14c-d1b2c17cd5ba'::uuid), -- 로크로몬드 12년 인치몬
  ('65887e8d-508a-516a-9e0f-7be8d8551f8c'::uuid), -- 롱로우 100 프루프 릴리즈 2025
  ('591eee24-c7d7-5657-8b3b-a3578ab3c016'::uuid), -- 롱로우 12년 레드 피노 누아 캐스크
  ('7f1b3a28-26f9-5a83-96b8-6028429550f6'::uuid), -- 롱로우 15년 레드 피노 누아 캐스크
  ('578cc995-ef49-5b97-8f4b-f24bc90d61fe'::uuid), -- 롱로우 18년 리미티드 에디션
  ('4d0dc196-9aa0-53f5-a273-5c18c443ee81'::uuid), -- 롱로우 21년 싱글 몰트
  ('e6c98d82-8a39-5ba8-a7e0-397b3ebe89ba'::uuid), -- 롱로우 23년
  ('e2d7444f-38a2-52b2-b38b-85e85b8743ed'::uuid), -- 롱로우 피티드
  ('240c4fb9-f58a-5d0f-bb6d-2ab2747a9a06'::uuid), -- 마칼로니스 아일랜드 디스틸러리 더 피트 프로젝트 하비스트 코스트 싱글 몰트
  ('20440f02-ee13-5d72-966d-bdf14f94861e'::uuid), -- 맥카시 3년 오리건 싱글몰트 위스키
  ('50ef052f-74eb-5e68-bbfa-acaaed18b5ad'::uuid), -- 맥카시 6년 싱글몰트
  ('811725cf-9f08-5951-bbed-a48a9d8171d8'::uuid), -- 발레친 13년 캐스크 스트렝스 배치 1
  ('e184d4ae-e8e2-59c7-9943-d13cdf2c5a75'::uuid), -- 발레친 15년 마데이라
  ('235417e0-f16f-52b3-b686-d832852bba4c'::uuid), -- 발레친 19년 마데이라 캐스크 숙성
  ('c4fc8bd3-642a-5380-a3b8-f31a2df4c1db'::uuid), -- 발레친 SBCS 15년
  ('657ac506-c449-55a2-934b-9b18adf41f4d'::uuid), -- 발레친 에드라두어 10년
  ('36ef9bd5-c7b9-5240-ad68-5849c2cb1b03'::uuid), -- 발레친 에드라두어 14년 그랜드 아로마 럼 캐스크
  ('484983d5-0f64-5f3b-9228-11ef977f44b7'::uuid), -- 발레친 에드라두어 18년 배치 2
  ('85832562-b088-5449-95a2-40b5331e3830'::uuid), -- 발레친 에드라두어 20년
  ('3fbf42e1-7232-598d-a9ef-8f4690d85709'::uuid), -- 발레친 에드라두어 20년 캐스크 스트렝스
  ('7e31c37f-c512-5ee3-ad85-b9be223bcd64'::uuid), -- 발레친 에드라두어 SFTC 11년
  ('d5a0ce96-0443-51e3-807c-befd16c31e6a'::uuid), -- 발레친 에드라두어 에스에프티씨 10년
  ('0dfef04d-3a53-5995-8bcf-8b442521341f'::uuid), -- 발레친 캐스크 스트렝스 18년 하이랜드 싱글 몰트
  ('637ed464-96d8-55df-8ae4-d295358f7b0d'::uuid), -- 발레친 헤비리 피티드 10년 하이랜드 싱글 몰트
  ('fd964d83-7843-54a2-9afa-75d1da43b13e'::uuid), -- 벤리악 10년 큐리오시타스
  ('d6a9d9ed-7a15-5469-ae0d-24ad6ae9b928'::uuid), -- 벤리악 피티드 캐스크 스트렝스 배치 1
  ('eac31e7d-5509-5a45-b885-25af5c7481d1'::uuid), -- 벤리악 피티드 캐스크 스트렝스 배치 2
  ('3846b780-48ad-5a41-9d8e-4764189c2d60'::uuid), -- 브룩라디 옥토모어 15.1
  ('36dfa161-63ab-58aa-aa99-88c7bb0d97bb'::uuid), -- 브룩라디 포트 샬롯 아일라 2014 피티드 싱글 몰트
  ('6571a296-2d0c-5c43-9b1e-b9aa521ae33a'::uuid), -- 브룩라디 포트샬롯 10년
  ('1144d363-1599-599d-ac16-5064c80dbf2f'::uuid), -- 브룩라디 포트샬롯 OLC:01
  ('e4c637c4-c28c-596f-9752-0e06c5ba1fee'::uuid), -- 사마롤리 1997 라프로익 25년 마그니피코
  ('ac63aedd-750c-532b-9f2a-ec72fea1b3c9'::uuid), -- 사부로마루 싱글몰트 3 여황제
  ('135423e1-e29e-559e-972e-ff1d32d3aac6'::uuid), -- 사부로마루 싱글몰트 3 여황제 캐스크 스트렝스
  ('8364c1d9-99a8-5b28-b4b9-8ff1542365e8'::uuid), -- 사부로마루 싱글몰트 4 황제
  ('075f6b9a-b102-5ace-ad25-4e88a6173850'::uuid), -- 사부로마루 싱글몰트 6 연인
  ('9e2adfb1-7c90-54bf-9b7b-049d10159eaf'::uuid), -- 사부로마루 싱글몰트 6 연인 캐스크 스트렝스
  ('3858fb72-f038-526d-a9e2-4e4e79683d17'::uuid), -- 사부로마루 싱글몰트 7 전차
  ('66ea22d0-9566-5d90-a0f8-74d37b8ee704'::uuid), -- 사부로마루 싱글몰트 8 스트렝스
  ('99f2e50d-8e16-5504-a2b1-059aed899de9'::uuid), -- 시그나토리 2013 부나하벤 스토이샤 11년 이비스코 디캔터
  ('716d6438-28ce-510b-ad36-4ed0d4c68ff4'::uuid), -- 시그나토리 2014 부나하벤 스토이샤 10년 #61 100 프루프
  ('972160da-45fe-5ba4-890b-a8cc70bc547f'::uuid), -- 시그나토리 라프로익 25년 시밍턴스 초이스 아일라 싱글 몰트
  ('4924ae1f-eeaa-592e-96bb-9f124033a3b7'::uuid), -- 시그나토리 레다이그 2020 100 프루프 헤비리 피티드 싱글 몰트
  ('10877011-5529-5973-94e9-e4b62254e1b5'::uuid), -- 시그나토리 벤 네비스 하일랜드 싱글 몰트 피티드
  ('7cd886b2-7342-5e40-8b91-99019dbbce1c'::uuid), -- 시그나토리 빈티지 라프로익 2000 시밍턴스 초이스 올로로소 벗 싱글 캐스크 아일라 싱글 몰트
  ('55548ae5-8406-5c4d-ae6a-0566a087bccd'::uuid), -- 시그나토리 빈티지 스타오이샤 10년 부나하벤 헤비리 피티드 100 프루프 아일라 싱글 몰트
  ('2927d530-3053-5510-bab4-dda75e64275a'::uuid), -- 시그나토리 시밍턴스 초이스 레다이그 2005 퍼스트 필 올로로소 하일랜드 싱글 몰트
  ('7d245f83-2f47-59c4-b3ef-9a1e9d75ca67'::uuid), -- 씨. 덜리 2005 로크로몬드 인치파드 17년
  ('635f9113-9cf7-5ea5-a3e6-dde174e7abbd'::uuid), -- 아르모릭 윤 엘레 싱글 몰트 브르통 피티드
  ('78f8311b-ffcd-5328-9024-41f4b936e1d1'::uuid), -- 아케시 리슌
  ('9e7d2b92-20b3-5c53-b26e-ea43c5ab4f03'::uuid), -- 아케시 하쿠로
  ('577c9025-c358-5a75-b182-47e14454bcd4'::uuid), -- 아티스 레다이그 2007 엘엠디더블유
  ('f79911dd-8315-59dc-b11a-f0fe07a21330'::uuid), -- 엘스번 엠퍼러스웨이 임페리얼 어베이
  ('0669ab3d-80c6-5dd1-85b8-90b074053667'::uuid), -- 옥토모어 07.1 에디션
  ('11c66457-76bb-5e1b-baa7-de5e312d7582'::uuid), -- 옥토모어 07.3 에디션
  ('57f82424-2277-57ba-86b2-93b5bd287396'::uuid), -- 옥토모어 07.4
  ('226af39c-3463-5bcf-aa82-58dc56d317af'::uuid), -- 옥토모어 10.3 에디션
  ('5fb32fae-6771-5603-9abe-3b73ccf3433a'::uuid), -- 옥토모어 10.4 에디션
  ('093e64f9-1181-5fdd-887a-b9d1bc8efd9d'::uuid), -- 옥토모어 10년 4번째 에디션
  ('5867ef06-750e-53f7-a1c6-c041221d0ac7'::uuid), -- 옥토모어 12.1
  ('32bbf678-c7ab-5585-a0cf-dd91673cd71b'::uuid), -- 옥토모어 12.2
  ('08ecf9ac-0444-59e6-889d-ce0cd6476029'::uuid), -- 옥토모어 13.1
  ('4c063b19-2c67-5a2a-b62d-4b4270b1f8c1'::uuid), -- 옥토모어 13.2
  ('28c14fe9-fa19-53e5-b053-cb696e99aba0'::uuid), -- 옥토모어 13.3 에디션
  ('4ce22e6e-a46a-5c31-a391-77437504bc18'::uuid), -- 옥토모어 14.1
  ('6c2cc40c-f2e6-54d5-aff7-5bac2af2a5fe'::uuid), -- 옥토모어 14.2 에디션
  ('60d8a143-04e6-535c-9f3b-f534d9d16224'::uuid), -- 옥토모어 14.3
  ('26587dbe-2164-5edd-b7a0-29741dfd0dd8'::uuid), -- 옥토모어 14.4
  ('5f1afb20-8712-56f2-baca-173b5f322c94'::uuid), -- 옥토모어 15.2
  ('eed321cd-1c12-5c31-b1d2-acc6c0359843'::uuid), -- 옥토모어 15.3 에디션
  ('5ace77e8-9c57-5a2f-bacb-bdaafa85e2ef'::uuid), -- 옥토모어 16.1
  ('7b1af5b1-443e-5c71-ae6e-bb478b6da91f'::uuid), -- 옥토모어 16.2 에디션
  ('709501ce-cb26-5252-87a9-0c8a7d9f873e'::uuid), -- 옥토모어 16.3 에디션
  ('4c307901-2e87-59c8-9459-e4b617ad377d'::uuid), -- 옥토모어 16.4
  ('397295be-1508-5e02-9571-b5cf5198db02'::uuid), -- 옥토모어 17.1 에디션
  ('416f226b-94aa-57a1-a7b9-ebcde4e46b8a'::uuid), -- 옥토모어 17.2
  ('1fee9204-1ac2-5c12-8acd-ed731cae9c39'::uuid), -- 옥토모어 17.3 에디션
  ('65509fbb-141d-53ea-b66a-fb64aec13812'::uuid), -- 옥토모어 3년 10.4
  ('c2b2bdbb-4636-5c3e-a29a-3324075a389e'::uuid), -- 옥토모어 5년 06.1
  ('88f88da9-68fd-5ff7-a9fd-8aca2eb9fef0'::uuid), -- 옥토모어 5년 07.1
  ('6acd275f-4fc7-5b7d-95be-06260e0205ae'::uuid), -- 옥토모어 5년 07.2
  ('dcf75121-75be-5198-82c5-e54f0d130c29'::uuid), -- 옥토모어 5년 07.3
  ('aa1483d0-9c66-5607-b3c9-aa0c3cdb6f2c'::uuid), -- 옥토모어 5년 09.2
  ('7353f0f8-ff2e-5fed-8238-16db4e31ddc6'::uuid), -- 옥토모어 5년 11.1
  ('675f1dea-8905-5958-b946-0675008ff793'::uuid), -- 옥토모어 5년 12.3
  ('70b3356a-0ede-5c49-b53d-e4803a2f7bbf'::uuid), -- 옥토모어 5년 13.3
  ('850812c4-5aa0-5a64-ad91-75406b6e4137'::uuid), -- 옥토모어 5년 13.4
  ('b2357b1b-5856-55d4-aeb1-187b1132340a'::uuid), -- 옥토모어 5년 14.2
  ('c13492d5-2af5-533c-a590-a10b7cf1c0f5'::uuid), -- 옥토모어 5년 15.3
  ('b656ab00-a03e-5bdb-830c-bc4bd2cd08e3'::uuid), -- 옥토모어 5년 16.2
  ('c2521346-6883-594c-95d8-61124f056b85'::uuid), -- 옥토모어 5년 16.3
  ('c663d39b-b2be-5af1-a5b9-cbd3feedcaf1'::uuid), -- 옥토모어 5년 17.1
  ('933d02e5-aa0f-5837-ab08-1a0ccb09117f'::uuid), -- 옥토모어 5년 17.3
  ('9d7a6cf0-535c-5b15-9725-06f747fbfcf4'::uuid), -- 옥토모어 6년 10.3
  ('a98e2879-de3c-5848-a787-8954e267fe86'::uuid), -- 옥토모어 8년 08.1
  ('05145874-f918-5ad8-bd50-97bf9fb3cc6c'::uuid), -- 올드 파티큘러 레다이그 21년 캐스크 스트렝스
  ('58696c2c-5a26-50f5-8afb-ecf1b8558eb2'::uuid), -- 올드 파티큘러 레다익 15년 하이랜드 싱글 몰트
  ('7ee558b8-4ee0-5328-811f-c86734a0101f'::uuid), -- 올드 파티큘러 미드나잇 시리즈 부나하벤 무안 18년 아일라 싱글 몰트 싱글 캐스크
  ('a9859fb7-0a10-503f-9769-faa167ed6da6'::uuid), -- 위스키내비 십이지신도 오 2009 크로프텐기어 16년
  ('abf3ab45-adfc-5d9c-b85f-9ea9d70f7a96'::uuid), -- 위스키내비 일러스트레이션 #3 토파즈 2001 레다이그 25년
  ('f576d66f-b69e-5fd9-bf0a-5c6b14ec2591'::uuid), -- 위스키내비 크로프텐기어 15년 2022 코리안 에디션
  ('ddb46347-2877-5c50-aaaa-676d36a58b33'::uuid), -- 인치데어니 킨글래시 더블 매쳐드 싱글 몰트
  ('c17a8089-626c-5e23-967b-2c10f8a82376'::uuid), -- 일리악
  ('5be094e1-59ef-5e61-af62-399bb4d95047'::uuid), -- 일리악 캐스크 스트렝스
  ('135a989c-4783-5aa0-b4b5-ab7ee1e95f2b'::uuid), -- 잉글리쉬 싱글몰트 위스키 스모키
  ('cd1ced27-a95e-5ece-9b0f-38c3582b59b5'::uuid), -- 제임스 에디 2015 라프로익 10년 리필 배럴
  ('a2547664-23b8-53e9-bc7a-2f0a0aa1e0fc'::uuid), -- 카덴헤드 롱로우 23년
  ('8787e216-02a3-5f80-8ff5-2124ecded092'::uuid), -- 카올 일라 아일라 싱글 몰트 10년 버번 캐스크 더 골든 컷 컬렉션
  ('1b9920f5-7557-5f8c-924a-e511b255814c'::uuid), -- 콜렉시용 지티네레르 발레친 12년 몽바지악 2013
  ('591bf984-38da-5a59-b7c1-7d6f5f106b43'::uuid), -- 킬커란 HP 배치 12 캠벨타운 싱글 몰트
  ('b524301b-148e-5208-9c6f-40adbfa806bc'::uuid), -- 토라벡 알트 글린 더 레거시 시리즈 싱글 몰트
  ('7ce07fa0-e71b-525c-8a61-e75f76591eaa'::uuid), -- 토라벡 크녹 나 모인 더 레거시 시리즈 하이랜드 싱글 몰트
  ('3fb5e52f-5e7d-535b-b388-0c899dce4fcb'::uuid), -- 틸링 블랙핏츠
  ('cf2b6a63-13a3-5904-80f6-781bf5fd22b9'::uuid), -- 틸링 블랙핏츠 빅 스모크 캐스크 스트렝스
  ('bf13c35b-49c1-5de1-bf8c-af969cb2e814'::uuid), -- 포트 애스케이그 8년
  ('89362f53-d9de-5930-beac-9d11c68c795b'::uuid), -- 포트샬롯 7년 MRC : 01
  ('a9a4ca99-97dd-5cb2-9922-c1d895d8e694'::uuid), -- 포트샬롯 8년 아일라 발리 2013
  ('72c7608f-6e2a-5211-b1e0-7cd43fe6d266'::uuid), -- 포트샬롯 9년 PMC : 01
  ('6ee11fe3-8bf5-5dfa-a232-cac4cc3b681d'::uuid), -- 포트샬롯 아일라 발리 2012
  ('05b6e5d9-7e60-5537-8d21-1e134b920713'::uuid), -- 포트샬롯 아일라 발리 2014
  ('98628738-770e-5359-a2db-b2d959ad86db'::uuid), -- 피츠 비스트 싱글 몰트
  ('6efdf8a0-ffb2-5aa3-8f2a-45ce067868f8'::uuid), -- 하이코스트 실렌 밀스 01 피티드 셰리 아메리칸 오크 싱글 몰트 위스키
  ('03926307-3da5-527c-a268-60402de6990d'::uuid)  -- 하이코스트 티머
) as v(id)
where i.id = v.id
  and not i.production_process_keys && array['unpeated_malt', 'heavily_peated_malt']::text[];

-- medium: 69병
update public.alcohol_items as i
set production_process_keys = array(
      select distinct k from unnest(i.production_process_keys || array['peated_malt', 'medium_peated_malt']::text[]) as k
      order by k),
    updated_at = now()
from (values
  ('0205dd71-91ae-5640-a218-e5277e10cb95'::uuid), -- TWA 하이랜드 파크 8년 김과장 에디션 #03
  ('1814711a-effe-52f3-ba9e-e60b613a046c'::uuid), -- XOP 보모어 25년
  ('73fe6507-3208-5c6d-a3f5-b533a981eaf8'::uuid), -- 고든 앤 맥페일 코노세어 초이스 2008 쿨일라 13년 캐스크 스트렝스
  ('0079f558-92f0-5a48-b2da-edfbb5b94e6a'::uuid), -- 고든 앤 맥페일 코노세어 초이스 2009 쿨일라 13년
  ('589b7e2e-13ee-519f-b5cc-0b8b4c642134'::uuid), -- 고든 앤 맥페일 코노세어 초이스 2010 쿨일라 사시까이아 12년
  ('26be0411-38de-5476-9712-042e04351dd9'::uuid), -- 글렌글라사 토파
  ('37b9f689-aae0-52c0-9ee8-791d2c3fc1e7'::uuid), -- 더글라스 랭 카올 일라 12년 아일라 싱글 몰트
  ('6e1c7f5a-67c6-5e9c-b26d-e757121df086'::uuid), -- 던컨 테일러 싱글 캐스크 2009 쿨일라 14년
  ('e2ad9ed5-dfa1-5087-a57f-eedbc4918ff1'::uuid), -- 드램모어 카올 일라 1st 필 올로로소 호그스헤드 캐스크 No. 310159 아일라 싱글 몰트
  ('96f69a17-6bc2-5b83-8564-ebf0a3b106de'::uuid), -- 드램모어 카올 일라 아일라 싱글 몰트
  ('f1296399-e1d1-5c9e-baea-c5e7e373413d'::uuid), -- 마르스 더 YA #02 피티드 블렌디드 몰트 위스키
  ('a71572a7-4e01-526d-ac2f-7ae428d9035d'::uuid), -- 막탈라 마라 캐스크 스트렝스
  ('7191f255-7ea8-5620-9ab9-2d2a2e9f8488'::uuid), -- 블랙애더 로우 캐스크 아드모어 싱글 캐스크 2008년 바이 달달
  ('39314987-9590-5169-8180-7fa63eaec4b5'::uuid), -- 블랙애더 로우 캐스크 아드모어 싱글 캐스크 2010년 바이 달달
  ('05ad9d06-acc0-5c89-8fc7-d5155c641a12'::uuid), -- 블랙애더 로우 캐스크 쿨일라 2012 9년
  ('714ea8ed-b5f4-5db5-a70b-1ffa3911c505'::uuid), -- 산시바 쿨일라 16년
  ('0ce789c5-d481-5ef1-a851-4d21eb96554e'::uuid), -- 스펜서 콜링스 50주년 쿨일라
  ('e6e0d2a4-9277-5b8d-b7bb-c5193abacf00'::uuid), -- 스프링뱅크 10년
  ('b234af34-9e74-5514-bc3c-52cbce5c27de'::uuid), -- 스프링뱅크 10년 로컬발리 바이얼
  ('4f1aaf79-955b-5758-8b33-94e667239e8d'::uuid), -- 스프링뱅크 10년 로컬발리 버번 캐스크
  ('67ee6606-b5ad-56b6-b717-94e8556d1676'::uuid), -- 스프링뱅크 10년 로컬발리 올로로쏘 셰리
  ('edcde2be-e6ef-5934-89ee-396d04182972'::uuid), -- 스프링뱅크 10년 셰리 우드 PX 캐스크
  ('ffa893f5-520f-5df7-95c0-87346403fd75'::uuid), -- 스프링뱅크 10년 아몬티야도
  ('9f0f5b5f-5a15-580e-99c8-188ec7a28817'::uuid), -- 스프링뱅크 10년 팔로 코르타도
  ('9c0ee267-1462-5936-8b1f-3557559cc87f'::uuid), -- 스프링뱅크 10년 피노 캐스크
  ('2089a7a8-8d66-5ba8-b282-48f24c98beaf'::uuid), -- 스프링뱅크 12년 캐스크 스트렝스
  ('26020371-86ec-5bdd-9e5f-72d169ddfdea'::uuid), -- 스프링뱅크 15년
  ('a587705e-6acb-5019-8069-37dfc3ec6ba2'::uuid), -- 스프링뱅크 15년 럼 캐스크
  ('91009809-892b-5c96-a5b7-daa10c35e457'::uuid), -- 스프링뱅크 17년 마데이라 우드
  ('131e5be8-1310-5584-aeeb-edc762a6d22a'::uuid), -- 스프링뱅크 17년 셰리 우드
  ('f375a237-bc9b-5345-a5a9-3031435fc94f'::uuid), -- 스프링뱅크 18년
  ('e1fe0a85-e978-5200-ac8e-21d074fb2093'::uuid), -- 스프링뱅크 1994 빈티지 캠벨타운 싱글 몰트
  ('719e5b50-7eac-5276-b174-5a32cc71928c'::uuid), -- 스프링뱅크 21년
  ('f9b513e9-238c-551c-8512-ab4f0d9b22db'::uuid), -- 스프링뱅크 25년
  ('307b1ed3-da08-5891-9ff3-6755f3a31249'::uuid), -- 스프링뱅크 30년
  ('b5eb885e-8d0d-516d-8fa5-bd20bc599453'::uuid), -- 스프링뱅크 31년 빈티지 1994
  ('82dc3d4b-40b7-5412-99b7-71631b5a3d8c'::uuid), -- 스프링뱅크 5년 100 프루프
  ('388ba270-4b1c-58ab-b945-cf714cc8e6e3'::uuid), -- 스프링뱅크 로컬 발리 10년 캠벨타운 싱글 몰트
  ('07fc34f6-f5aa-5344-b2ef-a7ecac27725c'::uuid), -- 스프링뱅크 로컬 발리 캐스크 스트렝스 13년 캠벨타운 싱글 몰트
  ('37222d77-2b6f-547f-bb19-d6233104ff81'::uuid), -- 시그나토리 100 프루프 컬렉션 아드모어 2nd 필 버번 하일랜드 싱글 몰트
  ('ee787f82-2c85-5526-b91d-c2919e308bff'::uuid), -- 시그나토리 2007 쿨일라 17년 캐스크 스트렝스 #3
  ('71f3af58-75ec-5c94-94ca-39242d1c0218'::uuid), -- 시그나토리 2015 쿨일라 9년 100 프루프
  ('8cb9b606-a99f-5b19-b01f-439718c15e7c'::uuid), -- 시그나토리 2016 쿨일라 10년 UCF
  ('e6fc1d94-9b08-56c3-a39f-a8ca327ea447'::uuid), -- 시그나토리 빈티지 아드모어 100 프루프 2011 2nd 필 올로로소 하일랜드 싱글 몰트
  ('0fde0607-59dd-5e5d-8ac9-0723b03701c9'::uuid), -- 시그나토리 빈티지 카올 일라 100 프루프 2013 1st 필 올로로소 아일라 싱글 몰트
  ('0d335e4f-c126-53c3-a044-696732da499a'::uuid), -- 시그나토리 카올 일라 2012 100 프루프 올로로소 앤드 호그스헤드 리필 아일라 싱글 몰트
  ('3d9945b0-b971-55fd-8c4e-01063293005b'::uuid), -- 시그나토리 카올 일라 2015 퍼스트 필 올로로소 앤드 버번 아일라 싱글 몰트
  ('11d51126-f6bb-5f18-b9d0-f5f7fc20b15d'::uuid), -- 시그나토리 카올일라 다크 셰리 캐스크 스트렝스 컬렉션 16년 아일라 싱글 몰트
  ('64740e86-a2fa-55de-8915-57e57d891fd3'::uuid), -- 시그나토리 카올일라 스몰 배치 퍼스트 필 올로로소 앤드 호그스헤드 10년 아일라 싱글 몰트
  ('0ba0002c-5b97-5736-9f73-1f4e5e6c7a0b'::uuid), -- 시그나토리 카올일라 언칠필터드 컬렉션 11년 아일라 싱글 몰트
  ('5752e0ab-7ddc-5ba8-8c6e-6d289bab64eb'::uuid), -- 시그나토리 카올일라 캐스크 스트렝스 컬렉션 14년 아일라 싱글 몰트
  ('4a20fcea-e2d6-5ef5-9fdb-067d8ed5701d'::uuid), -- 시그너토리 빈티지 아드모어 14년 100프루프 #62
  ('833b2a42-a01b-521c-9b66-012ce4cccdd9'::uuid), -- 아드나머칸 피티드 버번 싱글 캐스크 하이랜드 싱글 몰트
  ('ba4edac5-c5f9-56e8-8108-cecceeedc33f'::uuid), -- 암룻 피티드 인디언
  ('42ef52b7-8ab2-5680-a9a4-3f5ab43febfa'::uuid), -- 암룻 피티드 인디언 캐스크 스트렝스
  ('24018a20-83ee-5bbf-b5ef-876a30989980'::uuid), -- 엘리먼츠 오브 아일라 CL14
  ('849e5707-98e8-5bfd-8842-8f6cf2ae9882'::uuid), -- 올드 파티큘러 쿨 일라 12년 아일라 싱글 몰트
  ('fee7104d-e6ee-5525-aed1-0de857b77f60'::uuid), -- 위스키내비 김창수 초이스 #1 아드모어
  ('c02a43ae-4c0e-5adf-bdc4-7be7f2cea88b'::uuid), -- 위스키내비 십이지신 유 2012 쿨일라 14년
  ('8d7fe65d-8bd6-5d13-9cf0-af8e992c6b38'::uuid), -- 위스키내비 한국세시 추석 쿨일라 2014 12년
  ('fbac6859-97c7-5349-8b53-7bdc80367cd0'::uuid), -- 카덴헤드 아드모어 11년
  ('80e138c7-e067-54f2-a22c-107c8ea4b40c'::uuid), -- 쿠퍼스 초이스 2008 쿨일라 14년
  ('99ea41df-2be5-5ab7-8b09-c009188338b1'::uuid), -- 테에렌펠리 사부 싱글 몰트
  ('2053bd9d-28f7-51df-93fe-12dbff7730d8'::uuid), -- 테에렌펠리 팔로 피티드 셰리 싱글 몰트
  ('152c5c4d-b647-5e8c-a0d7-f8ca89a558ba'::uuid), -- 페이블 클래니어드 챕터 1 아일라 싱글 몰트 싱글 캐스크 카올 일라
  ('cbaf250b-c7d4-59c4-beed-7c769287cb83'::uuid), -- 폴 존 인디안 싱글 몰트 위스키 피티드 셀렉트 캐스크
  ('4f98630a-44d1-502f-a596-430c44bea506'::uuid), -- 폴존 볼드
  ('2b2e81d2-95a0-5a64-86a3-33a2119c10a2'::uuid), -- 폴존 피티드 클래식 셀렉트 캐스크
  ('e830626b-f828-5344-ac5c-db26b1905c11'::uuid)  -- 핀 톰슨 2009 아드모어 14년
) as v(id)
where i.id = v.id
  and not i.production_process_keys && array['unpeated_malt', 'medium_peated_malt']::text[];

-- light: 50병
update public.alcohol_items as i
set production_process_keys = array(
      select distinct k from unnest(i.production_process_keys || array['peated_malt', 'lightly_peated_malt']::text[]) as k
      order by k),
    updated_at = now()
from (values
  ('c382c99e-c276-5eef-83d5-f40deab6c6b8'::uuid), -- 고든 앤 맥페일 하이랜드 파크 싱글 몰트
  ('a9fd32d9-ea77-57b0-a9a7-e21f6917a299'::uuid), -- 글렌레어드 12년
  ('180f7f97-e071-5da6-9a9d-0a4798c2dfed'::uuid), -- 더 배드 나 하클라흐 하이랜드 싱글 몰트 스카치 위스키
  ('78a59830-ab9e-5b48-ae52-796016072547'::uuid), -- 더 위스키 에이전시 오케스트라 #1 바이올린 아드모어 11년
  ('40350309-02cc-5638-9976-32c4cb7cc9cf'::uuid), -- 더 위스키 테일즈 시즌 2 샤론 아드모어 8년
  ('80bfa656-6ce4-5e0e-b548-03876a8bf1e0'::uuid), -- 더글라스 랭 하이랜드 파크 XOP 25년 캐스크 스트렝스 하이랜드 싱글 몰트
  ('7cac6244-9555-54cf-82d3-a33c119dffcc'::uuid), -- 던컨 테일러 옥타브 아드모어 피티드 싱글 몰트
  ('7db2fe80-d8f6-59c8-abf3-c16a2a638df0'::uuid), -- 던컨 테일러 옥타브 하이랜드 파크 싱글 몰트
  ('2cb1ddce-89a7-57ae-9eea-a43cb1bf16a9'::uuid), -- 던컨 테일러 하이랜드 파크 싱글 캐스크 싱글 몰트 하이랜드
  ('8ccd2baf-45ad-5b84-bc06-a823f6f8d804'::uuid), -- 라세이 던카나 셰리
  ('ad567b82-39b0-565f-b576-1b82c3fc3982'::uuid), -- 라세이 드램
  ('707761ae-64ec-5f3d-815f-c9be44e8cc42'::uuid), -- 라세이 마르살라 캐스크
  ('46fefe89-a5b4-5ba3-9782-3122163f27ef'::uuid), -- 라세이 섬 싱글 몰트 위스키
  ('e2edc0a2-b25e-5f10-a492-b73bf19a8e6b'::uuid), -- 라세이 싱글몰트 배치 1
  ('39d8254c-8493-53ab-9ac1-4620b919e876'::uuid), -- 라세이 싱글몰트 배치 2
  ('a3ed0d4b-d3c3-5465-93c8-105c3b11c1bb'::uuid), -- 라세이 싱글몰트 위스키 배치 3 R-01.1
  ('8833e7d9-29c0-5282-991f-1e4ede1ce4a3'::uuid), -- 라세이 싱글몰트 위스키 배치 4 R-02.1
  ('40c874ae-cf63-55b4-9bad-3af37e5750de'::uuid), -- 라세이 친커핀
  ('6be7f0fe-9644-5f63-a506-f8819c9db89a'::uuid), -- 로크로몬드 클랜스만
  ('cba987cb-1a83-5083-a9ca-4ae8fa5e79a7'::uuid), -- 마르스 이와이 트레디션
  ('9c6698cd-0de6-567e-8222-aa9dfa0f1c9b'::uuid), -- 마르스 츠누키 2026
  ('1ac5393a-22ee-5c56-9cdf-a8833fffaf52'::uuid), -- 마르스 코마가타케 에디션 2023 싱글 몰트 위스키
  ('58027176-9d31-521c-ad4d-0c6e8c17a2a7'::uuid), -- 밀크앤허니 엘리먼츠 피티드 싱글몰트 위스키
  ('029bbbfe-5ca9-522d-97ec-c5b12998c423'::uuid), -- 벤로막 피트 스모크 스페이사이드 스카치 싱글 몰트
  ('c2b2f1f5-aebf-5755-9b70-f23c1180fa39'::uuid), -- 산토리 토키 블랙
  ('ee4510d2-9a74-53a1-be85-b51adcc44074'::uuid), -- 시그나토리 2010 오크니 HP 14년 100 프루프
  ('9252668d-7495-5600-b5c4-c1718c106d3f'::uuid), -- 시그나토리 노칸두 2008 캐스크 스트렝스 퍼스트 필 PX 스페이 밸리 싱글 몰트
  ('46c47814-f9a3-5f76-a44a-248b00b46814'::uuid), -- 시그나토리 노칸두 2010 캐스크 스트렝스 시리즈 1st 필 올로로소 싱글 몰트
  ('dc668026-9068-5058-91c9-e9e5463db812'::uuid), -- 시그나토리 오크니 HP 2011 100 프루프 1st 필 셰리 하일랜드 싱글 몰트
  ('4092350d-1b61-513c-861b-3cf7ff198e4a'::uuid), -- 시그나토리 오크니 HP 2011 14년 #71 100 프루프 위스키
  ('e9d6cf86-94f1-5b9e-b477-ad4a410af05c'::uuid), -- 시그나토리 오크니 싱글 몰트 HP 2011 100 프루프 1st 필 아몬티야도 피니시 하일랜드
  ('bd3ce636-75f8-5eea-b2a7-a457ad7dc697'::uuid), -- 아일 오브 라세이 둔 카나 하이랜드 싱글 몰트
  ('fe637dc2-2612-517a-a2c9-12bf700516d4'::uuid), -- 아일 오브 라세이 캐스크 스트렝스 하이랜드 싱글 몰트
  ('f326c5c0-cc99-5880-b959-047dc13b9a80'::uuid), -- 아케시 쇼만
  ('4f284325-25e8-5865-bc2c-655bf0f796b7'::uuid), -- 아케시 케이칫수
  ('7aea0e48-871f-58d3-aaa8-9fb9d4e944ee'::uuid), -- 암룻 LMDW 라이틀리 피티드 엑스-버번
  ('07908b6a-c613-508e-babf-67a2c589a699'::uuid), -- 오반 디스틸러스 에디션 하이랜드 싱글 몰트
  ('4d739193-4e7e-5d8c-8974-4e46ce58070a'::uuid), -- 울프번 몰벤
  ('e613fd1b-10c4-56ee-98c4-9e6cb3bb36d3'::uuid), -- 코네마라 피티드
  ('17cfa347-d037-5684-9b5e-e749dc526e97'::uuid), -- 쿠 보칸 럼캐스크 12년
  ('2a1ea39f-26e9-5257-aea7-e7915740f22c'::uuid), -- 쿠 보칸 시그니처
  ('5ebc986e-cd98-5d14-b7e1-25e65c2ab372'::uuid), -- 크라비 12년
  ('6d831d17-9346-5d5a-9a6c-2fadb03ba2b1'::uuid), -- 킬커란 15년 캠벨타운 싱글 몰트
  ('08cf1655-5d34-5af7-9e6e-c4edc2288cb4'::uuid), -- 킬커란 8년 캐스크 스트렝스 싱글 몰트
  ('d769a39a-ab88-5a5d-8b51-e30a7ddc4030'::uuid), -- 테에렌펠리 카스키 싱글 몰트
  ('1c0e3ac8-ab17-5b47-ad83-8aabc14c0d33'::uuid), -- 테에렌펠리 쿨로 7년 싱글 몰트
  ('fc1f367f-e8c1-54ff-88d3-5674d303a1f4'::uuid), -- 토마틴 쿠 보칸 크리에이션 넘버 2 싱글 몰트
  ('f3e35dd7-fdb8-5fc4-8959-becc2718e5d5'::uuid), -- 토마틴 하이랜드 싱글 몰트 쿠 보칸 12년
  ('1e8c61d7-c2c5-5412-be82-21167772801c'::uuid), -- 핀 톰슨 2016 하이랜드 파크 8년
  ('cb4153aa-e2b7-5d62-b886-3b4ca6958f66'::uuid)  -- 하이코스트 오로라
) as v(id)
where i.id = v.id
  and not i.production_process_keys && array['unpeated_malt', 'lightly_peated_malt']::text[];

-- none: 34병
update public.alcohol_items as i
set production_process_keys = array_remove(i.production_process_keys, 'peated_malt') || array['unpeated_malt']::text[],
    updated_at = now()
from (values
  ('08e5672c-eab9-5526-8cad-b6cd18d5c0ab'::uuid), -- LMDW 아티스트 #9 브룩라디 25년 1990 방혜자 에디션
  ('46b47f09-ba92-510a-ae52-ec578cc6b406'::uuid), -- 고든 앤 맥페일 프라이빗 컬렉션 1975 롱몬 46년 #21602801
  ('1fc1266f-cbe9-51ec-a659-b782156066bb'::uuid), -- 글렌파클라스 105 캐스크 스트렝스 하이랜드 싱글 몰트
  ('becc9cf0-2a74-5330-95b6-e0cda440e2be'::uuid), -- 글렌파클라스 1998 하이랜드 싱글 몰트
  ('0c149577-56e4-5332-9e24-bffc9551c1e8'::uuid), -- 달달 화투몰트 10월 단풍 로얄브라클라 12년
  ('4f761539-d6cd-54d1-8713-d14429e248c4'::uuid), -- 달달 화투몰트 5월 에디션 로얄 브라클라 12년
  ('de1a1d9c-80f4-549d-8e01-6854c4bd4b3f'::uuid), -- 더 위스키 블루스 2009 맥더프 16년
  ('a547a463-822a-5b81-a654-6c1b9f3be3f2'::uuid), -- 던컨 테일러 로얄 브라클라 2011 13년
  ('4c329e76-2cb8-589a-b237-0fc62d1d6fd0'::uuid), -- 던컨 테일러 옥타브 브라클라 하이랜드 싱글 몰트
  ('70810cf5-5b29-55b7-ae9c-34ba1deab60a'::uuid), -- 던컨 테일러 옥타브 브라클라 하이랜드 싱글 캐스크 싱글 몰트
  ('2e17a838-4850-53ae-8533-bd8aba1d0288'::uuid), -- 던컨 테일러 옥타브 크레이겔라키 싱글 몰트
  ('467ca987-3bf0-5ba6-8015-4f9de6adca39'::uuid), -- 던컨 테일러 옥타브 프리미엄 더 글렌그란트 31년
  ('2150235f-18c2-56c5-ace1-bd8959ee0b0c'::uuid), -- 로크로몬드 올로로소 셰리 캐스크
  ('3ea5af3a-2c7f-5247-b852-4e8e140dcafc'::uuid), -- 마칼로니 나 브래이크 싱글 몰트
  ('79bc70e1-6e98-4786-abb1-41a323eafc9d'::uuid), -- 브룩라디 8년 아일라 발리 2012
  ('58f112e5-d6c9-48dc-a8ca-553f131b9ced'::uuid), -- 브룩라디 아일라 발리 2013
  ('e855c8ff-cfd7-5465-a654-0ee87a061bb0'::uuid), -- 시그나토리 100 프루프 11년 로열 브라클라 2014 퍼스트 필 올로로소 앤드 버번 배럴스 하일랜드
  ('5ef2bbf2-eb0e-54d0-96a1-4c6cd899d896'::uuid), -- 시그나토리 100 프루프 엑셉셔널 크레이겔라키 퍼스트 필 올로로소 스페이 밸리 싱글 몰트
  ('20a2a881-6f74-599a-9df2-b73055373b00'::uuid), -- 시그나토리 100 프루프 컬렉션 크레이겔라키 2011 1st 필 PX 스페이사이드 싱글 몰트
  ('ea965b95-d5f8-5c6e-a919-bae02bd4e5d1'::uuid), -- 시그나토리 2012 부나하벤 9년 캐스크 스트렝스
  ('a29eb51f-00f1-5aac-8ff1-a350bfcedfc7'::uuid), -- 시그나토리 2014 로얄 브라클라 10년 스몰 배치 #17
  ('b9a94e69-fa02-5b19-b76a-922621968aee'::uuid), -- 시그나토리 2014 크라이겔라키 10년 100 프루프
  ('1c04e540-897e-5011-bdd9-7d05fe7e3630'::uuid), -- 시그나토리 2016 부나하벤 8년 100 프루프
  ('8ad3e4ab-ffab-58ce-898d-4d1d0945cb1b'::uuid), -- 시그나토리 더 스몰 배치 컬렉션 글렌알라키 11년 스페이사이드 싱글 몰트
  ('215d22ef-8216-5c69-820f-d4e967c26a39'::uuid), -- 시그나토리 크레이겔라키 2009 캐스크 스트렝스 퍼스트 필 마데이라 스페이 밸리 싱글 몰트
  ('9b2f8f5b-e8e1-54db-bd62-79fdb46ca75e'::uuid), -- 시그나토리 크레이겔라키 캐스크 스트렝스 컬렉션 11년 스페이 밸리 싱글 몰트
  ('74e2e375-e8d4-5003-bec7-d6db440d9f5d'::uuid), -- 아일 오브 아란 더 보시 싱글 몰트
  ('c1985826-3399-5563-ad28-0913ad4bcadb'::uuid), -- 올드 파티큘러 로열 브랙라 12년 하이랜드 싱글 몰트
  ('79dd4a64-809e-5e97-946e-e1b57e162a30'::uuid), -- 올드 파티큘러 카두 캐스크 스트렝스 시리즈 스페이사이드 싱글 몰트
  ('3618df57-90b1-52b1-a0b8-0f442fdfbaad'::uuid), -- 위스키내비 영등날 로얄 브라클라
  ('b1c3971b-318b-5043-92af-d7869dbc2b56'::uuid), -- 카덴헤드 2009 인치고어 14년
  ('52b10d27-f862-5238-9e50-84943aa763e1'::uuid), -- 쿠퍼스 초이스 2011 달유인 11년 포트우드 피니시
  ('a11f2dcb-f310-5402-8282-2d7abec20ab8'::uuid), -- 핀 톰슨 2013 크라이겔라키 11년
  ('9ece28bb-641e-5681-a333-06c1e0b67178'::uuid)  -- 헤이즐번 21년
) as v(id)
where i.id = v.id
  and not i.production_process_keys && array['unpeated_malt', 'lightly_peated_malt', 'medium_peated_malt', 'heavily_peated_malt']::text[];
