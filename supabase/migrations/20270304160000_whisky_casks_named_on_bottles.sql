-- 이름에 통 종류가 적혀 있는데(셰리, PX, 피노, 팔로 코르타도, 버번, 토니 포트, 모스카텔, 커피 스타우트) 통 표시가 비어 있던
-- 위스키 15병에 그 통을 적는다. 통 종류가 안 적힌 이름(혹스헤드, 벗, 퍼스트 필, 쿼터 캐스크)과 사전에 없는 통(밤나무,
-- 우롱차, 데킬라, 피트 위스키 통)은 그대로 둔다. 이전 내용물 통이 아직 하나도 없는 병에만, 없는 키만 더한다.
set local lock_timeout = '5s';

update public.alcohol_items as i
set production_process_keys = i.production_process_keys
      || array(select k from unnest(v.casks) as k where not k = any(i.production_process_keys)),
    updated_at = now()
from (values
  ('02ba585c-355b-5f5f-af57-4fa3910666c3'::uuid, array['ex_sherry_cask']::text[]),
  ('0cb9ed01-9a9c-5e45-87a7-b5e4c5314be6'::uuid, array['ex_bourbon_cask']::text[]),
  ('11d51126-f6bb-5f18-b9d0-f5f7fc20b15d'::uuid, array['ex_sherry_cask']::text[]),
  ('2053bd9d-28f7-51df-93fe-12dbff7730d8'::uuid, array['ex_sherry_cask']::text[]),
  ('2ddd0543-91b2-5de5-a14a-8508dd0353a6'::uuid, array['ex_beer_cask']::text[]),
  ('4d5ca308-7f59-5f07-a8e7-172db8e02d7d'::uuid, array['ex_sherry_cask', 'cask_finishing']::text[]),
  ('527a7ff2-5fd0-5663-a8ab-7f1313fb781c'::uuid, array['ex_sherry_cask']::text[]),
  ('5ee74086-3950-51bb-81cf-ca3846dd3909'::uuid, array['ex_sherry_cask']::text[]),
  ('84da94da-520e-5835-bee0-903f5fc0e9f2'::uuid, array['ex_sherry_cask']::text[]),
  ('87ab00e8-30b1-5657-9793-4c6a525a571b'::uuid, array['ex_bourbon_cask']::text[]),
  ('9322cc46-bdb7-52d1-9e0c-4fe14dc26533'::uuid, array['ex_sherry_cask']::text[]),
  ('9868e4fe-6311-5771-a8e2-14c6611fb803'::uuid, array['ex_wine_cask']::text[]),
  ('99eb5db2-ee61-5faa-8721-871d07676548'::uuid, array['ex_sherry_cask']::text[]),
  ('9b14e1a5-fa4a-5e87-81fb-28e7b3497b7d'::uuid, array['ex_port_cask']::text[]),
  ('c0a35940-5afb-5f7c-86e7-ec4ca5e64f25'::uuid, array['ex_sherry_cask']::text[])
) as v(id, casks)
where i.id = v.id
  and not i.production_process_keys && array['new_oak_cask', 'ex_bourbon_cask', 'ex_sherry_cask', 'ex_wine_cask',
    'ex_port_cask', 'ex_rum_cask', 'ex_rye_cask', 'ex_beer_cask', 'ex_brandy_cask']::text[];
