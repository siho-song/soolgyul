-- 이름에 통 종류(셰리, PX, 포트, 소테른, 마데이라, 와인, IPA)가 적혀 있는데
-- 통 표시가 비어 있던 위스키 10병에, 이름이 말하는 통을 넣는다.
-- 비어 있으면 맞는 술 판정이 다른 병의 통을 빌려 와 이름과 다른 통으로 읽었다.
-- 이미 통 표시가 있는 병은 건드리지 않는다.
set local lock_timeout = '5s';

update public.alcohol_items as i
set production_process_keys = i.production_process_keys || array[v.cask],
    updated_at = now()
from (values
  ('12078478-2462-5ece-9c02-72131a0e6901'::uuid, 'ex_wine_cask'),   -- 에드라두어 2012 1st 필 피노 누아
  ('380079f9-20f8-50ae-af8f-0557adc0daf2'::uuid, 'ex_wine_cask'),   -- 에드라두어 13년 소테른
  ('a1f13009-8378-5923-adf1-b0fba5adf27b'::uuid, 'ex_wine_cask'),   -- 에드라두어 25년 마데이라
  ('7ff9d220-bf11-5817-9c0a-4e35dc3bfba2'::uuid, 'ex_sherry_cask'), -- 에드라두어 10년 PX
  ('e0d3158a-7132-504b-af20-a73720403ff3'::uuid, 'ex_sherry_cask'), -- 에드라두어 11년 PX
  ('8ccd2baf-45ad-5b84-bc06-a823f6f8d804'::uuid, 'ex_sherry_cask'), -- 라세이 던카나 셰리
  ('b0169280-d69e-526d-889b-84341542bea5'::uuid, 'ex_sherry_cask'), -- 보모어 셰리 18년
  ('d92c1990-d4ee-50fd-bee5-3c0ce255930c'::uuid, 'ex_sherry_cask'), -- 사마롤리 보모어 24년 셰리
  ('b4715984-1363-5258-848a-21ade337ba9f'::uuid, 'ex_port_cask'),   -- 글렌스코샤 6년 토니 포트
  ('2a5b1bc7-5266-59a6-8fa6-fda650acb661'::uuid, 'ex_beer_cask')    -- 코마가타게 IPA
) as v(id, cask)
where i.id = v.id
  and not (i.production_process_keys && array[
    'ex_bourbon_cask', 'ex_sherry_cask', 'ex_wine_cask', 'ex_port_cask',
    'ex_brandy_cask', 'ex_rum_cask', 'ex_beer_cask', 'ex_rye_cask',
    'new_oak_cask', 'charred_cask'
  ]);
