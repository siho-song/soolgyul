-- Separate actual card display from receipt. Keep only a signup's channel
-- with its saved record when short-lived anonymous attempts expire.
set local lock_timeout = '5s';

alter table public.taste_card_generation_attempts
  add column ad_source text check (char_length(ad_source) between 1 and 100),
  add column ad_medium text check (char_length(ad_medium) between 1 and 100),
  add column ad_content text check (char_length(ad_content) between 1 and 100),
  add column ios_displayed_at timestamptz,
  add column android_displayed_at timestamptz;

create table public.web_signup_records (
  drink_record_id uuid primary key references public.drink_records(id) on delete cascade,
  meta_web boolean not null
);
alter table public.web_signup_records enable row level security;
revoke all on public.web_signup_records from public, anon, authenticated;

-- Older links had only a campaign name. Explicit source/medium take precedence.
create function public.soolgyul_keep_web_signup(p_record uuid)
returns void language sql set search_path to ''
as $$
  insert into public.web_signup_records(drink_record_id, meta_web)
  select r.id, bool_or(coalesce((a.ad_source = 'meta' and a.ad_medium = 'paid')
    or (a.ad_source is null and a.ad_medium is null and a.ad_content is null
        and a.ad_campaign in ('web_onboarding_search','web_onboarding')), false))
  from public.drink_records r
  join public.users u on u.id=r.user_id
  join public.taste_cards c on c.drink_record_id=r.id
  join public.taste_card_generation_attempts a on a.result_summary_id=c.id
  where (p_record is null or r.id=p_record) and a.created_at<=u.age_confirmed_at
    and a.state='final' and a.anonymous_session_digest is not null
    and coalesce(a.ad_campaign,'') !~ '^deploy_check'
    and (a.web_origin or a.ios_clicked_at is not null or a.android_clicked_at is not null
      or a.ios_arrived_at is not null or a.android_arrived_at is not null
      or a.ios_displayed_at is not null or a.android_displayed_at is not null
      or (a.web_origin is null and a.ad_campaign is not null))
  group by r.id on conflict (drink_record_id) do nothing;
$$;
revoke all on function public.soolgyul_keep_web_signup(uuid) from public, anon, authenticated;

create function public.soolgyul_web_signup_on_claim()
returns trigger language plpgsql set search_path to ''
as $$
begin
  perform public.soolgyul_keep_web_signup(new.id);
  return new;
end;
$$;
revoke all on function public.soolgyul_web_signup_on_claim() from public, anon, authenticated;

create trigger web_signup_on_claim after update of user_id on public.drink_records
  for each row when (old.user_id is null and new.user_id is not null)
  execute function public.soolgyul_web_signup_on_claim();

select public.soolgyul_keep_web_signup(null);


create or replace function public.soolgyul_insight_acquisition(p_since timestamptz)
returns jsonb language sql stable set search_path to ''
as $$
  with members as (
    select m.id, m.created_at, u.age_confirmed_at as completed
    from public.soolgyul_insight_members() m join public.users u on u.id=m.id
  ),
  web as (
    select a.created_at, a.anonymous_session_digest visitor, a.ad_campaign, a.ad_source, a.ad_medium, a.ad_content,
      coalesce(a.ios_displayed_at, a.android_displayed_at) is not null displayed,
      coalesce(a.ios_clicked_at, a.android_clicked_at) is not null clicked,
      coalesce(a.ios_arrived_at, a.android_arrived_at, a.ios_displayed_at, a.android_displayed_at) is not null received,
      m.id member_id, m.completed joined
    from public.taste_card_generation_attempts a
    join public.taste_cards c on c.id = a.result_summary_id
    join public.drink_records r on r.id = c.drink_record_id
    left join members m on m.id = r.user_id
    where a.state = 'final' and a.anonymous_session_digest is not null
      and (r.user_id is null or m.id is not null)
      and coalesce(a.ad_campaign, '') !~ '^deploy_check'
      and (a.web_origin or a.ios_clicked_at is not null or a.android_clicked_at is not null
        or a.ios_arrived_at is not null or a.android_arrived_at is not null
        or a.ios_displayed_at is not null or a.android_displayed_at is not null
        or (a.web_origin is null and a.ad_campaign is not null))
  ), trial as (
    select a.anonymous_session_digest visitor,
      (array_agg(a.web_with_search order by a.web_exposed_at,a.id))[1] variant,
      bool_or(a.web_search_opened_at is not null) searched,
      bool_or(a.web_fit is not null) judged,
      bool_or(a.web_repeat_at is not null) repeated,
      bool_or(a.web_repeat_click_at is not null) repeat_click,
      bool_or(coalesce(a.ios_clicked_at,a.android_clicked_at) is not null) clicked,
      bool_or(coalesce(a.ios_arrived_at,a.android_arrived_at,a.ios_displayed_at,a.android_displayed_at) is not null or r.user_id is not null) arrived,
      bool_or(r.user_id is not null) saved
    from public.taste_card_generation_attempts a
    join public.taste_cards c on c.id=a.result_summary_id
    join public.drink_records r on r.id=c.drink_record_id
    where a.web_exposed_at is not null and coalesce(a.ad_campaign,'') !~ '^deploy_check'
      and (r.user_id is null or r.user_id in (select id from members))
    group by a.anonymous_session_digest having min(a.web_exposed_at) >= greatest(p_since, statement_timestamp() - interval '30 days')
  ), campaigns as (
    select ad_campaign, count(distinct visitor) visitors,
      count(distinct visitor) filter (where clicked) taps,
      count(distinct visitor) filter (where received or member_id is not null) arrivals,
      count(distinct visitor) filter (where member_id is not null) saved,
      count(distinct member_id) filter (where joined >= created_at) signups
    from web where created_at >= greatest(p_since, statement_timestamp() - interval '30 days') group by ad_campaign
  ), sessions as (
    select ad_campaign, visitor, bool_or(clicked) clicked,
      bool_or(received) received, bool_or(member_id is not null) saved
    from web where created_at >= greatest(p_since, statement_timestamp() - interval '30 days') group by ad_campaign, visitor
  ), creatives as (
    select ad_source, ad_medium, ad_campaign, ad_content,
      count(distinct visitor) visitors,
      count(distinct visitor) filter (where clicked) taps,
      count(distinct visitor) filter (where received) receipts,
      count(distinct visitor) filter (where displayed) displays,
      count(distinct visitor) filter (where member_id is not null) saved,
      count(distinct member_id) filter (where joined >= created_at) signups
    from web where created_at >= greatest(p_since, statement_timestamp() - interval '30 days') group by ad_source, ad_medium, ad_campaign, ad_content
  ), sources as (
    select m.id, m.completed,
      case
        when a.attributed and w.via_web then 'both'
        when a.attributed then 'apple'
        when w.meta_web then 'meta_web'
        when w.via_web then 'other_web'
        else 'unknown'
      end as channel
    from members m left join public.apple_ads_attributions a on a.user_id=m.id
    cross join lateral (
      select count(*) > 0 via_web,
        bool_or(wr.meta_web) meta_web
      from public.web_signup_records wr join public.drink_records r on r.id=wr.drink_record_id
      where r.user_id=m.id
    ) w
    where m.completed>=p_since
  ), activity as (
    select user_id, judged_at as happened from public.user_fit_judgments
    union all select user_id, created_at from public.user_saved_drinks
    union all select user_id, created_at from public.drink_records
    union all select user_id, occurred_at from public.drink_discovery_events
  ), signups as (
    select s.channel,
      (select count(distinct r.id) from public.drink_records r
        join public.taste_cards c on c.drink_record_id=r.id
        where r.user_id=s.id and c.lifecycle='final') as records,
      s.completed <= statement_timestamp() - interval '168 hours' as mature,
      exists(select 1 from activity e where e.user_id=s.id
        and e.happened>=s.completed+interval '24 hours'
        and e.happened<s.completed+interval '168 hours') as returned
    from sources s
  )
  select public.soolgyul_insight_section('acquisition', '유입 경로',
    '웹 행동은 최근 30일, 신규 가입 경로는 저장된 기록이 남아 있는 동안 집계해요. 메타 앱 광고의 성과는 광고 관리자에서 확인해 주세요. 미확인에는 자연 유입과 광고 유입이 섞여 있어요.',
    jsonb_build_array(
      public.soolgyul_insight_table('signup_sources', '가입 후에도 술결을 사용했나요?',
        '가입을 마친 계정을 한 번씩 세요. 메타 웹은 meta / paid 기준이며 출처·매체·소재가 없을 때만 기존 web_onboarding_search와 web_onboarding 캠페인명을 사용해요. 보관 기한이 지난 과거 경로는 누락될 수 있어요. 기록은 현재 보유한 카드 수예요. 재사용률은 가입 7일이 지난 회원 중 가입 24시간 후부터 7일 이내에 탐색·판정·저장·기록을 한 비율이에요.',
        '["가입", "1건 이상", "2건 이상", "7일 내 재사용"]', (
          select jsonb_agg(public.soolgyul_insight_row(src.label, jsonb_build_array(
            public.soolgyul_insight_cell(n.total), public.soolgyul_insight_cell(n.saved,n.total),
            public.soolgyul_insight_cell(n.extra,n.total), public.soolgyul_insight_cell(n.again,n.eligible)
          )) order by src.pos)
          from (values (1,'메타 웹 광고','meta_web'),(2,'Apple Ads','apple'),
            (3,'기타 웹 카드','other_web'),(4,'웹 카드 + Apple Ads','both'),
            (5,'미확인','unknown'),(6,'전체',null)) src(pos,label,channel)
          cross join lateral (
            select count(*) total, count(*) filter(where records>=1) saved,
              count(*) filter(where records>=2) extra,
              count(*) filter(where mature) eligible,
              count(*) filter(where mature and returned) again
            from signups s where src.channel is null or s.channel=src.channel
          ) n
        )) || jsonb_build_object('form','table','period',public.soolgyul_insight_span(p_since),'unit','명'),
      public.soolgyul_insight_table('web_dropoff','웹 카드 연결이 어디서 멈췄나요?',
        '캠페인마다 익명 세션을 한 번씩 세요. 클릭 없이 수신 또는 저장된 경우는 마지막 열에만 포함해요. 앱 미확인은 설치 포기와 연결 실패를 모두 포함할 수 있어요.',
        '["클릭 전","클릭 후 미확인","수신 후 미저장","클릭 후 저장","클릭 기록 누락"]', (
          select jsonb_agg(public.soolgyul_insight_row(coalesce(ad_campaign,'캠페인 정보 없음'),
            jsonb_build_array(public.soolgyul_insight_cell(no_click),
              public.soolgyul_insight_cell(unconfirmed),public.soolgyul_insight_cell(not_saved),
              public.soolgyul_insight_cell(saved),public.soolgyul_insight_cell(missing)))
            order by total desc, ad_campaign)
          from (
            select ad_campaign, count(*) total,
              count(*) filter(where not clicked and not received and not saved) no_click,
              count(*) filter(where clicked and not received and not saved) unconfirmed,
              count(*) filter(where clicked and received and not saved) not_saved,
              count(*) filter(where clicked and saved) saved,
              count(*) filter(where not clicked and (received or saved)) missing
            from sessions group by ad_campaign
          ) breakdown
        )) || jsonb_build_object('form','table','period',public.soolgyul_insight_span(greatest(p_since, statement_timestamp() - interval '30 days')),'unit','건'),
      public.soolgyul_insight_table('web_search_ab', '검색을 넣으면 앱으로 더 많이 넘어가나요?',
        '처음 순위를 본 익명 세션 기준이에요. 앱 확인은 카드 링크 수신 또는 계정 저장이에요. 계정 저장률은 순위를 본 전체 세션 중 로그인 후 웹 카드를 저장한 비율이에요.',
        '["순위 노출","앱 클릭","앱 확인","계정 저장"]', (
          select jsonb_agg(public.soolgyul_insight_row(g.label,jsonb_build_array(
            public.soolgyul_insight_cell(n.total),public.soolgyul_insight_cell(n.clicked,n.total),
            public.soolgyul_insight_cell(n.arrived,n.total),public.soolgyul_insight_cell(n.saved,n.total)
          )) order by g.variant)
          from (values (false,'A · 순위만'),(true,'B · 검색 포함')) g(variant,label)
          cross join lateral (
            select count(*) total,count(*) filter(where clicked) clicked,
              count(*) filter(where arrived) arrived,count(*) filter(where saved) saved
            from trial where variant=g.variant
          ) n
        )) || jsonb_build_object('form','table','period',public.soolgyul_insight_span(greatest(p_since, statement_timestamp() - interval '30 days')),'unit','건'),
      public.soolgyul_insight_table('web_search_usage', '검색한 뒤 다른 술도 찾았나요?',
        '검색 열기와 분석 완료는 B 전체 기준이에요. 재검색은 분석 완료 중, 안내 버튼 클릭은 재검색 중 비율이에요. 컴퓨터에서 QR을 연 경우도 안내 버튼 클릭에 포함해요.',
        '["검색 열기","분석 완료","재검색","안내 버튼 클릭"]', (
          select jsonb_build_array(public.soolgyul_insight_row('B · 검색 포함',jsonb_build_array(
            public.soolgyul_insight_cell(count(*) filter(where searched),count(*)),
            public.soolgyul_insight_cell(count(*) filter(where judged),count(*)),
            public.soolgyul_insight_cell(count(*) filter(where repeated),count(*) filter(where judged)),
            public.soolgyul_insight_cell(count(*) filter(where repeat_click),count(*) filter(where repeated))
          ))) from trial where variant
        )) || jsonb_build_object('form','table','period',public.soolgyul_insight_span(greatest(p_since, statement_timestamp() - interval '30 days')),'unit','건'),
      public.soolgyul_insight_table('web_creatives', '광고 소재별 웹 카드 연결',
        '출처 / 매체 / 캠페인 / 소재 순서예요. 빈 항목은 –로 표시해요. 신규 가입은 계정 수, 나머지는 해당 행동이 확인된 익명 세션 수예요. 전송 누락으로 앞 단계가 적을 수 있어요. 카드 표시는 새 앱에서 전체 카드를 연 경우에만 집계해요.',
        '["카드 생성","앱 클릭","링크 수신","카드 표시","계정 저장","신규 가입"]', (
          select jsonb_agg(public.soolgyul_insight_row(
            concat_ws(' / ',coalesce(ad_source,'–'),coalesce(ad_medium,'–'),coalesce(ad_campaign,'–'),coalesce(ad_content,'–')),
            jsonb_build_array(public.soolgyul_insight_cell(visitors),public.soolgyul_insight_cell(taps),
              public.soolgyul_insight_cell(receipts),public.soolgyul_insight_cell(displays),
              public.soolgyul_insight_cell(saved),public.soolgyul_insight_cell(signups)))
            order by visitors desc, ad_source,ad_medium,ad_campaign,ad_content)
          from creatives
        )) || jsonb_build_object('form','table','period',public.soolgyul_insight_span(greatest(p_since, statement_timestamp() - interval '30 days')),'unit','건'),
      public.soolgyul_insight_table('web_campaigns', '웹 카드에서 앱까지',
        '카드를 만든 날 기준으로 캠페인별 익명 세션을 세요. 앱 확인은 링크 수신 또는 계정 저장이에요. 클릭 기록이 빠질 수 있어요. 신규 가입은 카드 생성 뒤 가입하고 저장한 계정 수예요.',
        '["카드 생성", "앱 클릭", "앱 확인", "계정 저장", "신규 가입"]', (
          select jsonb_agg(public.soolgyul_insight_row(coalesce(ad_campaign, '캠페인 정보 없음'),
            jsonb_build_array(public.soolgyul_insight_cell(visitors),
              public.soolgyul_insight_cell(taps, visitors),public.soolgyul_insight_cell(arrivals, visitors),
              public.soolgyul_insight_cell(saved, visitors),public.soolgyul_insight_cell(signups)))
            order by visitors desc, ad_campaign)
          from campaigns
        )) || jsonb_build_object('form','table','period',public.soolgyul_insight_span(greatest(p_since, statement_timestamp() - interval '30 days')),'unit','건')
    )
  );
$$;
revoke all on function public.soolgyul_insight_acquisition(timestamptz) from public, anon, authenticated;

create or replace function public.soolgyul_admin_insights(p_days integer)
returns jsonb
language plpgsql stable security definer
set search_path to ''
as $$
declare
  since timestamptz;
  funnel jsonb;
  handoff jsonb;
begin
  if not public.soolgyul_admin_has_role(array['admin']) then
    raise exception 'admin_role_required' using errcode = '42501';
  end if;
  if p_days is not null and p_days not in (7, 30) then
    raise exception 'insights_days_invalid' using errcode = '22023';
  end if;
  since := case
    when p_days is null then '-infinity'::timestamptz
    else statement_timestamp() - make_interval(days => p_days)
  end;
  funnel := public.soolgyul_insight_funnel(since);
  -- Count a session once on the device of its first click. Only cards that
  -- were clicked can complete it. Older apps can save without a receipt.
  with clicks as (
    select a.anonymous_session_digest as visitor, a.id, e.platform, e.clicked,
      e.displayed is not null as displayed, coalesce(e.arrived,e.displayed) is not null as received, r.user_id is not null as saved
    from public.taste_card_generation_attempts a
    join public.taste_cards t on t.id = a.result_summary_id
    join public.drink_records r on r.id = t.drink_record_id
    cross join lateral (values
      ('iOS', a.ios_clicked_at, a.ios_arrived_at,a.ios_displayed_at),
      ('안드로이드', a.android_clicked_at, a.android_arrived_at,a.android_displayed_at)
    ) e(platform, clicked, arrived, displayed)
    where a.anonymous_session_digest is not null and a.state = 'final'
      and e.clicked is not null and coalesce(a.ad_campaign,'') !~ '^deploy_check'
      and (r.user_id is null or r.user_id in (select id from public.soolgyul_insight_members()))
  ), visitors as (
    select visitor,
      (array_agg(platform order by clicked, id, platform))[1] as platform,
      min(clicked) <= statement_timestamp() - interval '24 hours' as mature,
      bool_or(displayed) as displayed, bool_or(received) as received,
      bool_or(received or saved) as confirmed, bool_or(saved) as saved
    from clicks group by visitor
    having min(clicked) >= since
  )
  select public.soolgyul_insight_table(
    'web_card', '웹 카드가 앱으로 이어졌나요?',
    '웹 카드에서 앱 열기를 누른 익명 세션을 첫 클릭 기기로 한 번 세요. '
      || '앱이 카드 링크를 받거나 계정에 저장되면 앱 확인에 포함해요. '
      || '미확인은 클릭한 지 24시간이 지난 세션 중 아직 확인되지 않은 비율이에요. '
      || '카드 표시는 새 앱에서 전체 카드를 연 경우예요. 구버전은 저장 전까지 확인되지 않을 수 있어요. 카드 생성 후 30일간 집계해요.',
    '["클릭", "앱 확인", "계정 저장", "24시간 경과 미확인", "링크 수신", "카드 표시"]',
    jsonb_agg(public.soolgyul_insight_row(device.label, jsonb_build_array(
      public.soolgyul_insight_cell(n.clicked),
      public.soolgyul_insight_cell(n.confirmed, n.clicked),
      public.soolgyul_insight_cell(n.saved, n.clicked),
      public.soolgyul_insight_cell(n.unconfirmed, n.mature),
      public.soolgyul_insight_cell(n.received, n.clicked), public.soolgyul_insight_cell(n.displayed,n.clicked)
    )) order by device.position)
  ) || jsonb_build_object('form', 'table', 'period', public.soolgyul_insight_span(greatest(since, statement_timestamp() - interval '30 days')), 'unit', '건')
  into handoff
  from (values (1,'iOS'), (2,'안드로이드'), (3,'전체')) device(position, label)
  cross join lateral (
    select count(*) filter(where received) as received, count(*) filter(where displayed) as displayed,
      count(*) as clicked, count(*) filter (where confirmed) as confirmed,
      count(*) filter (where saved) as saved, count(*) filter (where mature) as mature,
      count(*) filter (where mature and not confirmed) as unconfirmed
    from visitors where device.label = '전체' or platform = device.label
  ) n;

  return jsonb_build_object(
    'days', p_days,
    'generated_at', statement_timestamp(),
    'sections', jsonb_build_array(
      public.soolgyul_insight_overview(since),
      jsonb_set(funnel, '{tables}', (funnel->'tables') || jsonb_build_array(handoff)),
      public.soolgyul_insight_acquisition(since),
      public.soolgyul_insight_choosing(since),
      public.soolgyul_insight_fit_check(),
      public.soolgyul_insight_missing(since),
      public.soolgyul_insight_friends(),
      public.soolgyul_insight_members_section()
    )
  );
end;
$$;
