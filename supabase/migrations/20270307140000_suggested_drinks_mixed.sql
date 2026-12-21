-- 주종을 고르지 않은 자주 찾는 술(온보딩과 기록하기 검색의 첫 화면)이 2병만 보였다: 다섯 이름 중
-- 셋(발베니 더블우드 12년, 조니워커 블랙 라벨, 닷사이 준마이 다이긴죠 45)이 카탈로그 이름 정리 뒤로
-- 어느 병과도 맞지 않았다. 네 주종의 인기 술을 세 병씩 섞은 12병으로 바꾸고, 이름은 운영 카탈로그에서
-- 확인했다. 와인 목록의 몬테스 알파도 지금 이름으로 고친다.
set local lock_timeout = '5s';

create or replace function public.soolgyul_get_suggested_drinks_for(
  p_user_id uuid,
  p_for_everyone boolean default false,
  p_kind text default null
) returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  with list as (
    select case p_kind
      when 'whisky' then array[
        '발베니 12년 더블우드',
        '조니워커 블루 라벨',
        '조니워커 12년 블랙 라벨',
        '글렌피딕 15년',
        '히비키 하모니',
        '발렌타인 21년',
        '글렌피딕 12년',
        '그란츠 트리플 우드',
        '맥캘란 18년 셰리 오크',
        '로얄살루트 21년']
      when 'wine' then array[
        '콘차이 토로 까시예로 델 디아블로 까베르네 소비뇽',
        '몬테스 알파 카버네 소비뇽',
        'G7 까베르네 소비뇽',
        '옐로우 테일 까베르네 소비뇽',
        '디아블로 데블스 카나발 레드',
        '1865 싱글 빈야드 까베르네 소비뇽',
        '카스텔로 델 포지오 모스카토 다스티',
        '클라우디 베이 소비뇽 블랑',
        '무초 마스 레드',
        '빌라 M 모스카토']
      when 'sake' then array[
        '간바레 오또상',
        '쿠보타 준마이 다이긴죠',
        '닷사이 23 준마이 다이긴죠',
        '닷사이 45 준마이 다이긴죠',
        '오제키 스모',
        '월계관 준마이',
        '시치다 준마이',
        '핫카이산 준마이 다이긴죠',
        '쿠보타 센쥬 긴죠',
        '하쿠시카 준마이']
      when 'korean_traditional' then array[
        '일품진로 25',
        '화요 25',
        '복순도가 손막걸리',
        '경탁주',
        '원소주',
        '해창 생막걸리',
        '이강주 25',
        '한산 소곡주',
        '문배술 40',
        '경주 법주']
      else case
        when p_kind is null and not coalesce(p_for_everyone, false) and exists (
          select 1 from public.users member
          where member.id = p_user_id and member.gender = 'female'
        ) then array[
          '칸티 모스카토 다스티 DOCG',
          '복순도가 손막걸리',
          '닷사이 45 준마이 다이긴죠',
          '조니워커 12년 블랙 라벨',
          '클라우디 베이 소비뇽 블랑',
          '화요 25',
          '간바레 오또상',
          '발베니 12년 더블우드',
          '빌라 M 모스카토',
          '경탁주',
          '쿠보타 준마이 다이긴죠',
          '글렌피딕 15년']
        when p_kind is null then array[
          '발베니 12년 더블우드',
          '클라우디 베이 소비뇽 블랑',
          '화요 25',
          '닷사이 45 준마이 다이긴죠',
          '조니워커 12년 블랙 라벨',
          '콘차이 토로 까시예로 델 디아블로 까베르네 소비뇽',
          '복순도가 손막걸리',
          '쿠보타 준마이 다이긴죠',
          '글렌피딕 15년',
          '카스텔로 델 포지오 모스카토 다스티',
          '일품진로 25',
          '간바레 오또상']
        else array[]::text[]
      end
    end as names
  )
  select coalesce(jsonb_agg(named.drink order by named.place), '[]'::jsonb)
  from list
  cross join lateral unnest(list.names) with ordinality as wanted (name, place)
  cross join lateral (
    select wanted.place, public.soolgyul_drink_view(item.id) as drink
    from public.alcohol_items item
    join public.alcohol_categories category on category.id = item.alcohol_category_id
    where item.name_ko = wanted.name
      and item.publish_status = 'published'
      and (p_kind is null or category.category_key = p_kind)
    order by item.id
    limit 1
  ) named
  where named.drink is not null
$function$;
