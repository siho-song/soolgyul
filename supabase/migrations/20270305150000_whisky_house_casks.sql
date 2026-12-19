-- 통을 적지 않은 병이 많은 증류소 세 곳에 기본 통(house_casks)을 넣는다.
-- 근거 문장은 페이지에서 다시 확인했다:
--   스프링뱅크: Wikipedia, "aged primarily in ex-bourbon and ex-sherry casks"
--   쿨일라: whisky-news.com, "Refill bourbon cask, with some rare sherry casks."
--   글렌 모레이: glenmoray.com, "Most Glen Moray begin life in ... casks, previously used to age bourbon."
-- 통을 적은 병의 통을 가리고 맞혀 보니 스프링뱅크는 기본 통이 더 잘 맞았고 두 곳은 같았다.
-- 브룩라디(90% 버번)와 킬호만(70% 버번)은 근거가 있지만 같은 방식으로 재면 더 틀려서 넣지 않는다.
-- 이미 기본 통이 있는 행은 건드리지 않는다.
set local lock_timeout = '5s';

update public.producer_styles as ps
set style = ps.style || jsonb_build_object('house_casks', v.casks),
    researched_at = now()
from (values
  ('springbank', '["ex_bourbon_cask", "ex_sherry_cask"]'::jsonb),
  ('caol_ila', '["ex_bourbon_cask"]'::jsonb),
  ('glen_moray', '["ex_bourbon_cask"]'::jsonb)
) as v(producer_key, casks)
join public.producers as p on p.producer_key = v.producer_key
where ps.producer_id = p.id
  and ps.category_key = 'whisky'
  and not ps.style ? 'house_casks';
