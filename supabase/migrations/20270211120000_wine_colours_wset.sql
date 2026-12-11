-- 와인 색 선택지를 WSET 2단계 시음 카드 한국어판의 색 이름으로 바꿨다
-- (화이트 레몬-그린·레몬·금색·호박색·갈색, 로제 핑크·핑크-오렌지·주황,
-- 레드 자주·루비·가넷·황갈색·갈색). 진하기를 섞은 이름(짙은 루비, 연한 녹황색 …)은
-- 선택지에서 빠지므로, 그 색을 고른 기록은 같은 색조의 새 이름으로 옮긴다.
-- 위스키 색은 그대로이고, 위스키와 이름이 겹치는 키(amber, gold, brown)는 그대로 둔다.

begin;

update public.tasting_notes
set appearance = case appearance
  when 'water' then 'lemon_green'
  when 'green_yellow' then 'lemon_green'
  when 'straw' then 'lemon'
  when 'pale_gold' then 'gold'
  when 'deep_gold' then 'gold'
  when 'deep_ruby' then 'ruby'
  when 'deep_garnet' then 'garnet'
  when 'red_brown' then 'tawny'
  when 'pale_pink' then 'pink'
  when 'salmon' then 'pink_orange'
  when 'coral' then 'pink_orange'
  when 'rose' then 'pink'
end
where appearance in ('water', 'green_yellow', 'straw', 'pale_gold', 'deep_gold',
  'deep_ruby', 'deep_garnet', 'red_brown', 'pale_pink', 'salmon', 'coral', 'rose');

commit;
