-- Each 주종 keeps 20 popular bottles per price band (user, 2026-12-20). Lists
-- longer than 20 keep their first 20; short ones take the bottles below,
-- picked on 2026-12-20 by web search among the bottles sold in Korea whose
-- collected (not estimated) price falls in the band, after the bottles
-- already listed. 사케 10만원 이상 stays short: no more bottles in it had a
-- page saying they are known.
set local lock_timeout = '5s';

delete from public.price_band_drinks listed
using (
  select d.alcohol_item_id,
         row_number() over (partition by i.alcohol_category_id, d.band_key order by d.sort_order) as place
  from public.price_band_drinks d
  join public.alcohol_items i on i.id = d.alcohol_item_id
) ranked
where listed.alcohol_item_id = ranked.alcohol_item_id and ranked.place > 20;

insert into public.price_band_drinks (alcohol_item_id, band_key, sort_order)
select added.alcohol_item_id, added.band_key,
       coalesce((
         select max(d.sort_order)
         from public.price_band_drinks d
         join public.alcohol_items di on di.id = d.alcohol_item_id
         where di.alcohol_category_id = item.alcohol_category_id and d.band_key = added.band_key
       ), 0) + added.place
from (values
  ('4b0648ff-60f1-5ec1-b903-afeb7af4c4b1'::uuid, 'wine', '5to10', 1), -- 로버트 몬다비 나파 밸리 까베르네 소비뇽
  ('5517224a-910e-559c-871b-c49d81f42663'::uuid, 'wine', '5to10', 2), -- 몬테스 알파 시라
  ('548118f0-ac9c-55e0-b83e-226823542c69'::uuid, 'wine', '5to10', 3), -- 빌라 안티노리 로쏘 IGT
  ('9a581696-1765-5d67-8624-baa7e727ccfa'::uuid, 'wine', '30to100', 1), -- 테누타 산 귀도 사시카이아
  ('3cf8ca52-14ed-5509-b230-7c4e4f4683c1'::uuid, 'wine', '30to100', 2), -- 루이 로드레 크리스탈
  ('6e11a5cb-ab10-5e69-a1c8-c383fb7b5728'::uuid, 'wine', '30to100', 3), -- 베가 시실리아 우니코
  ('e35fe536-7f40-5055-9ed8-fceacf6c4fef'::uuid, 'wine', '30to100', 4), -- 펜폴즈 빈 707 까베르네 소비뇽
  ('ffe364a3-9362-55e9-a7d7-1871455812cb'::uuid, 'wine', '30to100', 5), -- 르 쁘띠 무똥 드 무똥 로칠드
  ('8c94326f-1934-5079-b1f5-4d64c138cfc2'::uuid, 'wine', '30to100', 6), -- 까뤼아드 드 라피트
  ('597cdfd7-6ece-5219-a3ad-1d92fe5dcdbb'::uuid, 'wine', '30to100', 7), -- 안티노리 솔라이아
  ('c32a57c5-946f-5d33-975e-e6c1164965da'::uuid, 'wine', '100plus', 1), -- 샤또 페트뤼스
  ('2e898bf9-1a12-5d22-9155-5692666658d5'::uuid, 'wine', '100plus', 2), -- 펜폴즈 그랜지
  ('9e3c1ad8-9d73-523a-b4a8-e36acab2f77d'::uuid, 'wine', '100plus', 3), -- 샤또 디켐 소테른
  ('d0b04a37-e873-58ae-8aeb-6bf1f4c95bd2'::uuid, 'wine', '100plus', 4), -- 스크리밍 이글 까베르네 소비뇽
  ('6fc507d3-4e00-5e00-9808-f71a50601ab7'::uuid, 'wine', '100plus', 5), -- 베가 시실리아 우니코 리제르바 에스페샬
  ('088a61d3-1f13-55ff-870e-dc4bd214d04e'::uuid, 'wine', '100plus', 6), -- 샹파뉴 살롱 블랑 드 블랑 브뤼 르 메닐 그랑 크뤼
  ('83e505b9-2637-53dc-9ec3-d80c6469cedc'::uuid, 'wine', '100plus', 7), -- 샤또 오존
  ('15f5b714-9852-5dba-9210-af47a110c4ff'::uuid, 'wine', '100plus', 8), -- 도멘 르로이 로마네 생 비방 그랑 크뤼
  ('6f3c7074-85d3-5e2f-a8fc-5dbd0c967276'::uuid, 'wine', '100plus', 9), -- 할란 이스테이트 더 메이든
  ('b6d7e5f7-e3f0-53c1-84da-48789af24e88'::uuid, 'wine', '100plus', 10), -- 가야 바르바레스코
  ('c4561e9c-7bd0-5fa3-85d5-bbe7b10ec92c'::uuid, 'wine', '100plus', 11), -- 크룩 그랑 뀌베 169
  ('9c7a3853-bcde-5d2e-a865-0ce723200f9f'::uuid, 'wine', '100plus', 12), -- 샤또 하야스 샤또네프 뒤 빠쁘 레제르베
  ('0eca1d7a-c48f-5c21-8df2-b1236235af32'::uuid, 'whisky', '100plus', 1), -- 히비키 21년 100주년 에디션
  ('0c2ffde3-a5f0-521f-9a26-782f013ea37c'::uuid, 'whisky', '100plus', 2), -- 야마자키 18년 미즈나라 캐스크
  ('ad086e2e-16c0-5c6a-938a-92ec405e33e0'::uuid, 'whisky', '100plus', 3), -- 맥캘란 M 디캔터 릴리즈 2022
  ('84bcd84f-5946-536c-b53c-2282be0b4010'::uuid, 'whisky', '100plus', 4), -- 발렌타인 30년 캐스크
  ('df40133b-6a11-5a4a-8f0a-88a125038997'::uuid, 'whisky', '100plus', 5), -- 달모어 25년
  ('23cae2c5-f0dc-5206-8e21-a9151a927714'::uuid, 'whisky', '100plus', 6), -- 로얄살루트 62 건 살루트
  ('b01e4dac-1401-591b-9cb5-e575f74685c4'::uuid, 'whisky', '100plus', 7), -- 발베니 30년
  ('e7232f7b-4e24-54a7-adfd-b06a415e933c'::uuid, 'whisky', '100plus', 8), -- 글렌파클라스 30년
  ('ca7164e6-452f-59ff-ba54-aec4e18286f8'::uuid, 'whisky', '100plus', 9), -- 맥캘란 30년 파인 오크
  ('797ffac4-6ce9-532b-a18f-a71e9a80c0f6'::uuid, 'sake', '10plus', 1), -- 쿠보타 센신 준마이 다이긴죠
  ('ecaf1c9b-221e-5ac2-815d-a9660039a894'::uuid, 'sake', '10plus', 2), -- 아카부 준마이 다이긴죠
  ('e45a05a2-9897-531c-b8f9-33c187091eb0'::uuid, 'sake', '10plus', 3), -- 아카부 준마이 다이긴죠 긴긴가
  ('fbf1321d-5389-5072-9341-7738fdd673bd'::uuid, 'sake', '10plus', 4), -- 아카부 고쿠죠노 키레 준마이 다이긴죠 나마
  ('c8126aea-1041-5f0d-aa01-020bbf922a03'::uuid, 'sake', '10plus', 5), -- 히로키 준마이 다이긴죠
  ('bcbd420d-d911-50c9-bfd0-20e5b15b7ceb'::uuid, 'sake', '10plus', 6), -- 스이게이 준마이 다이긴죠 쇼
  ('fe2653de-7d38-5f33-9c0d-c56d905c81b7'::uuid, 'sake', '10plus', 7), -- 코쿠류 × 우주형제 콜라보 아상블라주 아토
  ('7b5b4e9c-6cf5-5559-a2e2-263c49914d47'::uuid, 'sake', '10plus', 8), -- 시치켄 스파클링 모리노카나데
  ('82038bde-9511-5d90-9aa2-816bf90e3bd4'::uuid, 'sake', '10plus', 9), -- 본 고쿠히조 다이긴죠
  ('e3ab19fc-7af6-52da-b193-279b1a4672b3'::uuid, 'korean_traditional', 'lt1', 1), -- 국순당 생 백세주
  ('e6d3fe8a-ea87-5b64-ab4b-ff183a87d4f4'::uuid, 'korean_traditional', 'lt1', 2), -- 이강주 19
  ('741a5a82-d0ef-5862-83af-6a0fc746be91'::uuid, 'korean_traditional', 'lt1', 3), -- 명인 안동소주 35
  ('eddafea6-92c0-5c2c-9ec0-1ea562d7c0ed'::uuid, 'korean_traditional', 'lt1', 4), -- 매취순
  ('5e6d5c5b-a312-5ddc-9045-3f3803f3b604'::uuid, 'korean_traditional', 'lt1', 5), -- 선운 복분자주 레드
  ('418ca9da-1cc0-518b-b25d-5782b5f2cfe9'::uuid, 'korean_traditional', 'lt1', 6), -- 김포특주
  ('08ff9a90-40bc-54ad-8ef3-d7eff76fa3bd'::uuid, 'korean_traditional', 'lt1', 7), -- 빙탄복
  ('95ef0865-da4a-5fb7-8290-359fcee18864'::uuid, 'korean_traditional', 'lt1', 8), -- 심술 12
  ('1dd80cc0-53c6-55da-95bd-7a089517e905'::uuid, 'korean_traditional', 'lt1', 9), -- 백련 미스티
  ('f339d095-7817-5944-bdec-7066b2d26cf5'::uuid, 'korean_traditional', '3plus', 1), -- 문배술 천향
  ('dee0249e-5465-5f9f-95c5-b828b5b7182d'::uuid, 'korean_traditional', '3plus', 2), -- 한산 소곡주 천상문
  ('378cf0f8-3ef1-5254-9275-5a7c6b14a888'::uuid, 'korean_traditional', '3plus', 3), -- 민속주 안동소주 양반탈
  ('eb2030e4-6f4b-5b37-b184-3116aca6a945'::uuid, 'korean_traditional', '3plus', 4) -- 느린 마을 옹기 막걸리
) as added (alcohol_item_id, kind, band_key, place)
join public.alcohol_items item on item.id = added.alcohol_item_id
join public.alcohol_categories category
  on category.id = item.alcohol_category_id and category.category_key = added.kind
where item.publish_status = 'published'
on conflict (alcohol_item_id) do nothing;
