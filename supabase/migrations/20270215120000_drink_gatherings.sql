-- 같이 마실 술: 회원이 모임을 만들고, 친구는 앱 회원으로 또는 웹에서 계정 없이(손님) 들어와
-- 입맛을 합친다. 결과는 저장하지 않고 gathering 함수가 볼 때마다 다시 계산하므로, 여기에는
-- 모임, 참여자와 그들이 고른 술, 초대 코드 시도, 차단, 신고만 둔다.
-- 손님은 계정이 없어서 자리의 열쇠(브라우저가 쥔 값의 해시)로만 알아본다.
set local lock_timeout = '5s';

create table public.drink_gatherings (
  id uuid primary key default gen_random_uuid(),
  host_user_id uuid not null references public.users (id) on delete cascade,
  name text not null check (name = btrim(name) and char_length(name) between 1 and 40),
  meet_on date,
  category_key text not null check (category_key in ('whisky', 'wine', 'sake')),
  -- The price band and the kind within the drink the ranks are kept to; null is all.
  budget_key text check (budget_key ~ '^[a-z0-9_]{1,20}$'),
  style_key text check (style_key ~ '^[a-z0-9_]{1,40}$'),
  -- Six digits, typed by hand where a link cannot carry the invitation. Given
  -- back (null) once the invitation is closed, so codes can be used again.
  invite_code text unique check (invite_code ~ '^[0-9]{6}$'),
  -- The long value the invitation link carries.
  invite_token text not null unique check (char_length(invite_token) >= 32),
  created_at timestamp with time zone not null default now(),
  -- From here on nobody joins.
  closes_at timestamp with time zone not null
);
create index drink_gatherings_host_idx on public.drink_gatherings (host_user_id, created_at desc);

comment on table public.drink_gatherings is
  'A gathering whose people merge their tastes to pick a drink: its host, date, drink and filters, and its invitation.';

create table public.drink_gathering_members (
  id uuid primary key default gen_random_uuid(),
  gathering_id uuid not null references public.drink_gatherings (id) on delete cascade,
  -- A member's account, or null for a guest who joined on the web.
  user_id uuid references public.users (id) on delete cascade,
  guest_name text check (guest_name = btrim(guest_name) and char_length(guest_name) between 1 and 12),
  guest_key_hash text check (guest_key_hash ~ '^[0-9a-f]{64}$'),
  -- The lineup bottles picked for this gathering by someone without a record
  -- (or adding to theirs), and the taste direction of someone who knew none.
  liked_item_ids uuid[] not null default '{}' check (cardinality(liked_item_ids) <= 3),
  minded_item_ids uuid[] not null default '{}' check (cardinality(minded_item_ids) <= 2),
  taste_direction text check (taste_direction ~ '^[a-z0-9_]{1,30}$'),
  joined_at timestamp with time zone not null default now(),
  constraint drink_gathering_members_who_check
    check ((user_id is not null and guest_name is null and guest_key_hash is null)
        or (user_id is null and guest_name is not null and guest_key_hash is not null)),
  constraint drink_gathering_members_user_key unique (gathering_id, user_id)
);
create index drink_gathering_members_user_idx on public.drink_gathering_members (user_id) where user_id is not null;

comment on table public.drink_gathering_members is
  'A seat in a gathering: a member (user_id) or a web guest (name and the hash of the key their browser holds), with what they picked for it.';

-- A taste direction someone who knows no lineup bottle picks instead, and the
-- bottles that stand in for it. Filled by hand per drink.
create table public.drink_gathering_stand_ins (
  category_key text not null check (category_key in ('whisky', 'wine', 'sake')),
  direction_key text not null check (direction_key ~ '^[a-z0-9_]{1,30}$'),
  label text not null check (label = btrim(label) and char_length(label) between 1 and 20),
  hint text not null check (hint = btrim(hint) and char_length(hint) between 1 and 40),
  sort_order integer not null,
  alcohol_item_ids uuid[] not null check (cardinality(alcohol_item_ids) between 1 and 2),
  primary key (category_key, direction_key)
);

-- The directions someone who knows no bottle picks from, each with the
-- bottles read as their taste. Chosen by hand: bottles picked by their stored
-- levels sent different directions to the same bottle.
insert into public.drink_gathering_stand_ins (category_key, direction_key, label, hint, sort_order, alcohol_item_ids)
select picked.category_key, picked.direction_key, picked.label, picked.hint, picked.sort_order,
  array_agg(item.id order by picked.place)
from (values
  ('whisky', 'sweet', '달콤한', '바닐라·카라멜처럼 부드럽고 달큰한 맛', 1, 1, '메이커스 마크'),
  ('whisky', 'sweet', '달콤한', '바닐라·카라멜처럼 부드럽고 달큰한 맛', 1, 2, '우드포드 리저브 디스틸러 셀렉트'),
  ('whisky', 'light_fresh', '가볍고 산뜻한', '독하지 않고 청사과·배처럼 깔끔한 맛', 2, 1, '더 글렌그란트 12년'),
  ('whisky', 'light_fresh', '가볍고 산뜻한', '독하지 않고 청사과·배처럼 깔끔한 맛', 2, 2, '아란 10년'),
  ('whisky', 'rich_deep', '진하고 묵직한', '말린 과일·초콜릿처럼 깊고 묵직한 맛', 3, 1, '더 글렌드로낙 12년'),
  ('whisky', 'rich_deep', '진하고 묵직한', '말린 과일·초콜릿처럼 깊고 묵직한 맛', 3, 2, '탐두 12년'),
  ('whisky', 'smoky', '스모키한', '장작불·훈제 향이 개성 있게 남는 맛', 4, 1, '탈리스커 10년'),
  ('whisky', 'smoky', '스모키한', '장작불·훈제 향이 개성 있게 남는 맛', 4, 2, '라프로익 쿼터 캐스크'),
  ('wine', 'sweet', '달달한', '떫지 않고 과일처럼 달콤하게 넘어가는 맛', 1, 1, '칸티 모스카토 다스티 DOCG'),
  ('wine', 'sweet', '달달한', '떫지 않고 과일처럼 달콤하게 넘어가는 맛', 1, 2, '빌라 M 모스카토'),
  ('wine', 'fresh_white', '산뜻한 화이트', '레몬·청포도처럼 상큼하고 깔끔한 맛', 2, 1, '러시안 잭 소비뇽 블랑'),
  ('wine', 'fresh_white', '산뜻한 화이트', '레몬·청포도처럼 상큼하고 깔끔한 맛', 2, 2, '꼬모 말보로 소비뇽 블랑'),
  ('wine', 'light_red', '가벼운 레드', '떫은맛은 적고 딸기·체리처럼 부드러운 맛', 3, 1, '코노 수르 비씨클레타 피노 누아'),
  ('wine', 'light_red', '가벼운 레드', '떫은맛은 적고 딸기·체리처럼 부드러운 맛', 3, 2, '루이 자도 부르고뉴 피노 누아'),
  ('wine', 'bold_red', '묵직한 레드', '진하고 묵직해서 고기 안주와 잘 어울리는 맛', 4, 1, '콘차이 토로 까시예로 델 디아블로 까베르네 소비뇽'),
  ('wine', 'bold_red', '묵직한 레드', '진하고 묵직해서 고기 안주와 잘 어울리는 맛', 4, 2, '몬테스 클래식 까베르네 소비뇽'),
  ('sake', 'sweet', '달달한', '부담 없이 가볍고 달큰하게 넘어가는 맛', 1, 1, '하나 기자쿠라 준마이 긴죠'),
  ('sake', 'sweet', '달달한', '부담 없이 가볍고 달큰하게 넘어가는 맛', 1, 2, '미오 스파클링'),
  ('sake', 'clean_light', '깔끔한', '단맛이 적고 목 넘김이 깨끗한 맛', 2, 1, '쿠보타 센쥬 긴죠'),
  ('sake', 'clean_light', '깔끔한', '단맛이 적고 목 넘김이 깨끗한 맛', 2, 2, '핫카이산 토쿠베츠 혼죠조'),
  ('sake', 'fruity', '과일 향이 화사한', '멜론·사과 같은 향이 기분 좋게 퍼지는 맛', 3, 1, '닷사이 45 준마이 다이긴죠'),
  ('sake', 'fruity', '과일 향이 화사한', '멜론·사과 같은 향이 기분 좋게 퍼지는 맛', 3, 2, '카모시비토 쿠헤이지 휴먼 준마이 다이긴죠'),
  ('sake', 'rich_rice', '쌀맛이 진한', '고소하고 은은한 감칠맛이 도는 맛', 4, 1, '월계관 준마이'),
  ('sake', 'rich_rice', '쌀맛이 진한', '고소하고 은은한 감칠맛이 도는 맛', 4, 2, '핫카이산 토쿠베츠 준마이')
) as picked (category_key, direction_key, label, hint, sort_order, place, name)
join public.alcohol_categories category on category.category_key = picked.category_key
cross join lateral (
  select item.id
  from public.alcohol_items item
  where item.name_ko = picked.name
    and item.alcohol_category_id = category.id
    and item.publish_status = 'published'
  order by item.id
  limit 1
) item
group by picked.category_key, picked.direction_key, picked.label, picked.hint, picked.sort_order;

-- Wrong invitation codes a member typed, so guessing is cut short.
create table public.drink_gathering_code_tries (
  user_id uuid not null references public.users (id) on delete cascade,
  tried_at timestamp with time zone not null default now()
);
create index drink_gathering_code_tries_idx on public.drink_gathering_code_tries (user_id, tried_at);

-- Whose name a member no longer wants to see: another member everywhere, or a
-- guest's seat in one gathering.
create table public.user_blocks (
  user_id uuid not null references public.users (id) on delete cascade,
  blocked_user_id uuid references public.users (id) on delete cascade,
  blocked_member_id uuid references public.drink_gathering_members (id) on delete cascade,
  created_at timestamp with time zone not null default now(),
  constraint user_blocks_one_check check ((blocked_user_id is null) <> (blocked_member_id is null)),
  constraint user_blocks_not_self_check check (blocked_user_id is distinct from user_id)
);
create unique index user_blocks_user_key on public.user_blocks (user_id, blocked_user_id) where blocked_user_id is not null;
create unique index user_blocks_member_key on public.user_blocks (user_id, blocked_member_id) where blocked_member_id is not null;

-- A report of someone in a gathering, kept for the operator to read. The
-- name as it was shown is kept with it: a guest's seat may be gone by then.
create table public.drink_gathering_reports (
  id uuid primary key default gen_random_uuid(),
  gathering_id uuid not null references public.drink_gatherings (id) on delete cascade,
  reporter_user_id uuid references public.users (id) on delete set null,
  reported_user_id uuid references public.users (id) on delete set null,
  reported_name text not null check (char_length(reported_name) between 1 and 40),
  created_at timestamp with time zone not null default now()
);

alter table public.drink_gatherings enable row level security;
alter table public.drink_gathering_members enable row level security;
alter table public.drink_gathering_stand_ins enable row level security;
alter table public.drink_gathering_code_tries enable row level security;
alter table public.user_blocks enable row level security;
alter table public.drink_gathering_reports enable row level security;
revoke all on table public.drink_gatherings, public.drink_gathering_members,
  public.drink_gathering_stand_ins, public.drink_gathering_code_tries,
  public.user_blocks, public.drink_gathering_reports from public, anon, authenticated;
grant all on table public.drink_gatherings, public.drink_gathering_members,
  public.drink_gathering_stand_ins, public.drink_gathering_code_tries,
  public.user_blocks, public.drink_gathering_reports to service_role;

-- Makes a gathering with its host in it. The invitation closes at the end of
-- the day after the date (Korean time), or p_open_days after its making when
-- no date is set.
create function public.soolgyul_create_gathering_for(
  p_user_id uuid,
  p_name text,
  p_meet_on date,
  p_category_key text,
  p_budget_key text,
  p_style_key text,
  p_open_days integer
) returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  made public.drink_gatherings;
  code text;
begin
  if not exists (
    select 1 from public.users member where member.id = p_user_id and member.account_status = 'active'
  ) then
    raise exception using errcode = '42501', message = 'active_account_required';
  end if;
  for attempt in 1..20 loop
    code := lpad(floor(random() * 1000000)::integer::text, 6, '0');
    exit when not exists (select 1 from public.drink_gatherings held where held.invite_code = code);
    code := null;
  end loop;
  if code is null then
    raise exception using errcode = '53400', message = 'invite_code_unavailable';
  end if;
  insert into public.drink_gatherings (
    host_user_id, name, meet_on, category_key, budget_key, style_key,
    invite_code, invite_token, closes_at)
  values (
    p_user_id, p_name, p_meet_on, p_category_key, p_budget_key, p_style_key,
    code,
    replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''),
    case when p_meet_on is null then now() + make_interval(days => p_open_days)
         else ((p_meet_on + 2)::timestamp at time zone 'Asia/Seoul') end)
  returning * into made;
  insert into public.drink_gathering_members (gathering_id, user_id) values (made.id, p_user_id);
  return jsonb_build_object('id', made.id);
end;
$function$;

revoke all on function public.soolgyul_create_gathering_for(uuid, text, date, text, text, text, integer) from public, anon, authenticated;
grant execute on function public.soolgyul_create_gathering_for(uuid, text, date, text, text, text, integer) to service_role;

-- Joins a gathering by its link's token or its typed code, as a member
-- (p_user_id) or as a web guest (name and key hash). Answers a status, never
-- an error, for what a person can run into:
--   joined, already (the member is in), not_found, closed, full,
--   tries_exceeded (too many wrong codes),
--   choose_seat (a member joins where guests sit who are tied to no account:
--     the seats are listed so the member can say which was theirs on the web,
--     and the call is made again with p_take_member_id or p_as_new),
--   seat_taken (that seat is no longer a guest's).
-- Taking a seat makes it the member's, with what was picked in it.
create function public.soolgyul_join_gathering(
  p_token text,
  p_code text,
  p_user_id uuid,
  p_guest_name text,
  p_guest_key_hash text,
  p_take_member_id uuid,
  p_as_new boolean,
  p_max_people integer,
  p_wrong_codes integer,
  p_wrong_window_minutes integer
) returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  found_gathering public.drink_gatherings;
  seat_id uuid;
  guest_seats jsonb;
begin
  if p_token is not null then
    select * into found_gathering from public.drink_gatherings held
    where held.invite_token = p_token for update;
  elsif p_code is not null and p_user_id is not null then
    if (select count(*) from public.drink_gathering_code_tries tried
        where tried.user_id = p_user_id
          and tried.tried_at > now() - make_interval(mins => p_wrong_window_minutes)) >= p_wrong_codes then
      return jsonb_build_object('status', 'tries_exceeded');
    end if;
    select * into found_gathering from public.drink_gatherings held
    where held.invite_code = p_code for update;
    if found_gathering.id is null then
      insert into public.drink_gathering_code_tries (user_id) values (p_user_id);
    end if;
  end if;
  if found_gathering.id is null then
    return jsonb_build_object('status', 'not_found');
  end if;

  if p_user_id is not null then
    select seat.id into seat_id from public.drink_gathering_members seat
    where seat.gathering_id = found_gathering.id and seat.user_id = p_user_id;
    if seat_id is not null then
      return jsonb_build_object('status', 'already', 'gathering_id', found_gathering.id, 'member_id', seat_id);
    end if;
  end if;
  if found_gathering.closes_at <= now() then
    return jsonb_build_object('status', 'closed');
  end if;

  if p_user_id is not null and p_take_member_id is not null then
    update public.drink_gathering_members seat
    set user_id = p_user_id, guest_name = null, guest_key_hash = null
    where seat.id = p_take_member_id and seat.gathering_id = found_gathering.id and seat.user_id is null
    returning seat.id into seat_id;
    if seat_id is null then
      return jsonb_build_object('status', 'seat_taken');
    end if;
    return jsonb_build_object('status', 'joined', 'gathering_id', found_gathering.id, 'member_id', seat_id);
  end if;

  if p_user_id is not null and not p_as_new then
    select jsonb_agg(jsonb_build_object('id', seat.id, 'name', seat.guest_name) order by seat.joined_at)
    into guest_seats
    from public.drink_gathering_members seat
    where seat.gathering_id = found_gathering.id and seat.user_id is null;
    if guest_seats is not null then
      return jsonb_build_object('status', 'choose_seat', 'seats', guest_seats);
    end if;
  end if;

  if (select count(*) from public.drink_gathering_members seat
      where seat.gathering_id = found_gathering.id) >= p_max_people then
    return jsonb_build_object('status', 'full');
  end if;
  insert into public.drink_gathering_members (gathering_id, user_id, guest_name, guest_key_hash)
  values (
    found_gathering.id, p_user_id,
    case when p_user_id is null then p_guest_name end,
    case when p_user_id is null then p_guest_key_hash end)
  returning id into seat_id;
  return jsonb_build_object('status', 'joined', 'gathering_id', found_gathering.id, 'member_id', seat_id);
end;
$function$;

revoke all on function public.soolgyul_join_gathering(text, text, uuid, text, text, uuid, boolean, integer, integer, integer) from public, anon, authenticated;
grant execute on function public.soolgyul_join_gathering(text, text, uuid, text, text, uuid, boolean, integer, integer, integer) to service_role;

-- The bottles a gathering's ranks are drawn from: published bottles of the
-- drink seen on sale in Korea, with a price and a photo, kept to a kind and a
-- price band where given. The known ones (a home lineup's, or hand-marked
-- known or a brand's staple, or looked up by members) come first; the rest
-- have nothing to tell them apart and come in the order of their ids, so a
-- gathering sees the same bottles each time. Each with whether it is known,
-- what makes it alike another for the ranks (a wine's grapes, a whisky's or
-- a sake's producer) and its price.
create function public.soolgyul_gathering_candidates(
  p_category_key text,
  p_style_key text,
  p_price_from integer,
  p_price_to integer,
  p_limit integer
) returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', taken.id, 'known', taken.known, 'alike', taken.alike, 'price_won', taken.price_won)
    order by taken.known desc, taken.picks desc, taken.id), '[]'::jsonb)
  from (
    select item.id,
      item.suggested_price_won as price_won,
      coalesce(signal.picks, 0) as picks,
      (coalesce(signal.known, false) or coalesce(signal.staple, false) or coalesce(signal.picks, 0) > 0
        or exists (select 1 from public.home_lineup_drinks listed where listed.alcohol_item_id = item.id)) as known,
      case p_category_key
        when 'wine' then nullif(array_to_string(item.grape_variety_keys, ','), '')
        else item.producer_id::text
      end as alike
    from public.alcohol_items item
    join public.alcohol_categories category on category.id = item.alcohol_category_id
    left join public.catalog_search_signals signal on signal.alcohol_item_id = item.id
    where category.category_key = p_category_key
      and item.publish_status = 'published'
      and item.korea_sale_seen
      and item.suggested_price_won is not null
      and (p_style_key is null or item.style_key = p_style_key)
      and (p_price_from is null or item.suggested_price_won >= p_price_from)
      and (p_price_to is null or item.suggested_price_won < p_price_to)
      and exists (select 1 from public.catalog_media_assets photo where photo.alcohol_item_id = item.id)
    order by known desc, picks desc, item.id
    limit p_limit
  ) taken
$function$;

revoke all on function public.soolgyul_gathering_candidates(text, text, integer, integer, integer) from public, anon, authenticated;
grant execute on function public.soolgyul_gathering_candidates(text, text, integer, integer, integer) to service_role;

-- The published drinks of [p_ids] as Drinks, in that order, each once: the
-- bottles a gathering's ranks show.
create function public.soolgyul_gathering_drinks(p_ids uuid[])
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select coalesce(jsonb_agg(asked.drink order by asked.place), '[]'::jsonb)
  from (
    select distinct on (wanted.id) wanted.place, public.soolgyul_drink_view(wanted.id) as drink
    from unnest(p_ids) with ordinality as wanted (id, place)
    order by wanted.id, wanted.place
  ) asked
  where asked.drink is not null
$function$;

revoke all on function public.soolgyul_gathering_drinks(uuid[]) from public, anon, authenticated;
grant execute on function public.soolgyul_gathering_drinks(uuid[]) to service_role;

-- Every night: a closed invitation gives its code back, guests leave a
-- gathering a week after it closed (a guest has no account to delete them
-- by), and old wrong-code tries go.
select cron.schedule('soolgyul-gathering-retention', '40 19 * * *', $job$
  update public.drink_gatherings set invite_code = null where closes_at < now() and invite_code is not null;
  delete from public.drink_gathering_members seat using public.drink_gatherings held
    where held.id = seat.gathering_id and seat.user_id is null and held.closes_at < now() - interval '7 days';
  delete from public.drink_gathering_code_tries where tried_at < now() - interval '1 day';
$job$);
