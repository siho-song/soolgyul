-- 국내에서 만든 전통주는 국내에서 팔리는 술이므로, 한국산 전통주를 모두 국내 판매 확인으로 둔다
-- (develop 기준 아직 미확인이던 380병).
set local lock_timeout = '5s';

update public.alcohol_items as i
set korea_sale_seen = true,
    updated_at = now()
from public.alcohol_categories as c
where c.id = i.alcohol_category_id
  and c.category_key = 'korean_traditional'
  and i.country_code = 'KR'
  and not i.korea_sale_seen;
