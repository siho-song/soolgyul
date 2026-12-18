-- 사와노츠루와 니혼사카리의 산미 단계를 2(낮음)에서 3(보통)으로 올린다. 두 양조장의 공식 제품 페이지에 적힌
-- 상시 제품의 산도는 대부분 1.4~1.6(니혼사카리 보통주 1.3~1.5, 순미 1.6~1.7)이고, 시판 사케는 보통 1.3~1.5다.
-- 지금 값이 2일 때만 바꾼다.
set local lock_timeout = '5s';

update public.producer_styles as s
set style = jsonb_set(s.style, '{taste,acidity}', '3'::jsonb), updated_at = now()
from public.producers as p
where p.id = s.producer_id
  and s.category_key = 'sake'
  and p.producer_key in ('sawanotsuru', 'nihonsakari')
  and s.style -> 'taste' ->> 'acidity' = '2';
