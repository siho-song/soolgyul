-- The web visitor's first look at 내게 맞는 술 찾기: under the card just made,
-- the visitor picks a price band and is shown the three bottles of that
-- band's list that fit the one record best. Each 주종 keeps a list of popular
-- bottles per band, picked by web search on 2026-12-19 among the bottles
-- whose posted price falls in the band. The bands and their words are the
-- taste-fit function's; the bottles are kept here, so a list changes
-- without a new app or function.
set local lock_timeout = '5s';

create table public.price_band_drinks (
  alcohol_item_id uuid primary key references public.alcohol_items (id) on delete cascade,
  band_key text not null check (band_key ~ '^[a-z0-9]{1,12}$'),
  sort_order integer not null
);
alter table public.price_band_drinks enable row level security;
revoke all on table public.price_band_drinks from public, anon, authenticated;
grant all on table public.price_band_drinks to service_role;

-- The lists as picked on 2026-12-19. A bottle this database does not have
-- is left out.
insert into public.price_band_drinks (alcohol_item_id, band_key, sort_order)
select listed.alcohol_item_id, listed.band_key, listed.sort_order
from (values
  ('44b27297-6f77-522a-886e-64d859402dfa'::uuid, 'lt3', 1), -- wine 쿵 푸 걸 리슬링
  ('6f33670e-0a2d-5c6b-9965-6f22d272efa8'::uuid, 'lt3', 2), -- wine 앨런 스콧 말보로 소비뇽 블랑
  ('0c3667e2-f87f-5452-aca6-e40ce51b8526'::uuid, 'lt3', 3), -- wine 군트럼 리슬링
  ('5509d7f3-2a95-5216-88b8-60c83b5398b8'::uuid, 'lt3', 4), -- wine 푸나무 소비뇽 블랑
  ('d6737506-ed97-54a9-9e83-b5b3b30a1977'::uuid, 'lt3', 5), -- wine 라파우라 스프링스 클래식 소비뇽 블랑
  ('915a7a03-d011-56b8-893b-3bf615dd6a30'::uuid, 'lt3', 6), -- wine 서브미션 까베르네 소비뇽
  ('3b5c425a-533b-5699-9b5d-c840fbb65177'::uuid, 'lt3', 7), -- wine 코노 소비뇽 블랑
  ('5cc552fa-ec9a-50d1-863a-002072209e66'::uuid, 'lt3', 8), -- wine 펠릭스 솔리스 킹핀 레드
  ('08f516ec-6206-5ace-a218-d8b52d35aa25'::uuid, 'lt3', 9), -- wine 마이 펫 소비뇽 블랑
  ('f39b5bcb-a19e-5c84-84f7-c94e124947c8'::uuid, 'lt3', 10), -- wine 롱반 리저브 까베르네 소비뇽
  ('d8d0d8b6-940f-5e20-8ac0-f135d11a257f'::uuid, 'lt3', 11), -- wine 린드만 빈 50 쉬라즈
  ('42e4e981-b39c-5545-bf90-76288def09b4'::uuid, 'lt3', 12), -- wine G7 까베르네 소비뇽
  ('76f9560e-5303-5b37-907d-87737e86ca2c'::uuid, 'lt3', 13), -- wine 페데리코 파테니나 까바 브뤼
  ('50c6c9ac-efae-5a61-a4fa-212fc2215b2a'::uuid, 'lt3', 14), -- wine 콘차이 토로 까시예로 델 디아블로 까베르네 소비뇽
  ('cf1d053b-68e1-5cbd-bf27-fb6ac6d02875'::uuid, 'lt3', 15), -- wine 보테르 그랑 파씨오네 로쏘
  ('2c2213aa-668e-504d-930e-8c4528505232'::uuid, 'lt3', 16), -- wine 블루넌 리슬링
  ('bb7511a5-6d00-5520-ae64-e454af1ad596'::uuid, 'lt3', 17), -- wine 간치아 피노 디 피노 브뤼
  ('f22ea3f1-41ef-5633-82d4-c44548d282cf'::uuid, 'lt3', 18), -- wine 스톤 베이 쇼비뇽 블랑
  ('0cbbe694-fae3-5855-a5fd-e3942b12a03c'::uuid, 'lt3', 19), -- wine 인비보 소비뇽 블랑
  ('cb0c49e8-cccb-5951-9d30-1bcfff3dbf40'::uuid, 'lt3', 20), -- wine 배비치 블랙 라벨 말보로 소비뇽 블랑
  ('8e74ce7d-ff93-5e19-b2a7-7744eabe1693'::uuid, 'lt3', 21), -- wine 몬테스 클래식 샤르도네
  ('860fc9e1-6856-5d0e-9331-daa8206ea74c'::uuid, 'lt3', 22), -- wine 마르께스 데 까사 콘차 샤르도네
  ('71c6584d-0e01-546a-886d-0904ccaf81f2'::uuid, 'lt3', 23), -- wine 산타 헬레나 버라이어탈 까베르네 소비뇽
  ('e76e0ee0-8965-5845-bd25-4db3a8237e8a'::uuid, 'lt3', 24), -- wine 브라운 브라더스 문스트록 모스카토
  ('48aef5f0-416b-5fb2-853d-2ccfa16f6e69'::uuid, '3to5', 1), -- wine 투핸즈 엔젤스 쉐어
  ('8aa8d0b3-9a8b-5a11-85bf-60c708707b54'::uuid, '3to5', 2), -- wine 산 마르짜노 신퀀타 콜레지오네
  ('ba84d19c-7584-52b7-8ac3-f5ccc40fdf0b'::uuid, '3to5', 3), -- wine 산 페드로 시데랄
  ('fc5db0d2-31dc-5bf6-8988-5426e3d3fe01'::uuid, '3to5', 4), -- wine 위스퍼링 엔젤 꼬뜨 드 프로방스 로제
  ('3d7a4d7c-0e35-5ae6-b0e1-f8202e56235a'::uuid, '3to5', 5), -- wine 샤또 기봉 레드
  ('b19d03a0-237e-5b42-b05d-770337d8824b'::uuid, '3to5', 6), -- wine 카멜 로드 몬테레이 피노 누아
  ('904feb76-2cb1-5bf0-80f7-2de86f773fee'::uuid, '3to5', 7), -- wine 러시안 잭 소비뇽 블랑
  ('bb9c158d-f071-5bdf-b973-fe0629964813'::uuid, '3to5', 8), -- wine 브레드 앤 버터 피노 누아
  ('2aeadbec-ec52-54af-b59a-15a55a85aa85'::uuid, '3to5', 9), -- wine 1865 셀렉티드 빈야드 까베르네 소비뇽
  ('b19dfb47-2f50-5033-a0a4-07f7e905c94b'::uuid, '3to5', 10), -- wine 카를로 사니 수수마니엘로
  ('de775197-8232-526e-99c5-75125b309808'::uuid, '3to5', 11), -- wine 간치아 모스카토 다스티
  ('db30d623-c0af-5e47-babe-4aa258b0c448'::uuid, '3to5', 12), -- wine 오이스터 베이 소비뇽 블랑
  ('4a54125b-9f7f-5038-8f61-a6f930c5f4a8'::uuid, '3to5', 13), -- wine 샤또 생 미쉘 콜럼비아 밸리 리슬링
  ('4168464b-d6de-5c47-a318-79166a96a882'::uuid, '3to5', 14), -- wine 루이 자도 샤블리
  ('63e8fee4-67aa-5b7b-a73a-e4cad5455796'::uuid, '3to5', 15), -- wine 토브렉 우드커터스 쉬라즈
  ('f7d54529-e7c7-5712-a227-2166c4fd66b0'::uuid, '3to5', 16), -- wine 루이스 M. 마티니 소노마 카운티 까베르네 소비뇽
  ('bfe1b929-2b69-5dfd-bd08-1a630f3305de'::uuid, '3to5', 17), -- wine 덕혼 디코이 메를로
  ('595cdd0c-b063-531b-ad9b-c8b9d2109fb6'::uuid, '3to5', 18), -- wine 투 핸즈 와인즈 브레이브 페이시스 그르나슈 - 무르베드르 - 쉬라즈
  ('ce416d68-f6d8-58b7-9390-986357b2f133'::uuid, '3to5', 19), -- wine 플라네타 멘피 샤르도네
  ('590960d0-45e9-5e26-86f6-11af9b8fffd9'::uuid, '3to5', 20), -- wine 반피 로사 리갈
  ('617e4e09-bf35-5a8b-91dd-13c725951c6b'::uuid, '3to5', 21), -- wine 후베 이 깜프스 카바 그란 레세르바 브뤼 나투레 레세르바 데 라 파밀리아
  ('eb26923a-2273-5b0b-b752-53fdb4552bd8'::uuid, '3to5', 22), -- wine 슐로스 고벨스버그 그뤼너 펠트리너
  ('bb779e07-2803-51b7-9cb5-d2dce73cbc55'::uuid, '3to5', 23), -- wine 아쿠아마린 소비뇽 블랑
  ('f9b781be-e038-5a3d-a887-332e506c7289'::uuid, '3to5', 24), -- wine 샤또 생 미쉘 콜럼비아 밸리 까베르네 소비뇽
  ('61b3417b-cb5f-56c7-84a0-2ebeaeae0f83'::uuid, '5to10', 1), -- wine 클라우디 베이 소비뇽 블랑
  ('908ea426-3cee-5d7e-913e-afe9282d7368'::uuid, '5to10', 2), -- wine 투핸즈 엔젤스 셰어 쉬라즈
  ('abae0dd4-0fcb-5807-adc0-c817965e1b4a'::uuid, '5to10', 3), -- wine 텍스트북 나파 까베르네 소비뇽
  ('ef50cb45-f2bc-5d64-872b-6e0f4485d156'::uuid, '5to10', 4), -- wine 트라피체 브로켈 말벡
  ('51f1e1db-0fe9-55d0-b404-6a9254a0201d'::uuid, '5to10', 5), -- wine 클라우디 베이 샤르도네
  ('c3312634-de62-521d-bbdd-5c68b0ff2e7b'::uuid, '5to10', 6), -- wine 모엣 & 샹동 임페리얼
  ('6885683f-ab38-53e4-b1ef-6b22ffa8b7ea'::uuid, '5to10', 7), -- wine 캔달 잭슨 빈트너스 리저브 샤르도네
  ('6ed0094e-6150-5400-81dc-c408373261dc'::uuid, '5to10', 8), -- wine 앙드레 끌루에 실버 브뤼 나튀르
  ('9ea7efad-1456-5055-adc7-24d35e8ac5fd'::uuid, '5to10', 9), -- wine 아이언스톤 로다이 메를로
  ('0c6461fd-36a1-5ec1-89f1-56a4683c0950'::uuid, '5to10', 10), -- wine 장 로롱 꼬뜨 뒤 론 라 갈레티에르
  ('de12d06c-aea0-59a2-b0f2-4731b2514720'::uuid, '5to10', 11), -- wine 가이서픽 알렉산더 밸리 까베르네 소비뇽
  ('24534a5d-83fd-53d9-87b7-c0d20e8b9df8'::uuid, '5to10', 12), -- wine 마투아 말보로 소비뇽 블랑
  ('16eb27a1-3463-5431-979b-a4bd458376f4'::uuid, '5to10', 13), -- wine 클라우디 베이 피노 누아
  ('0fc4095d-411f-513e-b62e-e25456d3dc50'::uuid, '5to10', 14), -- wine 윌리엄 페브르 샤블리
  ('a40dbcf4-731b-5257-844c-590c63f23980'::uuid, '5to10', 15), -- wine 파밀리아 토레스 마스 라 플라나 까베르네 소비뇽
  ('df3d2d1d-5460-54c0-8289-34ae3bd1a81d'::uuid, '5to10', 16), -- wine 다렌버그 데드 암 쉬라즈
  ('613e1a23-7c56-501a-94c6-0b52aaf10714'::uuid, '5to10', 17), -- wine 샤또 드 생 콤 코트 뒤 론 레 되 알비옹
  ('9f28c43f-4b85-567f-af1e-4c6dce419abb'::uuid, '10to30', 1), -- wine 샤또 탈보
  ('4bae8e0c-fcd6-58c8-b7fa-cc7dd2cd9f9a'::uuid, '10to30', 2), -- wine 몬테스 알파 엠
  ('4c1edf6e-8d1a-50c6-ba4c-871a18619262'::uuid, '10to30', 3), -- wine 페리에 주에 그랑 브뤼
  ('12a47fb6-5552-557d-8850-5f3ab8fc9b44'::uuid, '10to30', 4), -- wine 뵈브 클리코 옐로우 라벨 브뤼
  ('affad211-70f8-5205-9d3d-a76033f624d2'::uuid, '10to30', 5), -- wine 카스텔로 반피 브루넬로 디 몬탈치노
  ('9e9f4bf2-047e-522f-873f-92f98054af31'::uuid, '10to30', 6), -- wine 루이 로드레 콜렉시옹 246 샴페인
  ('a8f588d5-d4e3-5ad1-b682-940348f0210f'::uuid, '10to30', 7), -- wine 오린 스위프트 팔레르모
  ('fd9b3288-a66e-5373-9ae5-47e7e1500054'::uuid, '10to30', 8), -- wine 비비 그라츠 테스타마타
  ('43f6a709-f839-501f-bf22-299539b02811'::uuid, '10to30', 9), -- wine 쿠네 임페리얼 리오하 그란 리제르바
  ('a3f667ea-7bb4-5319-b672-f39b45d3b154'::uuid, '10to30', 10), -- wine 테 코코 소비뇽 블랑
  ('e81ca41c-cd84-514f-abad-2ecca8e75e95'::uuid, '10to30', 11), -- wine 피에르 지라르댕 뱅 드 프랑스 샤도네이 레 소제트
  ('d11a41ca-05b9-5b74-acaf-6f130a8f7382'::uuid, '10to30', 12), -- wine 클라랑스 딜롱 클라랑델 빼싹-레오냥
  ('8f433f3e-795f-5b27-8357-634361c5ac99'::uuid, '10to30', 13), -- wine 슈레이더 더블 다이아몬드 까베르네 소비뇽
  ('e5d7c16c-512f-5cb7-b205-b5779c6ed84d'::uuid, '10to30', 14), -- wine 세냐 아콩카구아 밸리
  ('762bc41a-ab89-562e-a010-2d009edd833a'::uuid, '10to30', 15), -- wine 멈 그랑 꼬르동
  ('04b6160d-2a9e-5f2e-936d-357edd154e14'::uuid, '10to30', 16), -- wine 빌까르 살몽 르 로제 엑스트라 브뤼
  ('fb4458e9-18fa-59df-9015-45eefa1733e2'::uuid, '10to30', 17), -- wine 찰스 하이직 브뤼 리저브
  ('62c5c993-b622-5e90-8c32-97b4051f8177'::uuid, '10to30', 18), -- wine 오스틴 호프 까베르네 소비뇽
  ('f0d35b22-c280-5382-9b07-2dd7d68c669d'::uuid, '10to30', 19), -- wine 샤또 몬텔레나 나파 밸리 샤르도네
  ('16e94801-2077-54fe-9268-9eb106ba0e88'::uuid, '10to30', 20), -- wine 미래 빈야드 피노누아
  ('84b5ac13-7b06-56b8-814d-8fd7843014e0'::uuid, '10to30', 21), -- wine 드라피에 브뤼 나튀르 피노 누아 제로 도자주
  ('696950ea-e644-5e5f-9867-eace03ed69bc'::uuid, '10to30', 22), -- wine 파 니엔테 포스트 앤 빔 나파 밸리 까베르네 소비뇽
  ('21f6fee3-3fc8-5ea2-a118-b6e0fe985fc9'::uuid, '30to100', 1), -- wine 오퍼스 원
  ('81cb9125-a263-5091-bf4e-fb35b44ea1c4'::uuid, '30to100', 2), -- wine 돔 페리뇽
  ('f1125116-ba94-52b7-9e32-a52dfd8bdef7'::uuid, '30to100', 3), -- wine 볼랭저 라 그랑 아네 브뤼
  ('b2943da3-b64d-5ab5-85c8-9c8fa2b4ea1c'::uuid, '30to100', 4), -- wine 파이퍼 하이직 레어
  ('d320ca1e-35ba-58ea-a43c-6e034012d234'::uuid, '30to100', 5), -- wine 크룩 그랑 뀌베
  ('9f317d91-de28-5809-a8db-cf5d786780cc'::uuid, '30to100', 6), -- wine 페리에 주에 벨 에포크
  ('4f890cfb-bc73-5e91-8270-1b7434998ed3'::uuid, '30to100', 7), -- wine 파 니엔테 나파 밸리 까베르네 소비뇽
  ('6c939b6c-b137-5730-b127-29a32e813ace'::uuid, '30to100', 8), -- wine 케이머스 스페셜 셀렉션 까베르네 소비뇽
  ('d5f40168-0d03-51db-8fe4-be76e3ddd821'::uuid, '30to100', 9), -- wine 볼랭저 R.D.
  ('c9b9d3a6-4dd2-5584-a932-797ee9742e2f'::uuid, '30to100', 10), -- wine 페리에 주에 벨 에포크 로제
  ('f476c1f5-7f45-59d5-ae64-547f6b408153'::uuid, '30to100', 11), -- wine 돔 페리뇽 로제
  ('f6033559-c362-5adf-9a71-bd7844aab32d'::uuid, '30to100', 12), -- wine 샤또 꼬스 데스뚜르넬
  ('a547c895-4084-5ddd-8a7e-7b00154d68b3'::uuid, '30to100', 13), -- wine 샤또 피작
  ('71cd8307-2da2-508a-a2fd-babf75d1fa61'::uuid, '100plus', 1), -- wine 샤또 마고
  ('9720c59e-7d47-567e-b1d7-5230d217b29f'::uuid, '100plus', 2), -- wine 샤또 라뚜르
  ('65955500-bd9c-5552-adbd-dc47ee153ba6'::uuid, '100plus', 3), -- wine 샤또 오브리옹
  ('3577cab5-d4c9-5a9d-b943-b3eb0fff3cb5'::uuid, '100plus', 4), -- wine 샤또 라피트 로칠드
  ('fb23ec00-a29c-57b6-ad80-1676f34ffaa4'::uuid, '100plus', 5), -- wine 할란 이스테이트
  ('140fc091-2669-5ddb-96f6-96d34f98dd7d'::uuid, '100plus', 6), -- wine 아르망 루쏘 샹베르땅 그랑 크뤼
  ('d3f72b12-7019-5712-84d6-f5389c5497e2'::uuid, '100plus', 7), -- wine 크룩 끌로 뒤 메닐 블랑 드 블랑 브뤼
  ('8b90c953-7872-5829-afd9-68fe96111cea'::uuid, '100plus', 8), -- wine 크룩 끌로 담보네
  ('30167385-737f-521d-a3af-4d4efd36b321'::uuid, 'lt5', 1), -- whisky 에반 윌리엄스 블랙
  ('0665a855-b695-5200-a2a9-b11af8af5f7d'::uuid, 'lt5', 2), -- whisky 더 페이머스 그라우스
  ('6efb9f28-211a-5a08-9cd2-03d37c7adf96'::uuid, 'lt5', 3), -- whisky 커티 삭 프로히비션
  ('75aee685-9b88-5b2a-95d2-a85e4998bd90'::uuid, 'lt5', 4), -- whisky 짐 빔 버번
  ('de442f46-3c38-5c22-8ff1-e26548fb75da'::uuid, 'lt5', 5), -- whisky 듀어스 12년
  ('5339fff0-7370-5817-a16c-caaa98fcf6dc'::uuid, 'lt5', 6), -- whisky 화이트 홀스
  ('452a5417-f245-5284-957d-e755b2a0163f'::uuid, 'lt5', 7), -- whisky 블랙 앤 화이트
  ('d511f37b-4bb9-5ec6-b5bb-7b524358ba44'::uuid, 'lt5', 8), -- whisky 벤치마크 올드 No.8
  ('567196cd-5efb-581a-8bda-b727673fbf66'::uuid, 'lt5', 9), -- whisky 블랙 닛카 위스키 스페셜
  ('11f83ce2-b753-5233-9146-6c8e8fed76c8'::uuid, 'lt5', 10), -- whisky 산토리 가쿠빈
  ('046c7394-b3cc-5de4-a87a-e433d3b7755c'::uuid, 'lt5', 11), -- whisky 닛카 프론티어
  ('836e2504-f9e8-5852-a1b6-80a59a54fbed'::uuid, 'lt5', 12), -- whisky 발렌타인 파이니스트
  ('14d5a62d-ad93-5920-91f6-9bcf6e5f8274'::uuid, 'lt5', 13), -- whisky 탐나불린 셰리 캐스크
  ('d8600fac-8742-540f-9c67-f4a4c029c8d0'::uuid, 'lt5', 14), -- whisky 커티 삭
  ('8a41cfe4-1263-559c-ba98-85caafdda36d'::uuid, 'lt5', 15), -- whisky 라벨 5
  ('fafeec38-0730-54b8-b80e-f6480d29f90b'::uuid, 'lt5', 16), -- whisky 티처스 하이랜드 크림
  ('fa2096c2-0cdd-50ac-b1f0-e7c18122cd34'::uuid, 'lt5', 17), -- whisky 버팔로 트레이스
  ('c3312c9c-3728-528a-a9a8-89757f834e67'::uuid, 'lt5', 18), -- whisky 잭 다니엘스 올드 No.7
  ('60a5df89-d534-55b8-a7b8-fad1acb77ef5'::uuid, 'lt5', 19), -- whisky 듀어스 화이트 라벨
  ('54c56aa0-e464-5da8-ad0e-b5684f81571d'::uuid, 'lt5', 20), -- whisky 멜로우 콘 위스키
  ('b396ce76-ea4a-5e05-b9ea-f29c45c854c3'::uuid, 'lt5', 21), -- whisky 폴리티션 블렌디드 위스키
  ('369d73a6-e187-5d6d-a006-d6a97fea63ec'::uuid, 'lt5', 22), -- whisky 콘티넨탈 위스키 옐로우 라벨
  ('409aba0d-6f27-5eea-a06a-abd144606586'::uuid, 'lt5', 23), -- whisky 옐로우 로즈 프리미엄 아메리칸 위스키
  ('146d620f-daf0-5e1d-a995-6dc298463a72'::uuid, 'lt5', 24), -- whisky 달위니 15년
  ('78704469-8927-52e8-9019-26140bcbf4e8'::uuid, 'lt5', 25), -- whisky 윈저 17년
  ('c49de224-c6b8-5d82-980b-a9847ce1cf8a'::uuid, 'lt5', 26), -- whisky 조니워커 블론드
  ('7d6a0f4e-41b2-59b4-a096-d97da249095c'::uuid, 'lt5', 27), -- whisky 올드 캐슬
  ('031b8755-0779-5ef1-bdb9-528cb2c68689'::uuid, 'lt5', 28), -- whisky 벨즈
  ('8f505f29-0ad0-5fe1-af28-9e45b8829a7d'::uuid, '5to10', 1), -- whisky 와일드 터키 101
  ('e7c92b57-b161-51d6-81d9-7c8a604dd855'::uuid, '5to10', 2), -- whisky 메이커스 마크
  ('7542ce1f-ad9e-5d8d-92be-f6513c9ab103'::uuid, '5to10', 3), -- whisky 제임슨
  ('11afd9ed-28f3-51cb-99f0-2eea659ad74d'::uuid, '5to10', 4), -- whisky 탈리스커 10년
  ('380298ba-c6a1-5def-9449-1c45df140d32'::uuid, '5to10', 5), -- whisky 네이키드 몰트
  ('6d52359f-c900-59e0-b44e-1ded1abb7926'::uuid, '5to10', 6), -- whisky 글렌모렌지 12년 디 오리지널
  ('c362e25e-a2db-549d-8308-c9a68148bea7'::uuid, '5to10', 7), -- whisky 아드벡 10년
  ('90465d0f-4e8b-5dd9-b15a-30c2051a4a27'::uuid, '5to10', 8), -- whisky 제임슨 블랙 배럴
  ('d5034ee8-f635-58bd-95a8-fc9513951b25'::uuid, '5to10', 9), -- whisky 발렌타인 12년
  ('d50ab226-b38a-5c43-b1a2-0304f8e7b7a1'::uuid, '5to10', 10), -- whisky 부쉬밀 블랙 부쉬
  ('3010d931-caff-5c8f-882a-a792c403254b'::uuid, '5to10', 11), -- whisky 닛카 위스키 프롬 더 배럴
  ('facb9baa-36b5-55d8-8753-9c8cc3842088'::uuid, '5to10', 12), -- whisky 와일드 터키 8년 101
  ('86510a0d-a299-557b-976a-eeb217ec4167'::uuid, '5to10', 13), -- whisky 러셀 리저브 10년
  ('63dadf55-0320-5f67-8a89-c9c94bd4fb07'::uuid, '5to10', 14), -- whisky 싱글톤 더프타운 12년
  ('2656cbfb-1e2f-5b86-95ed-9597016cc1b7'::uuid, '5to10', 15), -- whisky 산토리 올드 위스키
  ('d9775596-6e83-5aaf-a45a-4b0ca6082f52'::uuid, '5to10', 16), -- whisky 네이키드 그라우스
  ('584ae71f-82b7-51b2-a8e8-d84ae640efc6'::uuid, '5to10', 17), -- whisky 블랙 보틀
  ('52207f55-31f7-5a1d-8ed9-941d0198e184'::uuid, '5to10', 18), -- whisky 스모키 스캇
  ('dd02073a-0be1-5794-a9dd-35aeae4b39fe'::uuid, '5to10', 19), -- whisky 리마바디 싱글몰트 아이리시 위스키
  ('bfc964ef-5037-5eb3-b12c-ebe410697dd5'::uuid, '5to10', 20), -- whisky 노마드 아웃랜드 위스키
  ('610a769a-0048-54b1-8b31-21974c9e0ec7'::uuid, '5to10', 21), -- whisky 하이랜드 파크 12년
  ('f9ef7546-9ae4-52b0-bf72-7231e1b3b258'::uuid, '5to10', 22), -- whisky 라프로익 10년
  ('dddd1b4b-495b-5c2b-b288-aa7e59d465be'::uuid, '5to10', 23), -- whisky 아녹 12년
  ('a32cace4-ce29-590d-ba77-c94189711071'::uuid, '5to10', 24), -- whisky 와일드 터키 레어 브리드
  ('4432786f-e924-541c-83b6-6169d10c5e74'::uuid, '5to10', 25), -- whisky 더 글렌리벳 12년 더블 오크
  ('af06aa43-d135-5d21-b238-3d537a168c46'::uuid, '5to10', 26), -- whisky 그란츠 트리플 우드
  ('3b6765b5-e922-55af-b456-f7da0271aafa'::uuid, '5to10', 27), -- whisky 레드 브레스트 12년
  ('cf63cb4c-9039-549f-8a54-a75506bf66da'::uuid, '5to10', 28), -- whisky 이글레어 10년
  ('0c6def54-3407-5f3e-9924-9df263678d1b'::uuid, '10to30', 1), -- whisky 글렌피딕 12년
  ('9dfd768f-2847-5400-bc5d-ed7aca6e18f2'::uuid, '10to30', 2), -- whisky 더 글렌리벳 12년
  ('3e14ebd4-060b-5219-82d2-2e05bf6ddf75'::uuid, '10to30', 3), -- whisky 글렌피딕 15년
  ('76d8da44-3d18-57c8-868a-9a32a5a96269'::uuid, '10to30', 4), -- whisky 달모어 12년
  ('e297ddda-e67e-5e44-a6c1-88b9baad1cb8'::uuid, '10to30', 5), -- whisky 글렌알라키 12년
  ('33101c81-31df-5f76-9f0e-00174da47256'::uuid, '10to30', 6), -- whisky 오반 14년
  ('47e8d2b7-56f0-5dba-a59c-499325ecd304'::uuid, '10to30', 7), -- whisky 조니워커 블루 라벨
  ('2d295de1-4805-5d38-b008-0e5bc23b238f'::uuid, '10to30', 8), -- whisky 발베니 12년 더블우드
  ('3824dc84-71fd-5fd1-87b8-2949ba7128fd'::uuid, '10to30', 9), -- whisky 러셀 리저브 싱글배럴
  ('f7e29145-c57f-536b-af76-74960eb7763f'::uuid, '10to30', 10), -- whisky 글렌모렌지 라산타 12년
  ('1539896b-4f55-5d40-ab49-15cc0ab7c63a'::uuid, '10to30', 11), -- whisky 글렌모렌지 넥타도르
  ('ef6f449c-52de-5fce-b600-eca120f6b757'::uuid, '10to30', 12), -- whisky 글렌알라키 15년
  ('8f8965c7-9097-508e-ba10-3f83a575bb27'::uuid, '10to30', 13), -- whisky 시바스 리갈 18년
  ('605eb6d6-b209-5e7a-80a8-5022f136b3b0'::uuid, '10to30', 14), -- whisky 로얄살루트 21년
  ('039ccc9d-66ef-5b95-ab9e-74420643bf81'::uuid, '10to30', 15), -- whisky 글렌파클라스 105
  ('c998b294-6609-5b2c-952c-202a1ffc0e28'::uuid, '10to30', 16), -- whisky 더 글렌드로낙 12년
  ('01b296e2-ee62-5e4d-ad85-0e8a80b92e17'::uuid, '10to30', 17), -- whisky 글렌피딕 18년
  ('653925d0-d08d-544a-8b4e-f57bcaf57992'::uuid, '10to30', 18), -- whisky 더 글렌리벳 18년 하이랜드 싱글 몰트
  ('f3a2dc34-d2bc-5967-b118-d3cd49b54253'::uuid, '10to30', 19), -- whisky 우드포드 리저브 버번
  ('b7fc1265-58dd-58aa-ae52-b5d1b5467f0f'::uuid, '10to30', 20), -- whisky 우드포드 리저브 더블 오크
  ('5ba163b4-90f0-5f92-be37-1b9e6e332022'::uuid, '10to30', 21), -- whisky 보모어 12년 셰리 캐스크
  ('927a463a-b4d4-5bf2-9ac4-b6e8454918d6'::uuid, '10to30', 22), -- whisky 킬호만 사닉
  ('bdf77332-75c7-5253-a4cb-2acb2b671ecb'::uuid, '10to30', 23), -- whisky 부나하벤 12년
  ('133ee5a0-6389-5aef-b307-a24fe35abcf7'::uuid, '10to30', 24), -- whisky 노마드 리저브 10
  ('978e7ef5-80e4-54d9-9b2e-fd3374cd6cff'::uuid, '10to30', 25), -- whisky 아드벡 우거다일
  ('fb68b366-52f2-5556-8f01-9632b9e41442'::uuid, '10to30', 26), -- whisky 발베니 15년 마데이라 캐스크
  ('fb75793a-7b0b-54cb-9edd-4054e252c4a0'::uuid, '10to30', 27), -- whisky 글렌피딕 18년 퍼페추얼 컬렉션 VAT 04
  ('6f19e2be-85db-5df3-8639-3cff4ce12c36'::uuid, '10to30', 28), -- whisky 맥캘란 15년 더블 캐스크
  ('4fcc959f-8a3b-5708-83ab-37df8b754124'::uuid, '10to30', 29), -- whisky 하이랜드 파크 18년
  ('7a74350e-702c-5103-bbb5-1247bb317667'::uuid, '10to30', 30), -- whisky 달모어 포트 우드 리저브
  ('dc1fafa2-2553-56df-80fe-de410c5b4c86'::uuid, '10to30', 31), -- whisky 레드 브레스트 15년
  ('7a3b09c3-e73e-54ca-84ed-e994f688ba3a'::uuid, '10to30', 32), -- whisky 더 글렌그란트 15년 배치 스트렝스
  ('f4a2cfa4-9f0e-5493-aa0f-540324545dbc'::uuid, '30to100', 1), -- whisky 야마자키 12년
  ('48f68327-0965-5813-b087-e3a159211f42'::uuid, '30to100', 2), -- whisky 히비키 블렌더스 초이스
  ('31eb9fb6-5dbb-510d-8a50-f1822a67c804'::uuid, '30to100', 3), -- whisky 맥캘란 18년 더블 캐스크 2025
  ('8d82344e-3759-5669-8492-f5e77b86582a'::uuid, '30to100', 4), -- whisky 발렌타인 30년
  ('c51a88ce-42eb-5541-bae0-ea3a90223059'::uuid, '30to100', 5), -- whisky 카발란 솔리스트 포트캐스크
  ('9ad0a49a-d879-5894-9cb2-7f061067f90c'::uuid, '30to100', 6), -- whisky 카발란 솔리스트 비노 바리끄 싱글 캐스크 스트렝스
  ('f461f53f-f91a-559e-9a8e-1df743271f24'::uuid, '30to100', 7), -- whisky 발베니 18년 PX
  ('0a32477c-005c-5863-a36a-51531e863775'::uuid, '30to100', 8), -- whisky 더 글렌드로낙 18년
  ('b927a4cd-b44d-5f2d-afa6-ec43a329f41c'::uuid, '30to100', 9), -- whisky 올트모어 21년
  ('0dd4726f-d91d-5a9f-89b0-3a1c3c1e39d7'::uuid, '30to100', 10), -- whisky 러셀 리저브 13년 배럴 프루프 2025
  ('86d75680-183a-51fa-8d1a-34f345623373'::uuid, '30to100', 11), -- whisky 맥캘란 12년 셰리 오크
  ('2089a7a8-8d66-5ba8-b282-48f24c98beaf'::uuid, '30to100', 12), -- whisky 스프링뱅크 12년 캐스크 스트렝스
  ('cc79e86b-5471-592e-8b2e-b2923c6e7d2d'::uuid, '30to100', 13), -- whisky 메이커스 마크 셀러 에이지드 2025 릴리즈
  ('a66a9241-b9e8-5d1b-b19c-619aea5633c1'::uuid, '30to100', 14), -- whisky 킬커란 8년 셰리 캐스크 스트렝스
  ('545bc212-ad7a-5071-a8c1-3efbada5ddbc'::uuid, '30to100', 15), -- whisky 조니워커 블루 라벨 고스트 앤 레어 포트 던다스
  ('e9ddae4f-8f95-5d4b-871b-cce2c871186d'::uuid, '30to100', 16), -- whisky 맥캘란 어 나이트 온 어스
  ('6d37bdf2-d2ad-5d13-9521-58c4bf11fe5c'::uuid, '30to100', 17), -- whisky 로얄살루트 21년 리차드 퀸 에디션 데이지
  ('4e9650a0-ab5e-5d0f-8c31-d6f6f8564e32'::uuid, '30to100', 18), -- whisky 로얄 브라클라 21년
  ('52489b6a-4672-5ea5-b159-3db143452877'::uuid, '30to100', 19), -- whisky 듀어스 25년 더 시그니처
  ('b3105557-0c0f-58e0-875d-eec58e40e8f5'::uuid, '30to100', 20), -- whisky 시바스 리갈 25년
  ('626714ae-f3d1-5eee-a98b-136d8909d21d'::uuid, '30to100', 21), -- whisky 조니워커 킹 조지 5세
  ('e559034f-d43f-54ea-a611-06bf282a9088'::uuid, '100plus', 1), -- whisky 야마자키 18년
  ('5aca0e22-1a1e-524a-98e6-87fbf955d104'::uuid, '100plus', 2), -- whisky 히비키 21년
  ('339edff8-bb92-5905-b8c2-747f4856035a'::uuid, '100plus', 3), -- whisky 글렌모렌지 25년 디 알터스
  ('794c175e-4e11-5f52-914c-fa401964e919'::uuid, '100plus', 4), -- whisky 글렌모렌지 30년
  ('c97abe34-8ffa-59e9-b8f8-155a5d3d2fbd'::uuid, '100plus', 5), -- whisky 야마자키 25년
  ('87079e93-1a5d-5d9b-8f9c-015f198ac676'::uuid, '100plus', 6), -- whisky 아드벡 25년 빈티지 Y2K
  ('cbd2bfd1-41f3-506c-9765-af86d271752a'::uuid, '100plus', 7), -- whisky 로얄살루트 30년
  ('ff89fd88-3010-594a-989a-4573c1665ec8'::uuid, '100plus', 8), -- whisky 맥캘란 40년 레드 컬렉션
  ('bbbda295-7d86-553c-9022-0c80b6d8ba2c'::uuid, '100plus', 9), -- whisky 맥캘란 50년 레드 컬렉션
  ('a7eeaf95-30a6-5f4a-a38c-617ac92882cf'::uuid, '100plus', 10), -- whisky 맥캘란 78년 레드 컬렉션
  ('a3d21321-7d79-5af3-9769-6d80210b40cd'::uuid, '100plus', 11), -- whisky 보모어 1969/2021 50년
  ('3f942347-20f5-573f-87d8-52a2d693d0ca'::uuid, 'lt3', 1), -- sake 간바레 오또상 팩
  ('f019ae5e-aa09-5797-9843-4a89f90570f1'::uuid, 'lt3', 2), -- sake 간바레 오또상
  ('1eb8a78b-d78f-57f2-8987-25d1b9f4d59c'::uuid, 'lt3', 3), -- sake 미오 스파클링
  ('c21a17dd-1ab9-56f7-b848-87c9b95cd1e9'::uuid, 'lt3', 4), -- sake 한여름 밤의 북극곰
  ('05bfbb29-fbef-5e61-be91-f2f369255c55'::uuid, 'lt3', 5), -- sake 키쿠마사무네 실버
  ('ded6146d-f33f-5e30-913b-92f174177c91'::uuid, 'lt3', 6), -- sake 하쿠시카 혼죠조
  ('67b25c8a-63c4-5ebd-990b-f8444095e72d'::uuid, 'lt3', 7), -- sake 아카시타이 혼죠조
  ('ca65589e-c8f0-550e-acad-90432ffa6394'::uuid, 'lt3', 8), -- sake 에치고 오후쿠마사무네 죠센 혼죠조
  ('a360c941-a5f6-5b41-b8f2-16ff77f98da3'::uuid, 'lt3', 9), -- sake 가모츠루 카라구치 혼죠조
  ('053a6910-f44f-5f7e-a923-6a70d63fe38a'::uuid, 'lt3', 10), -- sake 마스미 토쿠센 혼죠조
  ('bea92882-cdd4-5a86-af1c-8defc64adef3'::uuid, 'lt3', 11), -- sake 핫카이산 토쿠베츠 준마이
  ('a3ac9a84-e3be-5a7b-ba48-9c3a3f944ab3'::uuid, 'lt3', 12), -- sake 하나 기자쿠라 준마이 긴죠
  ('26432199-1892-5a8e-b012-3c5a95e790b0'::uuid, 'lt3', 13), -- sake 쇼치쿠바이 텐
  ('db8e4afa-2d9a-5dd0-8c25-8de356b4e3a1'::uuid, 'lt3', 14), -- sake 하루시카 사쿠라 준마이
  ('04d01ba0-7ffc-532f-bd38-07e1cbd1a225'::uuid, 'lt3', 15), -- sake 카이운 이와이자케 토쿠베츠 혼죠조 나마
  ('57c67ec5-a4f1-5d91-8f92-fbcce17aa33a'::uuid, 'lt3', 16), -- sake 스이게이 토쿠베츠 준마이
  ('af345d07-4283-5ded-a7c1-591d3c01dc68'::uuid, 'lt3', 17), -- sake 심야식당 준마이
  ('9ef3465d-29d7-5066-8de4-3055d33fde0a'::uuid, 'lt3', 18), -- sake 닷사이 45 준마이 다이긴죠 니고리 스파클링
  ('a9e5e035-8a37-550d-bf21-08f06fa20597'::uuid, 'lt3', 19), -- sake 치쿠마니시키 혼죠조
  ('116a436e-70cc-5a75-9cc8-5c60bd542c35'::uuid, 'lt3', 20), -- sake 산젠 혼죠조
  ('b05cbcb9-06ac-51e8-b00d-fc627507b2a3'::uuid, '3to5', 1), -- sake 닷사이 45 준마이 다이긴죠
  ('41ee5b02-b051-5302-be65-bb6215386e1b'::uuid, '3to5', 2), -- sake 쿠보타 센쥬 준마이 긴죠
  ('e2f73a06-ee98-5dcb-8a5e-d85d63619a22'::uuid, '3to5', 3), -- sake 쿠보타 준마이 다이긴죠
  ('4b80b38a-a3ed-5632-9ab2-24b557aaacb8'::uuid, '3to5', 4), -- sake 핫카이산 토쿠베츠 혼죠조
  ('8ab09efc-9afd-5499-a29b-898b3b589a83'::uuid, '3to5', 5), -- sake 쿠보타 센쥬 긴죠
  ('6ceb2582-f889-5046-a159-7e970d834e70'::uuid, '3to5', 6), -- sake 핫카이산 다이긴죠
  ('7e8c5b40-26f8-5dd3-8cb1-22323697d5e3'::uuid, '3to5', 7), -- sake 핫카이산 준마이 다이긴죠
  ('275e17e3-8926-50d1-b8d5-1f1961e56fa8'::uuid, '3to5', 8), -- sake 월계관 준마이 다이긴죠
  ('c41a01a7-6d0c-5510-8589-82db5d897e9d'::uuid, '3to5', 9), -- sake 쿠보타 스파클링
  ('e050bc73-0e62-583b-a467-0bacd24ff7b9'::uuid, '3to5', 10), -- sake 사라 준마이 긴죠
  ('bc7de5d1-f0e9-5e54-b2b1-baf4e2502ec8'::uuid, '3to5', 11), -- sake 시치다 준마이
  ('1bb0fd69-7aa6-5704-8840-8a6d119170b7'::uuid, '3to5', 12), -- sake 미이노코토부키 +14 오카라구치 준마이 긴죠 나마겐슈
  ('bc67c7c8-0d69-5b79-ba6e-37356dc7efce'::uuid, '3to5', 13), -- sake 시치켄 스파클링 야마노 카스미
  ('71540c91-dfc7-5c71-84ba-78dd3a4f0c90'::uuid, '3to5', 14), -- sake 코쿠류 긴죠 잇쵸라이
  ('08de7955-14b0-5de6-ad57-786e49489c48'::uuid, '3to5', 15), -- sake 데와자쿠라 유키메가미 준마이 다이긴죠
  ('69104c65-d955-5147-8e07-4c6bac8a1cab'::uuid, '3to5', 16), -- sake 닷사이 블루 타입 50 드라이 준마이 다이긴죠
  ('f91679fb-b74f-5c43-8da9-ce97f101b940'::uuid, '3to5', 17), -- sake 남부비진 긴죠
  ('dd194e51-319f-5a45-8c55-5fdcb7074e73'::uuid, '3to5', 18), -- sake 남부비진 토쿠베츠 준마이
  ('79801aeb-f89d-5a6d-a6f9-4c9515ac2efc'::uuid, '3to5', 19), -- sake 남부비진 준마이 긴죠
  ('17321188-524e-5bbf-a6c1-bc96f7fe5f95'::uuid, '3to5', 20), -- sake 카제노모리 알파 타입 1 준마이
  ('9e87e2f7-7d53-584f-8cbc-d55327bbf6ef'::uuid, '3to5', 21), -- sake 카제노모리 알파 타입 1 드라이 준마이
  ('c2ba33dd-ea1c-54ef-afd3-316d382c2204'::uuid, '3to5', 22), -- sake 하쿠라쿠세이 쥰마이 긴죠
  ('080fe2b4-4486-5f9a-aae0-9b6b500dacf2'::uuid, '3to5', 23), -- sake 나베시마 토쿠베츠 준마이
  ('31950d99-d1a0-5ccf-a8c7-d249ccf5a70e'::uuid, '3to5', 24), -- sake 코시노칸바이 준마이 긴죠 사이
  ('8f75c07b-9421-51ae-8b28-884f4d50fa03'::uuid, '3to5', 25), -- sake 하쿠츠루 블랑 준마이
  ('efe465d1-e08c-5d3e-b85b-a81da8baa7a9'::uuid, '3to5', 26), -- sake 자쿠 호노토모 준마이
  ('324c91eb-8252-5cc0-9293-5fc14c5f78c0'::uuid, '3to5', 27), -- sake 아카부 준마이
  ('c1e81544-4274-5324-b233-490b19af0a14'::uuid, '3to5', 28), -- sake 아키토라 준마이 다이긴죠
  ('0d67babf-1711-5540-bb21-6be39910eab5'::uuid, '3to5', 29), -- sake 도쿄 자카리 준마이 긴죠
  ('135fa68e-44eb-57eb-a808-a2c14a7e61cb'::uuid, '3to5', 30), -- sake 에구시 준마이 다이긴죠
  ('071409a7-aed0-570e-a042-75c57dfc64a2'::uuid, '5to10', 1), -- sake 닷사이 39 준마이 다이긴죠
  ('0ab40014-c523-5363-928d-7c030ff15be8'::uuid, '5to10', 2), -- sake 닷사이 39 칸쯔쿠리하야부네 준마이 다이긴죠 나마자케
  ('c33c3493-4f60-5836-855f-b9591b3534e4'::uuid, '5to10', 3), -- sake 핫카이산 니세코 에조후지 긴죠
  ('2b363958-fa32-5fbf-a551-ad5ff366503f'::uuid, '5to10', 4), -- sake 쿠보타 코우쥬 준마이 긴죠
  ('18a957f1-1766-5553-a7ba-6d05886de88e'::uuid, '5to10', 5), -- sake 나베시마 준마이 다이긴죠 야마다니시키 45
  ('fcf2febd-0dfd-5c81-8448-75682ce12eb4'::uuid, '5to10', 6), -- sake 나베시마 퍼플 라벨 준마이 긴죠 야마다니시키
  ('a040b71c-d1d5-5147-b1bb-f36fbdc8a7e6'::uuid, '5to10', 7), -- sake 나베시마 클래식 준마이 다이긴죠 요카와야마다니시키
  ('ae0c804c-4fdc-5659-b0ce-4e27cf054fe5'::uuid, '5to10', 8), -- sake 아카부 준마이 긴죠
  ('2b71d8f5-5359-59ae-9749-01685aa80a61'::uuid, '5to10', 9), -- sake 아카부 준마이 다이긴죠 긴긴가 나마
  ('eb4e91e4-9a56-51ec-b4d1-94ec0965a3f1'::uuid, '5to10', 10), -- sake 자쿠 준마이 긴죠 아이야마
  ('88efb16c-0157-50ce-aa59-b2c57a963eac'::uuid, '5to10', 11), -- sake 자쿠 카나데노토모 준마이 긴죠
  ('acfd8b85-f215-5a0c-b2bd-e6f427343506'::uuid, '5to10', 12), -- sake 마스이즈미 준마이 긴죠
  ('f7d40472-0e83-58f2-b955-d5a1016cfc3f'::uuid, '5to10', 13), -- sake 마스미 쿠로 준마이 긴죠
  ('eb774fa7-255c-50a2-ba10-f9451f44d633'::uuid, '5to10', 14), -- sake 카제노모리 준마이 오마치 807
  ('78dcc4c6-a3b9-545e-904c-def79b1f9361'::uuid, '5to10', 15), -- sake 카제노모리 준마이 아키츠호 657
  ('c35728c8-916c-5c89-a873-de4cf8acfe17'::uuid, '5to10', 16), -- sake 코쿠류 다이긴죠
  ('8a1a2a06-d85c-5b8d-a6f6-085090eaa547'::uuid, '5to10', 17), -- sake 가모츠루 골드 다이긴죠
  ('79348902-10e5-5ecf-94b4-50d4b5d22b1d'::uuid, '5to10', 18), -- sake 다카시미즈 준마이 다이긴죠
  ('f2ee9f99-7898-5fa3-8b62-c1558726edde'::uuid, '5to10', 19), -- sake 시치켄 스파클링 소라노 이로도리
  ('9e1db520-e2d2-50ed-a419-73b8fddc3f9e'::uuid, '5to10', 20), -- sake 센킨 아카톤보 히야오로시
  ('14bced04-e82c-58b3-b2b8-406a57c0653d'::uuid, '5to10', 21), -- sake 센킨 모던 준마이 이치시키
  ('10e4a680-2663-5e84-997b-64a1690d45d3'::uuid, '5to10', 22), -- sake 미야칸바이 준마이 긴죠 미야마니시키
  ('643691fe-49d7-5e9b-826a-2c033b3aefd1'::uuid, '5to10', 23), -- sake 시메하리츠루 토쿠베츠 혼죠조 유키
  ('cc94e2d5-4869-537c-9530-3140ad8c9092'::uuid, '5to10', 24), -- sake 데와자쿠라 준마이 긴죠
  ('ed48efa4-ad71-5d5a-9612-6aadcae67a47'::uuid, '5to10', 25), -- sake 샤라쿠 준마이 긴죠
  ('22d7e110-a6dd-5d96-960e-e653d5745a33'::uuid, '10plus', 1), -- sake 닷사이 23 준마이 다이긴죠
  ('22417fd1-0bec-5529-aa3b-93272fd43120'::uuid, '10plus', 2), -- sake 닷사이 23 비스이 준마이 다이긴죠
  ('ff91e4ca-72d9-5a06-a448-7a478eb47444'::uuid, '10plus', 3), -- sake 닷사이 23 원심분리 준마이 다이긴죠
  ('e0b40067-2ac3-56de-baa2-06a2238df89d'::uuid, '10plus', 4), -- sake 오토코야마 준마이 다이긴죠
  ('a610ca0c-50d7-54e2-921f-a619bd492532'::uuid, '10plus', 5), -- sake 마스미 산카 준마이 다이긴죠
  ('e02d42c0-3bde-5274-a24b-5b1fc3af03e6'::uuid, '10plus', 6), -- sake 나베시마 준마이다이긴조 야마다니시키 35
  ('fd250da0-6895-5c0c-be05-1d3da2428335'::uuid, '10plus', 7), -- sake 가모츠루 다이긴죠 소우가쿠
  ('7488a46d-a6cf-5298-8f5a-0b158f79b4e4'::uuid, '10plus', 8), -- sake 노구치 나오히코 긴죠 야마하이 무로카 나마겐슈 아이야마
  ('c4ca99b9-3f51-5c1d-9413-0a8f7623de2d'::uuid, 'lt1', 1), -- korean_traditional 산사춘
  ('c3ca7e6c-35c0-59b1-92b3-678784fd85e9'::uuid, 'lt1', 2), -- korean_traditional 경주 법주
  ('e5bdb67d-bbe5-5767-80a9-81e0dd701b94'::uuid, 'lt1', 3), -- korean_traditional 경주 법주 화랑
  ('23e4a66d-94e0-5327-9476-38918aaad7af'::uuid, 'lt1', 4), -- korean_traditional 붉은 원숭이
  ('85048a64-30b7-5347-b1a6-538c06310b51'::uuid, 'lt1', 5), -- korean_traditional 감천 막걸리
  ('a9a899c3-59ea-57d8-a67e-1139b256cba7'::uuid, 'lt1', 6), -- korean_traditional 복분자음
  ('75cbf56b-b30f-596b-b752-c71183c8b19e'::uuid, 'lt1', 7), -- korean_traditional 호감
  ('022c3f47-ee66-5be2-ab76-3af1c041d089'::uuid, 'lt1', 8), -- korean_traditional 송명섭 막걸리
  ('dabf96d3-45d7-5436-91d7-03c3db92e7b3'::uuid, 'lt1', 9), -- korean_traditional 명랑 스컬
  ('132c8b47-f4a6-5041-80d9-24b2b6b426d0'::uuid, 'lt1', 10), -- korean_traditional 희양산 9
  ('7ffc240c-faf9-5437-bb07-a254cdfcfd2a'::uuid, 'lt1', 11), -- korean_traditional 오미자씨 막걸리
  ('683cb2d5-65b9-51d5-a547-be161aa9cacf'::uuid, '1to3', 1), -- korean_traditional 복순도가 손막걸리
  ('2fd68e43-865d-52ad-be99-0c89902fd7ab'::uuid, '1to3', 2), -- korean_traditional 해창 12도
  ('9a56e814-37a6-5a89-9e68-970ee12ae5be'::uuid, '1to3', 3), -- korean_traditional 이화백주
  ('076d20e3-daea-5502-9461-5cd8afc7c81b'::uuid, '1to3', 4), -- korean_traditional 마루나 약주
  ('3cd3dd85-0438-5dab-8fc6-bcceb91e022c'::uuid, '1to3', 5), -- korean_traditional 서설
  ('19a79aed-fe20-59dc-b692-b6d7df2b18cf'::uuid, '1to3', 6), -- korean_traditional 원소주
  ('8bc79fcf-77ae-5172-beb9-83d9cb0f2d72'::uuid, '1to3', 7), -- korean_traditional 원소주 스피릿
  ('daa45397-90e4-5c2d-9b9d-1c3325272490'::uuid, '1to3', 8), -- korean_traditional 일품진로 1924
  ('937d6992-4b10-5401-ba61-676fcfdad384'::uuid, '1to3', 9), -- korean_traditional 일품진로 오크 25
  ('d8f0d54f-25cd-5f2b-a11f-e0069f0f0c56'::uuid, '1to3', 10), -- korean_traditional 오희 스파클링 막걸리
  ('02faf9d9-5731-5c7b-8477-a1dd5f505241'::uuid, '1to3', 11), -- korean_traditional 복순도가 빨간쌀 막걸리
  ('065e3140-332a-511c-9d37-2a36ac2f7bc4'::uuid, '1to3', 12), -- korean_traditional 복순도가 슈퍼 드라이
  ('c57fdc96-4277-592c-a52e-b6f8bd4676af'::uuid, '1to3', 13), -- korean_traditional 사락 33
  ('a3257be9-8657-5370-bbbd-06388b1679db'::uuid, '1to3', 14), -- korean_traditional 사화유자
  ('edaf1a54-0a3f-57f0-b20c-6574227bcf27'::uuid, '1to3', 15), -- korean_traditional 이도 42
  ('d3a2f725-0f4c-5e02-9bb1-fc2cb0f4318e'::uuid, '1to3', 16), -- korean_traditional 안동소주 일품 골드
  ('8f427d4b-603c-511c-8e95-cd5913c09a82'::uuid, '1to3', 17), -- korean_traditional 경복궁 소주 20
  ('bea12658-df44-5492-897b-5a700aa78beb'::uuid, '1to3', 18), -- korean_traditional 하드포션
  ('0ab75234-7353-5724-9d77-2a8761d88187'::uuid, '1to3', 19), -- korean_traditional 너디 호프 사워
  ('ac84d622-8046-55ce-a8ac-b23fefbeac74'::uuid, '1to3', 20), -- korean_traditional 오크젠
  ('511a125d-4c41-5e43-a7bf-4b382156d333'::uuid, '1to3', 21), -- korean_traditional 녹파주
  ('6c0bb5a2-5aa4-5aa5-85a3-a2cd6dd71235'::uuid, '1to3', 22), -- korean_traditional 이강주 25
  ('9914ba3a-b07a-5b46-b68b-68d266c3d7bd'::uuid, '1to3', 23), -- korean_traditional 제주 오메기 맑은 술
  ('63120034-05cb-5fc9-b37b-9cd15a11161f'::uuid, '1to3', 24), -- korean_traditional 설화백
  ('5e13d7fd-b6fe-514a-abac-eda12e5061b7'::uuid, '1to3', 25), -- korean_traditional 일품진로 오크 43
  ('e6ac8924-e00f-5852-ae72-551a88e9c504'::uuid, '1to3', 26), -- korean_traditional 서울의 밤
  ('708a8d01-8e11-566d-9d52-aca47e1d1776'::uuid, '1to3', 27), -- korean_traditional 만월 24
  ('cba0b90d-d451-5494-a07e-dcb52cabc512'::uuid, '1to3', 28), -- korean_traditional 솔직
  ('2a583032-da2f-5e9c-ba64-75b609d2e249'::uuid, '1to3', 29), -- korean_traditional 풍정사계 추
  ('dd14b1f6-4590-5258-b3cf-81c4ad9fa52a'::uuid, '3plus', 1), -- korean_traditional 풍정사계 춘
  ('7bc704f1-8cef-57a2-8380-387922730ea1'::uuid, '3plus', 2), -- korean_traditional 풍정사계 하
  ('d7c4635e-295a-5627-9791-1b27b14579b6'::uuid, '3plus', 3), -- korean_traditional 풍정사계 동 42
  ('966e3e3b-3c13-5c86-998f-3e789f823da0'::uuid, '3plus', 4), -- korean_traditional 감홍로
  ('e0331169-97f7-58e7-91e1-884650b98566'::uuid, '3plus', 5), -- korean_traditional 내외 39
  ('076e0aed-e8ce-517f-984c-6ed233432ea3'::uuid, '3plus', 6), -- korean_traditional 미르아토 샤인머스켓 화이트 스파클링
  ('f4ea21df-3d7a-5cf7-a4fe-0851cf21b48a'::uuid, '3plus', 7), -- korean_traditional 설화금
  ('d5bd8cfd-0195-50c5-b49e-62ae830167da'::uuid, '3plus', 8), -- korean_traditional 지란지교 약주
  ('c30fc910-32ef-5911-9cf2-ea929e93efe5'::uuid, '3plus', 9), -- korean_traditional 이밤에 취해
  ('c5303eab-e9c6-5ad3-98b3-6655c70e1bea'::uuid, '3plus', 10), -- korean_traditional 도한 청명주 15
  ('dea6648f-712b-59f1-ada0-b0e68d2c4540'::uuid, '3plus', 11), -- korean_traditional 사락 골드
  ('928b462c-e50e-5a67-987d-41a8ded6ef71'::uuid, '3plus', 12), -- korean_traditional 경주 법주 초특선
  ('5238d1cd-bc10-5b8a-b601-ad57779cd285'::uuid, '3plus', 13), -- korean_traditional 일품진로 1924 헤리티지
  ('85f55472-e971-5dfb-8368-b5d3953e77d2'::uuid, '3plus', 14), -- korean_traditional 해창 18도
  ('11590a0b-53d9-59c4-9003-770b6be69a90'::uuid, '3plus', 15), -- korean_traditional 오미로제 결
  ('6862d403-79ff-51a6-ac5d-1d08397947ec'::uuid, '3plus', 16)  -- korean_traditional 화요 X.P
) as listed (alcohol_item_id, band_key, sort_order)
join public.alcohol_items item on item.id = listed.alcohol_item_id
on conflict do nothing;

-- The lists of one 주종: each published bottle with its band, in the list's
-- order. The taste-fit function judges them for the visitor.
create function public.soolgyul_get_price_band_drinks(p_kind text)
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select coalesce(jsonb_agg(
      jsonb_build_object('band', listed.band_key, 'drink', shown.drink)
      order by listed.band_key, listed.sort_order), '[]'::jsonb)
  from public.price_band_drinks listed
  join public.alcohol_items item on item.id = listed.alcohol_item_id
  join public.alcohol_categories category on category.id = item.alcohol_category_id
  cross join lateral (
    select public.soolgyul_drink_view(listed.alcohol_item_id) as drink
  ) shown
  where category.category_key = p_kind and shown.drink is not null
$function$;

revoke all on function public.soolgyul_get_price_band_drinks(text) from public, anon, authenticated;
grant execute on function public.soolgyul_get_price_band_drinks(text) to service_role;
