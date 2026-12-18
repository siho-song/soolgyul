-- The admin web's 데이터 page: what members do, counted by the server and
-- shown as tables. Only numbers leave the database, never a member's name,
-- address or rows of their own; a free-text answer (a search, a place of
-- purchase) is shown only when two or more people wrote it. Admin and staff
-- accounts, and accounts disabled or being deleted, are not counted.
-- Each screen is one function below; the admin calls the last one, which
-- checks the role and puts them together. The server also writes every
-- title and label, so the page only draws what it is given.
set local lock_timeout = '5s';

-- The parts every table is made of.
create function public.soolgyul_insight_cell(p_value numeric, p_of bigint default null)
returns jsonb
language sql immutable
set search_path to ''
as $$
  select jsonb_build_object('value', p_value, 'of', p_of);
$$;

create function public.soolgyul_insight_row(p_label text, p_cells jsonb)
returns jsonb
language sql immutable
set search_path to ''
as $$
  select jsonb_build_object('label', p_label, 'cells', p_cells);
$$;

create function public.soolgyul_insight_table(
  p_key text,
  p_title text,
  p_note text,
  p_columns jsonb,
  p_rows jsonb
)
returns jsonb
language sql immutable
set search_path to ''
as $$
  select jsonb_build_object(
    'key', p_key,
    'title', p_title,
    'note', p_note,
    'columns', p_columns,
    'rows', coalesce(p_rows, '[]'::jsonb)
  );
$$;

create function public.soolgyul_insight_section(
  p_key text,
  p_title text,
  p_note text,
  p_tables jsonb
)
returns jsonb
language sql immutable
set search_path to ''
as $$
  select jsonb_build_object(
    'key', p_key,
    'title', p_title,
    'note', p_note,
    'tables', p_tables
  );
$$;

-- The Monday a moment falls in, by the Korean calendar.
create function public.soolgyul_insight_week(p_at timestamptz)
returns date
language sql stable
set search_path to ''
as $$
  select date_trunc('week', p_at at time zone 'Asia/Seoul')::date;
$$;

-- The members who are counted.
create function public.soolgyul_insight_members()
returns table (id uuid, created_at timestamptz, birth_date date, gender text)
language sql stable
set search_path to ''
as $$
  select account.id, account.created_at, account.birth_date, account.gender
  from public.users account
  join auth.users auth_account on auth_account.id = account.id
  where account.purged_at is null
    and account.deletion_requested_at is null
    and account.disabled_at is null
    and lower(coalesce(auth_account.raw_app_meta_data ->> 'soolgyul_staff', '')) <> 'true'
    and not exists (
      select 1 from public.admin_user_roles role
      where role.user_id = account.id
    );
$$;

-- When a counted member did something: signed in, judged a photo, made a
-- card or saved a drink. Sign-ins are kept three months.
create function public.soolgyul_insight_activity()
returns table (user_id uuid, at timestamptz)
language sql stable
set search_path to ''
as $$
  select acted.user_id, acted.at
  from (
    select sign_in.user_id, sign_in.occurred_at as at from public.sign_in_records sign_in
    union all
    select judgment.user_id, judgment.judged_at from public.user_fit_judgments judgment
    union all
    select record.user_id, record.created_at from public.drink_records record
    where record.user_id is not null
    union all
    select saved.user_id, saved.created_at from public.user_saved_drinks saved
  ) acted
  join public.soolgyul_insight_members() member on member.id = acted.user_id;
$$;

create function public.soolgyul_insight_overview(p_since timestamptz)
returns jsonb
language sql stable
set search_path to ''
as $$
  with member as (select * from public.soolgyul_insight_members()),
  activity as (select * from public.soolgyul_insight_activity()),
  card as (
    select record.created_at
    from public.drink_records record
    join public.taste_cards card on card.drink_record_id = record.id
    where record.user_id is null
      or record.user_id in (select id from member)
  ),
  judgment as (
    select judgment.judged_at
    from public.user_fit_judgments judgment
    join member on member.id = judgment.user_id
  ),
  saved as (
    select saved.created_at
    from public.user_saved_drinks saved
    join member on member.id = saved.user_id
  ),
  week as (
    select public.soolgyul_insight_week(statement_timestamp()) - 7 * back as start
    from generate_series(0, 11) back
  )
  select public.soolgyul_insight_section(
    'overview',
    '한눈에',
    null,
    jsonb_build_array(
      public.soolgyul_insight_table(
        'totals',
        '고른 기간의 숫자',
        '지금 회원 수만 기간과 상관없어요. 카드는 비회원이 만든 것도 셉니다. '
          || '활동 회원은 로그인·판정·카드·저장 중 하나라도 한 회원이에요.',
        '["수"]',
        jsonb_build_array(
          public.soolgyul_insight_row('지금 회원 수', jsonb_build_array(
            public.soolgyul_insight_cell((select count(*) from member)))),
          public.soolgyul_insight_row('새 회원', jsonb_build_array(
            public.soolgyul_insight_cell((select count(*) from member where created_at >= p_since)))),
          public.soolgyul_insight_row('활동 회원', jsonb_build_array(
            public.soolgyul_insight_cell((select count(distinct user_id) from activity where at >= p_since)))),
          public.soolgyul_insight_row('카드', jsonb_build_array(
            public.soolgyul_insight_cell((select count(*) from card where created_at >= p_since)))),
          public.soolgyul_insight_row('판정', jsonb_build_array(
            public.soolgyul_insight_cell((select count(*) from judgment where judged_at >= p_since)))),
          public.soolgyul_insight_row('저장', jsonb_build_array(
            public.soolgyul_insight_cell((select count(*) from saved where created_at >= p_since))))
        )
      ),
      public.soolgyul_insight_table(
        'weekly',
        '주별 추이 (최근 12주)',
        '월요일부터 일요일까지, 한국 시간이에요. 판정은 회원마다 최근 50개만 남아서 많이 쓰는 회원은 적게 잡혀요.',
        '["새 회원", "활동 회원", "카드", "판정"]',
        (
          select jsonb_agg(public.soolgyul_insight_row(
            to_char(week.start, 'MM/DD') || ' 주',
            jsonb_build_array(
              public.soolgyul_insight_cell((
                select count(*) from member
                where public.soolgyul_insight_week(member.created_at) = week.start)),
              public.soolgyul_insight_cell((
                select count(distinct activity.user_id) from activity
                where public.soolgyul_insight_week(activity.at) = week.start)),
              public.soolgyul_insight_cell((
                select count(*) from card
                where public.soolgyul_insight_week(card.created_at) = week.start)),
              public.soolgyul_insight_cell((
                select count(*) from judgment
                where public.soolgyul_insight_week(judgment.judged_at) = week.start))
            )
          ) order by week.start desc)
          from week
        )
      )
    )
  );
$$;

-- Of the members who joined in the period, how many reached each step.
create function public.soolgyul_insight_funnel(p_since timestamptz)
returns jsonb
language sql stable
set search_path to ''
as $$
  with cohort as (
    select member.id, member.created_at
    from public.soolgyul_insight_members() member
    where member.created_at >= p_since
  ),
  activity as (select * from public.soolgyul_insight_activity()),
  -- A return is counted only for members whose second week has passed and
  -- whose sign-ins are still kept.
  settled as (
    select * from cohort
    where created_at <= statement_timestamp() - interval '14 days'
      and created_at >= statement_timestamp() - interval '90 days'
  ),
  joined as (select count(*) as n from cohort)
  select public.soolgyul_insight_section(
    'funnel',
    '단계별 전환',
    '고른 기간에 가입한 회원이 어디까지 갔는지예요.',
    jsonb_build_array(public.soolgyul_insight_table(
      'steps',
      '가입한 회원의 단계',
      '다시 옴은 가입한 지 2주가 지났고 90일이 안 된 회원만 셉니다. 로그인 기록이 3개월만 남기 때문이에요.',
      '["회원"]',
      jsonb_build_array(
        public.soolgyul_insight_row('가입', jsonb_build_array(
          public.soolgyul_insight_cell((select n from joined), (select n from joined)))),
        public.soolgyul_insight_row('첫 카드', jsonb_build_array(
          public.soolgyul_insight_cell((
            select count(*) from cohort
            where exists (
              select 1 from public.drink_records record
              join public.taste_cards card on card.drink_record_id = record.id
              where record.user_id = cohort.id
            )), (select n from joined)))),
        public.soolgyul_insight_row('첫 판정', jsonb_build_array(
          public.soolgyul_insight_cell((
            select count(*) from cohort
            where exists (
              select 1 from public.user_fit_judgments judgment
              where judgment.user_id = cohort.id
            )), (select n from joined)))),
        public.soolgyul_insight_row('첫 저장', jsonb_build_array(
          public.soolgyul_insight_cell((
            select count(*) from cohort
            where exists (
              select 1 from public.user_saved_drinks saved
              where saved.user_id = cohort.id
            )), (select n from joined)))),
        public.soolgyul_insight_row('가입 둘째 주에 다시 옴', jsonb_build_array(
          public.soolgyul_insight_cell((
            select count(*) from settled
            where exists (
              select 1 from activity
              where activity.user_id = settled.id
                and activity.at >= settled.created_at + interval '7 days'
                and activity.at < settled.created_at + interval '14 days'
            )), (select count(*) from settled))))
      )
    ))
  );
$$;

-- Whether members come back, by the week they joined, and whether judging
-- a photo in the first week goes with coming back.
create function public.soolgyul_insight_returns()
returns jsonb
language sql stable
set search_path to ''
as $$
  with member as (select * from public.soolgyul_insight_members()),
  activity as (select * from public.soolgyul_insight_activity()),
  week as (
    select public.soolgyul_insight_week(statement_timestamp()) - 7 * back as start
    from generate_series(0, 11) back
  ),
  -- Active in the n-th week after joining: days 7n to 7n + 6.
  returned as (
    select week.start, later.n,
      count(*) filter (where exists (
        select 1 from activity
        where activity.user_id = member.id
          and activity.at >= member.created_at + make_interval(days => 7 * later.n)
          and activity.at < member.created_at + make_interval(days => 7 * later.n + 7)
      )) as members
    from week
    cross join (values (1), (2), (4)) later (n)
    left join member on public.soolgyul_insight_week(member.created_at) = week.start
    group by week.start, later.n
  ),
  first_week as (
    select
      exists (
        select 1 from public.user_fit_judgments judgment
        where judgment.user_id = member.id
          and judgment.judged_at < member.created_at + interval '7 days'
      ) as judged,
      exists (
        select 1 from activity
        where activity.user_id = member.id
          and activity.at >= member.created_at + interval '7 days'
          and activity.at < member.created_at + interval '28 days'
      ) as came_back
    from member
    where member.created_at <= statement_timestamp() - interval '28 days'
      and member.created_at >= statement_timestamp() - interval '90 days'
  )
  select public.soolgyul_insight_section(
    'returns',
    '재방문',
    '기간과 상관없이 최근 가입한 회원을 봐요.',
    jsonb_build_array(
      public.soolgyul_insight_table(
        'cohorts',
        '가입한 주별로 다시 온 회원',
        'n주 뒤는 가입하고 7n일째부터 7일 동안 한 번이라도 활동한 회원이에요. 아직 그 주가 다 지나지 않았으면 비워 둬요.',
        '["가입", "1주 뒤", "2주 뒤", "4주 뒤"]',
        (
          select jsonb_agg(public.soolgyul_insight_row(
            to_char(week.start, 'MM/DD') || ' 주',
            jsonb_build_array(public.soolgyul_insight_cell(joined.n)) || (
              select jsonb_agg(public.soolgyul_insight_cell(
                case when week.start + 7 + 7 * (returned.n + 1) <= (statement_timestamp() at time zone 'Asia/Seoul')::date
                  then returned.members end,
                joined.n
              ) order by returned.n)
              from returned
              where returned.start = week.start
            )
          ) order by week.start desc)
          from week
          cross join lateral (
            select count(*) as n from member
            where public.soolgyul_insight_week(member.created_at) = week.start
          ) joined
        )
      ),
      public.soolgyul_insight_table(
        'first_week',
        '첫 주에 판정한 회원이 더 남을까',
        '가입한 지 28일이 지났고 90일이 안 된 회원이에요. 다시 옴은 가입 2주째부터 4주째 사이에 한 번이라도 활동한 것이에요.',
        '["회원", "다시 옴"]',
        (
          select jsonb_agg(public.soolgyul_insight_row(
            choice.label,
            jsonb_build_array(
              public.soolgyul_insight_cell(counted.members),
              public.soolgyul_insight_cell(counted.came_back, counted.members)
            )
          ) order by choice.judged desc)
          from (values (true, '첫 주에 판정함'), (false, '첫 주에 판정 안 함')) choice (judged, label)
          cross join lateral (
            select count(*) as members,
              count(*) filter (where first_week.came_back) as came_back
            from first_week
            where first_week.judged = choice.judged
          ) counted
        )
      )
    )
  );
$$;

-- What people looked for and did not find.
create function public.soolgyul_insight_missing(p_since timestamptz)
returns jsonb
language sql stable
set search_path to ''
as $$
  with event as (
    select event.*
    from public.drink_discovery_events event
    where event.occurred_at >= p_since
      and (event.user_id is null
        or event.user_id in (select id from public.soolgyul_insight_members()))
  ),
  label_event as (
    select kind, count(*) as n from event
    where kind in ('label_match', 'label_miss', 'label_pick')
    group by kind
  ),
  label_total as (select coalesce(sum(n), 0)::bigint as n from label_event),
  label_read as (
    select state, count(*) as n
    from public.label_reads
    where created_at >= p_since
    group by state
  )
  select public.soolgyul_insight_section(
    'missing',
    '없는 술',
    null,
    jsonb_build_array(
      public.soolgyul_insight_table(
        'empty_searches',
        '결과가 없던 검색어',
        '두 사람 이상이 친 검색어만 보여요. 비회원 검색은 한 번을 한 사람으로 셉니다.',
        '["사람"]',
        (
          select jsonb_agg(public.soolgyul_insight_row(
            searched.term,
            jsonb_build_array(public.soolgyul_insight_cell(searched.people))
          ) order by searched.people desc, searched.term)
          from (
            select lower(btrim(query_text)) as term,
              count(distinct coalesce(user_id::text, id::text)) as people
            from event
            where kind = 'search_empty' and btrim(coalesce(query_text, '')) <> ''
            group by 1
            having count(distinct coalesce(user_id::text, id::text)) >= 2
            order by people desc, term
            limit 20
          ) searched
        )
      ),
      public.soolgyul_insight_table(
        'label_finds',
        '라벨 사진으로 찾기',
        null,
        '["번"]',
        (
          select jsonb_agg(public.soolgyul_insight_row(
            choice.label,
            jsonb_build_array(public.soolgyul_insight_cell(
              coalesce((select n from label_event where kind = choice.kind), 0),
              (select n from label_total)
            ))
          ) order by choice.place)
          from (values
            (1, 'label_match', '찾음'),
            (2, 'label_miss', '못 찾음'),
            (3, 'label_pick', '후보에서 직접 고름')
          ) choice (place, kind, label)
        )
      ),
      public.soolgyul_insight_table(
        'label_reads',
        '라벨로 못 찾은 병 사진',
        '사진이 계정과 이어지지 않아서 직원이 찍은 사진도 섞여요.',
        '["장"]',
        (
          select jsonb_agg(public.soolgyul_insight_row(
            choice.label,
            jsonb_build_array(public.soolgyul_insight_cell(
              coalesce((select n from label_read where state = choice.state), 0)
            ))
          ) order by choice.place)
          from (values
            (1, 'preparing', '조사 기다림'),
            (2, 'temporary', '임시 상품으로 올림'),
            (3, 'matched', '이름으로 찾음'),
            (4, 'done', '처리 끝'),
            (5, 'dismissed', '버림')
          ) choice (place, state, label)
        )
      )
    )
  );
$$;

-- Where and what members choose.
create function public.soolgyul_insight_choosing(p_since timestamptz)
returns jsonb
language sql stable
set search_path to ''
as $$
  with member as (select * from public.soolgyul_insight_members()),
  judgment as (
    select judgment.*
    from public.user_fit_judgments judgment
    join member on member.id = judgment.user_id
    where judgment.judged_at >= p_since
  ),
  judged_drink as (
    select category.name_ko as kind
    from judgment
    cross join lateral unnest(judgment.drink_ids) found (id)
    join public.alcohol_items item on item.id = found.id
    join public.alcohol_categories category on category.id = item.alcohol_category_id
  ),
  note as (
    select record.user_id, tasting.purchase_place, tasting.purchase_price_won, tasting.purchase_price_unit
    from public.tasting_notes tasting
    join public.drink_records record on record.id = tasting.drink_record_id
    join member on member.id = record.user_id
    where record.created_at >= p_since
  ),
  priced as (
    select case
      when purchase_price_won < 20000 then 1
      when purchase_price_won < 50000 then 2
      when purchase_price_won < 100000 then 3
      else 4
    end as band
    from note
    where purchase_price_won is not null
      and purchase_price_unit is distinct from 'glass'
  )
  select public.soolgyul_insight_section(
    'choosing',
    '고르는 곳',
    null,
    jsonb_build_array(
      public.soolgyul_insight_table(
        'sources',
        '어떤 사진으로 판정했나',
        '술병은 가게 진열대, 메뉴판은 바·식당에서 쓰는 경우가 많아요.',
        '["판정"]',
        (
          select jsonb_agg(public.soolgyul_insight_row(
            choice.label,
            jsonb_build_array(public.soolgyul_insight_cell(
              (select count(*) from judgment where source = choice.source),
              (select count(*) from judgment)
            ))
          ) order by choice.place)
          from (values
            (1, 'bottle', '술병 사진'),
            (2, 'menu', '메뉴판 사진'),
            (3, 'album', '앨범 사진')
          ) choice (place, source, label)
        )
      ),
      public.soolgyul_insight_table(
        'kinds',
        '판정한 술의 주종',
        null,
        '["술"]',
        (
          select jsonb_agg(public.soolgyul_insight_row(
            counted.kind,
            jsonb_build_array(public.soolgyul_insight_cell(
              counted.n, (select count(*) from judged_drink)
            ))
          ) order by counted.n desc, counted.kind)
          from (select kind, count(*) as n from judged_drink group by kind) counted
        )
      ),
      public.soolgyul_insight_table(
        'top_saved',
        '많이 저장한 술',
        null,
        '["회원"]',
        (
          select jsonb_agg(public.soolgyul_insight_row(
            counted.name,
            jsonb_build_array(public.soolgyul_insight_cell(counted.members))
          ) order by counted.members desc, counted.name)
          from (
            select item.name_ko as name, count(distinct saved.user_id) as members
            from public.user_saved_drinks saved
            join member on member.id = saved.user_id
            join public.alcohol_items item on item.id = saved.alcohol_item_id
            where saved.created_at >= p_since
            group by item.id, item.name_ko
            order by members desc, item.name_ko
            limit 10
          ) counted
        )
      ),
      public.soolgyul_insight_table(
        'places',
        '기록에 적은 구매처',
        '두 사람 이상이 적은 곳만 보여요.',
        '["회원"]',
        (
          select jsonb_agg(public.soolgyul_insight_row(
            counted.place,
            jsonb_build_array(public.soolgyul_insight_cell(counted.members))
          ) order by counted.members desc, counted.place)
          from (
            select lower(purchase_place) as place, count(distinct user_id) as members
            from note
            where purchase_place is not null
            group by 1
            having count(distinct user_id) >= 2
            order by members desc, place
            limit 10
          ) counted
        )
      ),
      public.soolgyul_insight_table(
        'prices',
        '기록에 적은 병 가격',
        '잔 가격으로 적은 옛 기록은 빼요.',
        '["기록"]',
        (
          select jsonb_agg(public.soolgyul_insight_row(
            choice.label,
            jsonb_build_array(public.soolgyul_insight_cell(
              (select count(*) from priced where band = choice.band),
              (select count(*) from priced)
            ))
          ) order by choice.band)
          from (values
            (1, '2만 원 미만'),
            (2, '2만~5만 원'),
            (3, '5만~10만 원'),
            (4, '10만 원 이상')
          ) choice (band, label)
        )
      )
    )
  );
$$;

-- Who the members are now.
create function public.soolgyul_insight_members_section()
returns jsonb
language sql stable
set search_path to ''
as $$
  with member as (
    select member.*,
      extract(year from age((statement_timestamp() at time zone 'Asia/Seoul')::date, member.birth_date))::integer as years
    from public.soolgyul_insight_members() member
  ),
  total as (select count(*) as n from member)
  select public.soolgyul_insight_section(
    'members',
    '회원 구성',
    '기간과 상관없이 지금 회원이에요.',
    jsonb_build_array(
      public.soolgyul_insight_table(
        'ages',
        '나이',
        null,
        '["회원"]',
        (
          select jsonb_agg(public.soolgyul_insight_row(
            choice.label,
            jsonb_build_array(public.soolgyul_insight_cell(
              (select count(*) from member
                where (choice.low is null and member.years is null)
                  or (member.years >= choice.low and member.years < choice.high)),
              (select n from total)
            ))
          ) order by choice.place)
          from (values
            (1, 19, 25, '19~24세'),
            (2, 25, 30, '25~29세'),
            (3, 30, 35, '30~34세'),
            (4, 35, 40, '35~39세'),
            (5, 40, 50, '40대'),
            (6, 50, 200, '50세 이상'),
            (7, null, null, '모름')
          ) choice (place, low, high, label)
        )
      ),
      public.soolgyul_insight_table(
        'genders',
        '성별',
        '성별은 알려 주기로 동의한 회원만 있어요.',
        '["회원"]',
        (
          select jsonb_agg(public.soolgyul_insight_row(
            choice.label,
            jsonb_build_array(public.soolgyul_insight_cell(
              (select count(*) from member where member.gender is not distinct from choice.gender),
              (select n from total)
            ))
          ) order by choice.place)
          from (values
            (1, 'female', '여성'),
            (2, 'male', '남성'),
            (3, 'other', '기타'),
            (4, null, '알려 주지 않음')
          ) choice (place, gender, label)
        )
      ),
      public.soolgyul_insight_table(
        'interests',
        '관심 주종',
        '한 회원이 여러 주종을 고를 수 있어요.',
        '["회원"]',
        (
          select jsonb_agg(public.soolgyul_insight_row(
            counted.name,
            jsonb_build_array(public.soolgyul_insight_cell(counted.members, (select n from total)))
          ) order by counted.members desc, counted.name)
          from (
            select category.name_ko as name, count(distinct interest.user_id) as members
            from public.user_drink_interests interest
            join member on member.id = interest.user_id
            join public.alcohol_categories category on category.interest_key = interest.interest_key
            group by category.name_ko
          ) counted
        )
      ),
      public.soolgyul_insight_table(
        'devices',
        '알림을 켠 회원의 휴대폰',
        '알림을 켠 회원만 휴대폰 종류를 알 수 있어요. 전체 기기 비율은 GA에서 봐요.',
        '["회원"]',
        (
          select jsonb_agg(public.soolgyul_insight_row(
            choice.label,
            jsonb_build_array(public.soolgyul_insight_cell(
              (select count(distinct device.user_id)
                from public.user_push_devices device
                join member on member.id = device.user_id
                where device.platform = choice.platform),
              (select n from total)
            ))
          ) order by choice.place)
          from (values (1, 'ios', 'iPhone'), (2, 'android', '안드로이드')) choice (place, platform, label)
        )
      ),
      public.soolgyul_insight_table(
        'marketing',
        '마케팅 수신 동의',
        null,
        '["회원"]',
        jsonb_build_array(public.soolgyul_insight_row(
          '동의함',
          jsonb_build_array(public.soolgyul_insight_cell(
            (select count(*) from member
              where exists (
                select 1 from public.user_consents consent
                where consent.user_id = member.id
                  and consent.consent_type = 'marketing'
                  and consent.withdrawn_at is null
              )),
            (select n from total)
          ))
        ))
      )
    )
  );
$$;

-- Whether friends spread the app.
create function public.soolgyul_insight_friends()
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
      '공유 링크가 몇 번 열렸는지는 GA의 app_link_opened에서 봐요.',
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

-- Whether a verdict came true: the badge a member saw when saving a drink,
-- next to the stars they gave it when they first recorded it afterwards.
create function public.soolgyul_insight_fit_check()
returns jsonb
language sql stable
set search_path to ''
as $$
  with saved as (
    select saved.fit_badge, later.id as record_id, later.rating
    from public.user_saved_drinks saved
    join public.soolgyul_insight_members() member on member.id = saved.user_id
    left join lateral (
      select record.id, tasting.rating
      from public.drink_records record
      left join public.tasting_notes tasting on tasting.drink_record_id = record.id
      where record.user_id = saved.user_id
        and record.alcohol_item_id = saved.alcohol_item_id
        and record.created_at >= saved.created_at
      order by record.created_at
      limit 1
    ) later on true
  )
  select public.soolgyul_insight_section(
    'fit_check',
    '판정 적중',
    '기간과 상관없이 지금까지예요.',
    jsonb_build_array(public.soolgyul_insight_table(
      'badges',
      '저장할 때 본 판정과 나중에 매긴 별점',
      '판정은 술을 저장할 때만 남아서, 저장한 술로만 볼 수 있어요. '
        || '나중에 기록은 저장한 뒤 그 술을 처음 기록한 것이고, 별점은 0.5~5점이에요.',
      '["저장", "나중에 기록", "별점 매김", "평균 별점"]',
      (
        select jsonb_agg(public.soolgyul_insight_row(
          choice.label,
          jsonb_build_array(
            public.soolgyul_insight_cell(counted.saved),
            public.soolgyul_insight_cell(counted.recorded, counted.saved),
            public.soolgyul_insight_cell(counted.rated, counted.recorded),
            public.soolgyul_insight_cell(counted.average)
          )
        ) order by choice.place)
        from (values
          (1, 'star', '딱 맞는 PICK'),
          (2, 'neutral', '무난한 PICK'),
          (3, 'unfamiliar', '낯선 PICK'),
          (4, 'caution', '아쉬운 PICK'),
          (5, 'no_info', '정보 부족'),
          (6, null, '뱃지 없이 저장')
        ) choice (place, badge, label)
        cross join lateral (
          select count(*) as saved,
            count(record_id) as recorded,
            count(rating) as rated,
            round(avg(rating), 1) as average
          from saved
          where saved.fit_badge is not distinct from choice.badge
        ) counted
      )
    ))
  );
$$;

-- The 데이터 page: every screen for the last 7 or 30 days, or for all time
-- when p_days is null. Admins only.
create function public.soolgyul_admin_insights(p_days integer)
returns jsonb
language plpgsql stable security definer
set search_path to ''
as $$
declare
  since timestamptz;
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
  return jsonb_build_object(
    'days', p_days,
    'generated_at', statement_timestamp(),
    'sections', jsonb_build_array(
      public.soolgyul_insight_overview(since),
      public.soolgyul_insight_funnel(since),
      public.soolgyul_insight_returns(),
      public.soolgyul_insight_missing(since),
      public.soolgyul_insight_choosing(since),
      public.soolgyul_insight_members_section(),
      public.soolgyul_insight_friends(),
      public.soolgyul_insight_fit_check()
    )
  );
end;
$$;

revoke all on function public.soolgyul_insight_cell(numeric, bigint) from public, anon, authenticated;
revoke all on function public.soolgyul_insight_row(text, jsonb) from public, anon, authenticated;
revoke all on function public.soolgyul_insight_table(text, text, text, jsonb, jsonb) from public, anon, authenticated;
revoke all on function public.soolgyul_insight_section(text, text, text, jsonb) from public, anon, authenticated;
revoke all on function public.soolgyul_insight_week(timestamptz) from public, anon, authenticated;
revoke all on function public.soolgyul_insight_members() from public, anon, authenticated;
revoke all on function public.soolgyul_insight_activity() from public, anon, authenticated;
revoke all on function public.soolgyul_insight_overview(timestamptz) from public, anon, authenticated;
revoke all on function public.soolgyul_insight_funnel(timestamptz) from public, anon, authenticated;
revoke all on function public.soolgyul_insight_returns() from public, anon, authenticated;
revoke all on function public.soolgyul_insight_missing(timestamptz) from public, anon, authenticated;
revoke all on function public.soolgyul_insight_choosing(timestamptz) from public, anon, authenticated;
revoke all on function public.soolgyul_insight_members_section() from public, anon, authenticated;
revoke all on function public.soolgyul_insight_friends() from public, anon, authenticated;
revoke all on function public.soolgyul_insight_fit_check() from public, anon, authenticated;
revoke all on function public.soolgyul_admin_insights(integer) from public, anon;
grant execute on function public.soolgyul_admin_insights(integer) to authenticated, service_role;
