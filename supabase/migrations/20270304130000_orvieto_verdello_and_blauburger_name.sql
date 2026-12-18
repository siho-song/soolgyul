-- 오르비에토 병 9개에 포르투갈 품종 베르델류(verdelho)가 적혀 있다. 오르비에토 규정의 품종은 이탈리아 베르델로(verdello)라
-- 그 키로 바꾼다. 하거 마티아스의 츠바이겔트·블라우부르거 병은 키(blauburger)는 맞고 한글 이름만 '블라우부르군더'(피노 누아)로
-- 적혀 있어 이름을 고친다. 지금 값이 그대로일 때만 바꾼다.
set local lock_timeout = '5s';

update public.alcohol_items
set grape_variety_keys = array_replace(grape_variety_keys, 'verdelho', 'verdello'), updated_at = now()
where 'verdelho' = any(grape_variety_keys)
  and (name_ko ~ '오르비에토' or region_key = 'it_orvieto');

update public.alcohol_items
set name_ko = '마티아즈 츠바이겔트 블라우부르거', updated_at = now()
where name_ko = '마티아즈 츠바이겔트 블라우부르군더'
  and 'blauburger' = any(grape_variety_keys);
