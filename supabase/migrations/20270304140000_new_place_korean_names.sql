-- 새 공식 산지 17곳의 한글 이름을 고친다(독일어 g→크, 이탈리아어 c→치, 겹자음 정리 등). 예전 표기는 다른 이름으로 남긴다.
-- 값은 사전에서 만든 분류표(materialize_catalog_terms)와 같다.
set local lock_timeout = '5s';

update public.catalog_taxonomy as t
set label_ko = v.label_ko, synonyms = v.synonyms, updated_at = now()
from (values
  ('fr_alsace_grand_cru_altenberg_de_bergheim', '알자스 그랑 크뤼 알텐베르크 드 베르크하임', array['알자스 그랑 크뤼 알텐베르그 드 베르그하임']::text[]),
  ('fr_alsace_grand_cru_goldert', '알자스 그랑 크뤼 골데르트', array['알자스 그랑 크뤼 골데르']::text[]),
  ('fr_alsace_grand_cru_kirchberg_de_ribeauville', '알자스 그랑 크뤼 키르슈베르크 드 리보빌레', array['알자스 그랑 크뤼 키르쉬베르그 드 리보빌레']::text[]),
  ('fr_alsace_grand_cru_kitterle', '알자스 그랑 크뤼 키테를레', array['알자스 그랑 크뤼 키틀레']::text[]),
  ('fr_alsace_grand_cru_osterberg', '알자스 그랑 크뤼 오스터베르크', array['알자스 그랑 크뤼 오스터베르그']::text[]),
  ('fr_alsace_grand_cru_schlossberg', '알자스 그랑 크뤼 슐로스베르크', array['알자스 그랑 크뤼 슐로스베르그']::text[]),
  ('fr_alsace_grand_cru_schoenenbourg', '알자스 그랑 크뤼 쇼넨부르', array['알자스 그랑 크뤼 쇼넨버그']::text[]),
  ('fr_alsace_grand_cru_kirchberg_de_barr', '알자스 그랑 크뤼 키르슈베르크 드 바르', array['알자스 그랑 크뤼 키르쉬베르그 드 바르']::text[]),
  ('fr_anjou_coteaux_de_la_loire', '앙주 코토 드 라 루아르', array['앙주 꼬또 드 라 르와르']::text[]),
  ('fr_coteaux_d_ancenis', '코토 당스니', array['꼬토 당스니']::text[]),
  ('it_colli_di_scandiano_e_di_canossa', '콜리 디 스칸디아노 에 디 카노사', array['콜리 디 스칸디아노 에 디 카노싸']::text[]),
  ('it_terracina', '테라치나', array['Moscato di Terracina', '테라시나']::text[]),
  ('it_sangue_di_giuda', '상구에 디 주다', array['Sangue di Giuda dell''Oltrepò Pavese', '산궤 디 주다']::text[]),
  ('it_freisa_di_chieri', '프레이자 디 키에리', array['프레이사 디 키에리']::text[]),
  ('it_sizzano', '시차노', array['시짜노']::text[]),
  ('it_delia_nivolelli', '델리아 니볼렐리', array['델리아 니보렐리']::text[]),
  ('it_assisi', '아시시', array['아씨시']::text[])
) as v(term_key, label_ko, synonyms)
where t.term_type = 'region' and t.term_key = v.term_key;
