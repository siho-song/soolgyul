-- Keep the two ends of a web card link on its existing short-lived attempt.
-- A store install can delay the arrival. No link or conversion token is kept.
set local lock_timeout = '5s';

alter table public.taste_card_generation_attempts
  add column ios_clicked_at timestamptz,
  add column ios_arrived_at timestamptz,
  add column android_clicked_at timestamptz,
  add column android_arrived_at timestamptz;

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
      public.soolgyul_insight_choosing(since),
      public.soolgyul_insight_fit_check(),
      public.soolgyul_insight_missing(since),
      public.soolgyul_insight_friends(),
      public.soolgyul_insight_members_section()
    )
  );
end;
$$;
