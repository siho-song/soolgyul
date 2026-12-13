-- 사케 라벨의 特別(특별 준마이·특별 혼조조)를 누르면 뜨는 도움말. 국세청 청주 표시 기준에서
-- 특별 준마이·특별 혼조조는 "정미율 60% 이하 또는 특별한 제조 방법(설명 표시 필요)"이다.
-- 종류를 늘리지 않고 라벨 단어로 둔다: 차이는 쌀을 깎은 정도나 제법이고, 병은 준마이·혼조조 그대로다.
set local lock_timeout = '5s';

insert into public.dictionary_help (drink, term_type, term_key, body)
values (
  'sake', 'label_word', 'tokubetsu',
  '특별 준마이·특별 혼조조는 쌀알을 60% 이하만 남기도록 깎았거나(정미율 60% 이하) 특별한 제법으로 빚은 준마이·혼조조예요. 특별한 제법으로 빚었다면 라벨에 그 제법을 설명해야 해요.'
)
on conflict (drink, term_type, term_key) do nothing;
