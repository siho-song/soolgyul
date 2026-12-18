-- The friends table's note sent admins to GA's app_link_opened for share-link
-- opens, but that event counts taps on the web result's open-in-app button.
-- Share-link opens are not counted anywhere yet, so the note now says so.

create or replace function public.soolgyul_insight_friends()
returns jsonb
language sql stable
set search_path to ''
as $$
  with member as (select * from public.soolgyul_insight_members()),
  member_record as (
    select record.is_public
    from public.drink_records record
    join member on member.id = record.user_id
  )
  select public.soolgyul_insight_section(
    'friends',
    '친구',
    '기간과 상관없이 지금까지예요.',
    jsonb_build_array(public.soolgyul_insight_table(
      'friends',
      '친구 기능',
      '공유 링크가 열린 횟수는 아직 어디에서도 세지 않아요.',
      '["수"]',
      jsonb_build_array(
        public.soolgyul_insight_row('친구가 1명 이상인 회원', jsonb_build_array(
          public.soolgyul_insight_cell(
            (select count(*) from member
              where exists (
                select 1 from public.user_friends pair
                where member.id in (pair.user_low, pair.user_high)
              )),
            (select count(*) from member)
          ))),
        public.soolgyul_insight_row('친구 쌍', jsonb_build_array(
          public.soolgyul_insight_cell((
            select count(*) from public.user_friends pair
            where pair.user_low in (select id from member)
              or pair.user_high in (select id from member))))),
        public.soolgyul_insight_row('기다리는 친구 요청', jsonb_build_array(
          public.soolgyul_insight_cell((
            select count(*) from public.user_friend_requests request
            where request.requester_id in (select id from member))))),
        public.soolgyul_insight_row('한 병 공유 링크', jsonb_build_array(
          public.soolgyul_insight_cell((
            select count(*) from public.bottle_shares share
            where share.user_id in (select id from member))))),
        public.soolgyul_insight_row('친구에게 보이는 기록', jsonb_build_array(
          public.soolgyul_insight_cell(
            (select count(*) from member_record where is_public),
            (select count(*) from member_record)
          ))),
        public.soolgyul_insight_row('노트 반응', jsonb_build_array(
          public.soolgyul_insight_cell((
            select count(*) from public.note_reactions reaction
            where reaction.user_id in (select id from member)))))
      )
    ))
  );
$$;

revoke all on function public.soolgyul_insight_friends() from public, anon, authenticated;
