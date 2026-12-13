-- 프랑스 와인 산지 스타일 9곳의 도움말이 공식 규정집(INAO cahier des charges, EU 등록부 사본)의
-- 맛 설명과 반대로 적혀 있어 그 구절만 고친다. 새로 넣은 말은 규정집 문장에 있는 것뿐이다.
set local lock_timeout = '5s';

update public.dictionary_help as help
set body = fixed.body
from (values
  ('fr_vinsobres_red', '남부 론 최북단 크뤼 뱅소브르의 높은 언덕에서 그르나슈와 시라로 빚어 짙은 색감과 부드러운 타닌, 긴 여운을 내요'),
  ('fr_anjou_rose', '프랑스 중부 루아르 앙주에서 그롤로·가메·까베르네 프랑으로 빚는 로제예요. 드라이한 것부터 은은한 단맛이 남는 것까지 있고, 상큼한 베리 산미와 조화로워요.'),
  ('fr_puligny_montrachet_white', '부르고뉴 쀨리니-몽라셰의 석회암 비탈에서 샤르도네로 빚는 드라이 화이트예요. 산미는 은은하고 질감이 매끄러우며, 긴 여운이 상쾌하게 남아요.'),
  ('fr_saint_aubin_white', '몽라셰 언덕 뒤편 고지대 생-오방의 석회암 비탈에서 샤르도네로 빚는 화이트예요. 질감이 둥글고 풍성하며 꿀·아몬드 같은 향이 나요'),
  ('fr_macon_red', '부르고뉴 남부 마꼬네에서 가메와 피노 누아로 빚는 레드예요. 바디가 살집 있고 힘차며 블랙커런트·라즈베리 같은 베리 향에 은은한 향신료 향이 나요'),
  ('bergerac_red', '도르도뉴 강 상류 베르쥬악에서 메를로와 까베르네 품종으로 빚어 메를로의 둥근 부드러움에 까베르네의 단단한 타닌이 더해지고, 과일 향이 나는 보르도형 레드예요.'),
  ('fr_gaillac_white', '남서프랑스 가이약에서 토착 청포도 랭 드 렐과 모작으로 빚는 화이트예요. 드라이한 것부터 달콤한 것까지 있고, 드라이한 것은 산미가 중간 정도에 과일·꽃 향이 나요.'),
  ('fr_cotes_de_frontonnais_rose', '툴루즈 북쪽 프롱통에서 토착 적포도 네그레트 중심으로 만드는 드라이 로제예요. 화사한 제비꽃과 붉은 베리 아로마가 나고 산미는 낮아 부드러워요'),
  ('fr_pays_d_oc_red', '남프랑스 지역 표시 등급(IGP 페이 독)에서 단일 품종 위주로 빚는 레드예요. 짜임새가 있으면서 타닌은 부드럽고, 과일 풍미가 직관적으로 와닿아요.')
) as fixed (term_key, body)
where help.drink = 'wine'
  and help.term_type = 'regional_style'
  and help.term_key = fixed.term_key;
