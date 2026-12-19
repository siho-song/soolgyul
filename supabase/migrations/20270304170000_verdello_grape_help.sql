-- 품종 베르델로(verdello)를 누르면 뜨는 도움말. 오르비에토 병의 품종이 verdelho에서 verdello로
-- 바뀌며(20270304130000) 도움말이 없는 품종이 됐다. Wine Grapes(Robinson·Harding·Vouillamoz)를
-- 인용한 위키백과: 움브리아 토착, 늦게 익어도 산도가 매우 높게 남음, 오르비에토 등에 소량 섞음,
-- 포르투갈 베르델류와 유전적 관계 없음.
set local lock_timeout = '5s';

insert into public.dictionary_help (drink, term_type, term_key, body)
values ('wine', 'grape', 'verdello', '이탈리아 중부 움브리아가 고향인 청포도예요. 늦게 익는데도 신맛이 높게 남아서, 오르비에토 같은 화이트 와인에 조금 섞어 산미를 더해요. 이름은 비슷하지만 포르투갈 마데이라의 베르델류와는 다른 품종이에요.')
on conflict (drink, term_type, term_key) do nothing;
