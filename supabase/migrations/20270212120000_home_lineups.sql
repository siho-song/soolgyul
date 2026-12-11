-- The home's 인기 라인업: for each 주종 one list of bottles people buy and
-- order often (a mart's whiskies, an izakaya's sake), which a member with
-- no bottle at hand opens to see how each fits their taste. The lists are
-- an editorial pick kept here, so the home's cards and the list a card
-- opens are answered by the server and changed without a new app.
set local lock_timeout = '5s';

create table public.home_lineups (
  lineup_key text primary key check (lineup_key ~ '^[a-z][a-z0-9_]{0,39}$'),
  alcohol_category_id uuid not null references public.alcohol_categories (id),
  -- What the bottles are, under the 주종's name on the card.
  note text not null check (btrim(note) <> '' and char_length(note) <= 40),
  sort_order integer not null,
  is_shown boolean not null default true
);
alter table public.home_lineups enable row level security;
revoke all on table public.home_lineups from public, anon, authenticated;
grant all on table public.home_lineups to service_role;

create table public.home_lineup_drinks (
  lineup_key text not null references public.home_lineups (lineup_key) on delete cascade,
  alcohol_item_id uuid not null references public.alcohol_items (id) on delete cascade,
  sort_order integer not null,
  primary key (lineup_key, alcohol_item_id)
);
alter table public.home_lineup_drinks enable row level security;
revoke all on table public.home_lineup_drinks from public, anon, authenticated;
grant all on table public.home_lineup_drinks to service_role;

-- The lists as picked on 2026-12-11. A 주종 or a name this database does
-- not publish is left out.
insert into public.home_lineups (lineup_key, alcohol_category_id, note, sort_order)
select picked.lineup_key, category.id, picked.note, picked.sort_order
from (values
  ('mart_whisky', 'whisky', '마트 5~10만 원대', 1),
  ('izakaya_sake', 'sake', '이자카야 메뉴판', 2),
  ('cvs_wine', 'wine', '편의점 2만 원대', 3),
  ('mart_korean', 'korean_traditional', '마트·편의점 우리술', 4)
) as picked (lineup_key, category_key, note, sort_order)
join public.alcohol_categories category on category.category_key = picked.category_key;

insert into public.home_lineup_drinks (lineup_key, alcohol_item_id, sort_order)
select lineup.lineup_key, item.id, picked.sort_order
from (values
  ('mart_whisky', 1, '글렌피딕 12년'),
  ('mart_whisky', 2, '발베니 12년 더블우드'),
  ('mart_whisky', 3, '조니워커 12년 블랙 라벨'),
  ('mart_whisky', 4, '메이커스 마크'),
  ('mart_whisky', 5, '탈리스커 10년'),
  ('mart_whisky', 6, '발렌타인 12년'),
  ('mart_whisky', 7, '더 글렌리벳 12년'),
  ('mart_whisky', 8, '더 글렌그란트 12년'),
  ('mart_whisky', 9, '아란 10년'),
  ('mart_whisky', 10, '탐나불린 저먼 피노 누아 캐스크 피니시'),
  ('mart_whisky', 11, '우드포드 리저브 디스틸러 셀렉트'),
  ('mart_whisky', 12, '몽키 숄더'),
  ('mart_whisky', 13, '더 글렌드로낙 12년'),
  ('mart_whisky', 14, '글렌모렌지 12년 디 오리지널'),
  ('mart_whisky', 15, '러셀 리저브 싱글배럴'),
  ('izakaya_sake', 1, '간바레 오또상'),
  ('izakaya_sake', 2, '쿠보타 센쥬 긴죠'),
  ('izakaya_sake', 3, '핫카이산 토쿠베츠 혼죠조'),
  ('izakaya_sake', 4, '월계관 준마이'),
  ('izakaya_sake', 5, '하쿠시카 준마이'),
  ('izakaya_sake', 6, '닷사이 45 준마이 다이긴죠'),
  ('izakaya_sake', 7, '쿠보타 만쥬 준마이 다이긴죠'),
  ('izakaya_sake', 8, '닷사이 39 준마이 다이긴죠'),
  ('izakaya_sake', 9, '닷사이 23 준마이 다이긴죠'),
  ('izakaya_sake', 10, '오샤베리 쿠지라 준마이'),
  ('izakaya_sake', 11, '하나 기자쿠라 준마이 긴죠'),
  ('izakaya_sake', 12, '다카시미즈 죠우센 혼죠조'),
  ('izakaya_sake', 13, '북극곰의 눈물 준마이'),
  ('izakaya_sake', 14, '온나나카세 준마이 다이긴죠'),
  ('izakaya_sake', 15, '쿠보타 준마이 다이긴죠'),
  ('cvs_wine', 1, 'MMM! 까베르네 소비뇽 더블 오크'),
  ('cvs_wine', 2, '콘차이 토로 까시예로 델 디아블로 까베르네 소비뇽'),
  ('cvs_wine', 3, '몬테스 클래식 까베르네 소비뇽'),
  ('cvs_wine', 4, '러시안 잭 소비뇽 블랑'),
  ('cvs_wine', 5, '라나크 레인 말보로 소비뇽 블랑'),
  ('cvs_wine', 6, '꼬모 말보로 소비뇽 블랑'),
  ('cvs_wine', 7, '앨런스콧 앙리마티스 블루 누드'),
  ('cvs_wine', 8, 'MMM! 배비치 소비뇽 블랑'),
  ('cvs_wine', 9, '몬테스 클래식 샤르도네'),
  ('cvs_wine', 10, 'MMM! 생 미쉘 샤르도네'),
  ('cvs_wine', 11, '머드 하우스 말보로 소비뇽 블랑 2022'),
  ('cvs_wine', 12, '알타 감마 소비뇽 블랑'),
  ('cvs_wine', 13, '스톤 베이 쇼비뇽 블랑 2025'),
  ('cvs_wine', 14, '마르께스 데 테라보나 까바 브뤼'),
  ('mart_korean', 1, '화요 25'),
  ('mart_korean', 2, '일품진로 25'),
  ('mart_korean', 3, '원소주 스피릿'),
  ('mart_korean', 4, '복순도가 손막걸리'),
  ('mart_korean', 5, '이강주 25'),
  ('mart_korean', 6, '민속주 안동소주'),
  ('mart_korean', 7, '이화백주'),
  ('mart_korean', 8, '고흥 유자주 8'),
  ('mart_korean', 9, '독도'),
  ('mart_korean', 10, '지평탁주'),
  ('mart_korean', 11, '쌀은 원래 달다 9')
) as picked (lineup_key, sort_order, name)
join public.home_lineups lineup on lineup.lineup_key = picked.lineup_key
cross join lateral (
  select item.id
  from public.alcohol_items item
  where item.name_ko = picked.name
    and item.alcohol_category_id = lineup.alcohol_category_id
    and item.publish_status = 'published'
  order by item.id
  limit 1
) item
on conflict do nothing;

-- The home's cards: each shown lineup that has a published bottle, with how
-- many it has and the photos of its first three that have one.
create function public.soolgyul_get_home_lineups()
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select coalesce(jsonb_agg(jsonb_build_object(
      'key', lineup.lineup_key,
      'kind', category.category_key,
      'note', lineup.note,
      'count', jsonb_array_length(bottles.drinks),
      'photos', coalesce((
        select jsonb_agg(photo.url order by photo.place)
        from (
          select drink.value -> 'photo_url' as url, drink.ordinality as place
          from jsonb_array_elements(bottles.drinks) with ordinality as drink
          where drink.value ->> 'photo_url' is not null
          order by drink.ordinality
          limit 3
        ) photo), '[]'::jsonb)
    ) order by lineup.sort_order), '[]'::jsonb)
  from public.home_lineups lineup
  join public.alcohol_categories category on category.id = lineup.alcohol_category_id
  cross join lateral (
    select coalesce(jsonb_agg(shown.drink order by listed.sort_order), '[]'::jsonb) as drinks
    from public.home_lineup_drinks listed
    cross join lateral (
      select public.soolgyul_drink_view(listed.alcohol_item_id) as drink
    ) shown
    where listed.lineup_key = lineup.lineup_key
      and shown.drink is not null
  ) bottles
  where lineup.is_shown and jsonb_array_length(bottles.drinks) > 0
$function$;

revoke all on function public.soolgyul_get_home_lineups() from public, anon;
grant execute on function public.soolgyul_get_home_lineups() to authenticated, service_role;

-- One shown lineup with its published bottles as Drinks, in the list's
-- order; null for a key that is not one. The taste-fit function judges them.
create function public.soolgyul_get_home_lineup_for(p_key text)
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select jsonb_build_object(
    'key', lineup.lineup_key,
    'kind', category.category_key,
    'note', lineup.note,
    'drinks', coalesce((
      select jsonb_agg(shown.drink order by listed.sort_order)
      from public.home_lineup_drinks listed
      cross join lateral (
        select public.soolgyul_drink_view(listed.alcohol_item_id) as drink
      ) shown
      where listed.lineup_key = lineup.lineup_key
        and shown.drink is not null
    ), '[]'::jsonb))
  from public.home_lineups lineup
  join public.alcohol_categories category on category.id = lineup.alcohol_category_id
  where lineup.lineup_key = p_key and lineup.is_shown
$function$;

revoke all on function public.soolgyul_get_home_lineup_for(text) from public, anon, authenticated;
grant execute on function public.soolgyul_get_home_lineup_for(text) to service_role;
