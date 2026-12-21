-- 자주 찾는 술은 이름마다 병을 정확한 한국어 이름으로 찾는데, 그 이름만으로 찾는 색인이 없어
-- 이름 하나에 병 전체(약 9만 7천 줄)를 훑었다. 12병 목록이 develop에서 방문자 제한 시간(3초)을
-- 넘겼고 운영에서도 1초쯤 걸렸다.
set local lock_timeout = '5s';

create index if not exists alcohol_items_name_ko_idx on public.alcohol_items (name_ko);
