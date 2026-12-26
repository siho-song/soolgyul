-- Native onboarding can also make an anonymous card. Keep the web origin
-- separately so a missing campaign never makes a native card a web lead.
set local lock_timeout = '5s';
alter table public.taste_card_generation_attempts add column web_origin boolean,
  add column web_with_search boolean,
  add column web_exposed_at timestamptz,
  add column web_search_opened_at timestamptz,
  add column web_fit jsonb,
  add column web_repeat_at timestamptz,
  add column web_repeat_click_at timestamptz;

-- The browser keeps the assignment across cards. The first exposure pins it
-- on the card as well, including cross-device QR visits. Lock only when saving,
-- never while the fit engine runs. Concurrent requests return the same winner.
create function public.soolgyul_visitor_search(
  p_result uuid, p_action text, p_with_search boolean, p_fit jsonb
) returns jsonb language plpgsql set search_path to ''
as $$
declare
  a public.taste_card_generation_attempts%rowtype;
  t timestamptz := statement_timestamp();
begin
  select * into a from public.taste_card_generation_attempts
  where result_summary_id = p_result and state = 'final'
    and anonymous_session_digest is not null and web_origin is true
    and conversion_expires_at > t
  for update;
  if not found then return null; end if;
  if a.web_exposed_at is null then
    if p_action <> 'expose' then return null; end if;
    a.web_with_search := p_with_search;
    a.web_exposed_at := t;
  elsif p_action <> 'expose' then
    if not a.web_with_search then return null; end if;
    if p_action in ('open','judge') then
      a.web_search_opened_at := coalesce(a.web_search_opened_at,t);
      if p_action = 'judge' then
        a.web_fit := coalesce(a.web_fit,p_fit);
      end if;
    elsif p_action in ('repeat','repeat_click') and a.web_fit is not null then
      a.web_repeat_at := coalesce(a.web_repeat_at,t);
      if p_action = 'repeat_click' then
        a.web_repeat_click_at := coalesce(a.web_repeat_click_at,t);
      end if;
    else
      return null;
    end if;
  end if;
  update public.taste_card_generation_attempts set
    web_with_search=a.web_with_search, web_exposed_at=a.web_exposed_at,
    web_search_opened_at=a.web_search_opened_at, web_fit=a.web_fit,
    web_repeat_at=a.web_repeat_at, web_repeat_click_at=a.web_repeat_click_at
  where id=a.id;
  return jsonb_build_object('with_search',a.web_with_search,
    'rows',case when a.web_fit is null then '[]'::jsonb else jsonb_build_array(a.web_fit) end);
end;
$$;
revoke all on function public.soolgyul_visitor_search(uuid,text,boolean,jsonb) from public,anon,authenticated;
grant execute on function public.soolgyul_visitor_search(uuid,text,boolean,jsonb) to service_role;

create function public.soolgyul_insight_acquisition(p_since timestamptz)
returns jsonb language sql stable set search_path to ''
as $$
  with members as (select * from public.soolgyul_insight_members()),
  web as (
    select a.created_at, a.anonymous_session_digest visitor, a.ad_campaign,
      coalesce(a.ios_clicked_at, a.android_clicked_at) is not null clicked,
      coalesce(a.ios_arrived_at, a.android_arrived_at) is not null received,
      m.id member_id, m.created_at joined
    from public.taste_card_generation_attempts a
    join public.taste_cards c on c.id = a.result_summary_id
    join public.drink_records r on r.id = c.drink_record_id
    left join members m on m.id = r.user_id
    where a.state = 'final' and a.anonymous_session_digest is not null
      and (r.user_id is null or m.id is not null)
      and coalesce(a.ad_campaign, '') !~ '^deploy_check'
      and (a.web_origin or a.ios_clicked_at is not null or a.android_clicked_at is not null
        or a.ios_arrived_at is not null or a.android_arrived_at is not null
        or (a.web_origin is null and a.ad_campaign is not null))
  ), trial as (
    select a.anonymous_session_digest visitor,
      (array_agg(a.web_with_search order by a.web_exposed_at,a.id))[1] variant,
      bool_or(a.web_search_opened_at is not null) searched,
      bool_or(a.web_fit is not null) judged,
      bool_or(a.web_repeat_at is not null) repeated,
      bool_or(a.web_repeat_click_at is not null) repeat_click,
      bool_or(coalesce(a.ios_clicked_at,a.android_clicked_at) is not null) clicked,
      bool_or(coalesce(a.ios_arrived_at,a.android_arrived_at) is not null or r.user_id is not null) arrived,
      bool_or(r.user_id is not null) saved
    from public.taste_card_generation_attempts a
    join public.taste_cards c on c.id=a.result_summary_id
    join public.drink_records r on r.id=c.drink_record_id
    where a.web_exposed_at is not null and coalesce(a.ad_campaign,'') !~ '^deploy_check'
      and (r.user_id is null or r.user_id in (select id from members))
    group by a.anonymous_session_digest having min(a.web_exposed_at) >= p_since
  ), campaigns as (
    select ad_campaign, count(distinct visitor) visitors,
      count(distinct visitor) filter (where clicked) taps,
      count(distinct visitor) filter (where received or member_id is not null) arrivals,
      count(distinct visitor) filter (where member_id is not null) saved,
      count(distinct member_id) filter (where joined >= created_at) signups
    from web where created_at >= p_since group by ad_campaign
  ), signups as (
    select m.id, coalesce(a.attributed, false) apple,
      exists(select 1 from web w where w.member_id = m.id and w.created_at <= m.created_at) via_web,
      exists(select 1 from public.drink_records r join public.taste_cards c on c.drink_record_id = r.id
             where r.user_id = m.id and c.lifecycle = 'final') saved
    from members m left join public.apple_ads_attributions a on a.user_id = m.id
    where m.created_at >= p_since
  )
  select public.soolgyul_insight_section('acquisition', '유입 경로',
    '최근 30일 안에 확인된 경로만 표시해요. 메타 앱 설치 광고는 광고 관리자에서 확인해 주세요. 미확인에는 광고 유입도 포함될 수 있어요.',
    jsonb_build_array(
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
        )) || jsonb_build_object('form','table','period',public.soolgyul_insight_span(p_since),'unit','건'),
      public.soolgyul_insight_table('web_search_usage', '검색한 뒤 다른 술도 찾았나요?',
        '검색 열기와 분석 완료는 B 전체 기준이에요. 재검색은 분석 완료 중, 안내 버튼 클릭은 재검색 중 비율이에요. 컴퓨터에서 QR을 연 경우도 안내 버튼 클릭에 포함해요.',
        '["검색 열기","분석 완료","재검색","안내 버튼 클릭"]', (
          select jsonb_build_array(public.soolgyul_insight_row('B · 검색 포함',jsonb_build_array(
            public.soolgyul_insight_cell(count(*) filter(where searched),count(*)),
            public.soolgyul_insight_cell(count(*) filter(where judged),count(*)),
            public.soolgyul_insight_cell(count(*) filter(where repeated),count(*) filter(where judged)),
            public.soolgyul_insight_cell(count(*) filter(where repeat_click),count(*) filter(where repeated))
          ))) from trial where variant
        )) || jsonb_build_object('form','table','period',public.soolgyul_insight_span(p_since),'unit','건'),
      public.soolgyul_insight_table('signup_sources', '신규 가입자가 남긴 기록',
        '가입 전에 만든 웹 카드를 계정에 저장했거나 Apple이 광고 설치로 확인한 경우예요. 둘 다 확인되면 따로 한 번만 세요.',
        '["가입", "카드 보유"]', (
          select jsonb_agg(public.soolgyul_insight_row(src.label, jsonb_build_array(
            public.soolgyul_insight_cell(n.total), public.soolgyul_insight_cell(n.saved, n.total)
          )) order by src.pos)
          from (values (1,'웹 카드', true, false), (2,'Apple Ads', false, true),
            (3,'웹 카드 + Apple Ads',true,true), (4,'미확인',false,false)) src(pos,label,via_web,apple)
          cross join lateral (
            select count(*) total, count(*) filter (where s.saved) saved from signups s
            where s.via_web = src.via_web and s.apple = src.apple
          ) n
        )) || jsonb_build_object('form','table','period',public.soolgyul_insight_span(p_since),'unit','명'),
      public.soolgyul_insight_table('web_campaigns', '웹 카드에서 앱까지',
        '카드를 만든 날 기준으로 캠페인별 익명 세션을 세요. 앱 확인은 링크 수신 또는 계정 저장이에요. 클릭 기록이 빠질 수 있어요. 신규 가입은 카드 생성 뒤 가입하고 저장한 계정 수예요.',
        '["카드 생성", "앱 클릭", "앱 확인", "계정 저장", "신규 가입"]', (
          select jsonb_agg(public.soolgyul_insight_row(coalesce(ad_campaign, '캠페인 정보 없음'),
            jsonb_build_array(public.soolgyul_insight_cell(visitors),
              public.soolgyul_insight_cell(taps, visitors),public.soolgyul_insight_cell(arrivals, visitors),
              public.soolgyul_insight_cell(saved, visitors),public.soolgyul_insight_cell(signups)))
            order by visitors desc, ad_campaign)
          from campaigns
        )) || jsonb_build_object('form','table','period',public.soolgyul_insight_span(p_since),'unit','건')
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
      e.arrived is not null as received, r.user_id is not null as saved
    from public.taste_card_generation_attempts a
    join public.taste_cards t on t.id = a.result_summary_id
    join public.drink_records r on r.id = t.drink_record_id
    cross join lateral (values
      ('iOS', a.ios_clicked_at, a.ios_arrived_at),
      ('안드로이드', a.android_clicked_at, a.android_arrived_at)
    ) e(platform, clicked, arrived)
    where a.anonymous_session_digest is not null and a.state = 'final'
      and e.clicked is not null
      and (r.user_id is null or r.user_id in (select id from public.soolgyul_insight_members()))
  ), visitors as (
    select visitor,
      (array_agg(platform order by clicked, id, platform))[1] as platform,
      min(clicked) <= statement_timestamp() - interval '24 hours' as mature,
      bool_or(received or saved) as confirmed, bool_or(saved) as saved
    from clicks group by visitor
    having min(clicked) >= since
  )
  select public.soolgyul_insight_table(
    'web_card', '웹 카드가 앱으로 이어졌나요?',
    '웹 카드에서 앱 열기를 누른 익명 세션을 첫 클릭 기기로 한 번 세요. '
      || '앱이 카드 링크를 받거나 계정에 저장되면 앱 확인에 포함해요. '
      || '미확인은 클릭한 지 24시간이 지난 세션 중 아직 확인되지 않은 비율이에요. '
      || '구버전 앱은 저장 전까지 확인되지 않아요. 카드 생성 후 30일간 집계해요.',
    '["클릭", "앱 확인", "계정 저장", "24시간 경과 미확인"]',
    jsonb_agg(public.soolgyul_insight_row(device.label, jsonb_build_array(
      public.soolgyul_insight_cell(n.clicked),
      public.soolgyul_insight_cell(n.confirmed, n.clicked),
      public.soolgyul_insight_cell(n.saved, n.clicked),
      public.soolgyul_insight_cell(n.unconfirmed, n.mature)
    )) order by device.position)
  ) || jsonb_build_object('form', 'table', 'period', public.soolgyul_insight_span(since), 'unit', '건')
  into handoff
  from (values (1,'iOS'), (2,'안드로이드'), (3,'전체')) device(position, label)
  cross join lateral (
    select count(*) as clicked, count(*) filter (where confirmed) as confirmed,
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
      public.soolgyul_insight_acquisition(greatest(since, statement_timestamp() - interval '30 days')),
      public.soolgyul_insight_choosing(since),
      public.soolgyul_insight_fit_check(),
      public.soolgyul_insight_missing(since),
      public.soolgyul_insight_friends(),
      public.soolgyul_insight_members_section()
    )
  );
end;
$$;
