-- The fit search, its 자주 찾는 술 and 저장한 술 come with their verdicts from
-- the taste-fit function, which reads the drinks for the member here with
-- the service role: the suggestions by the member's gender, the saved drinks
-- a page at a time, of one 주종 or all. The app no longer reads its saved
-- drinks itself, so that read goes.

drop function public.soolgyul_get_my_saved_drinks(integer);

-- One page of [p_user_id]'s saved drinks, newest first, of the 주종
-- [p_kind] (a category key) or all, with how many there are.
create function public.soolgyul_get_saved_drinks_for(
  p_user_id uuid,
  p_offset integer default 0,
  p_kind text default null
) returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  with saved as (
    select kept.alcohol_item_id, kept.created_at as saved_at
    from public.user_saved_drinks kept
    join public.alcohol_items item
      on item.id = kept.alcohol_item_id
      and item.publish_status = 'published'
    join public.alcohol_categories category
      on category.id = item.alcohol_category_id
    where kept.user_id = p_user_id
      and public.soolgyul_account_active(p_user_id)
      and (p_kind is null or category.category_key = p_kind)
  ),
  page as (
    select saved.*
    from saved
    order by saved.saved_at desc, saved.alcohol_item_id desc
    offset greatest(coalesce(p_offset, 0), 0)
    limit 30
  )
  select jsonb_build_object(
    'total', (select count(*) from saved),
    'drinks', coalesce((
      select jsonb_agg(public.soolgyul_drink_view(page.alcohol_item_id)
        order by page.saved_at desc, page.alcohol_item_id desc)
      from page
    ), '[]'::jsonb)
  );
$function$;

revoke all on function public.soolgyul_get_saved_drinks_for(uuid, integer, text) from public, anon, authenticated;
grant execute on function public.soolgyul_get_saved_drinks_for(uuid, integer, text) to service_role;

-- The 자주 찾는 술 of [p_user_id]: the list for women to a member who said
-- she is one, the other list to everyone else.
create function public.soolgyul_get_suggested_drinks_for(
  p_user_id uuid,
  p_for_everyone boolean default false
) returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  with list as (
    select case
      when not coalesce(p_for_everyone, false) and exists (
        select 1 from public.users member
        where member.id = p_user_id and member.gender = 'female'
      ) then array[
        '칸티 모스카토 다스티 DOCG',
        '몬테스 알파 샤르도네',
        '복순도가 손막걸리',
        '조니워커 블랙 라벨',
        '닷사이 준마이 다이긴죠 45']
      else array[
        '발베니 더블우드 12년',
        '글렌피딕 15년',
        '화요 25',
        '조니워커 블랙 라벨',
        '닷사이 준마이 다이긴죠 45']
    end as names
  )
  select coalesce(jsonb_agg(named.drink order by named.place), '[]'::jsonb)
  from list
  cross join lateral unnest(list.names) with ordinality as wanted (name, place)
  cross join lateral (
    select wanted.place, public.soolgyul_drink_view(item.id) as drink
    from public.alcohol_items item
    where item.name_ko = wanted.name
      and item.publish_status = 'published'
    order by item.id
    limit 1
  ) named
  where named.drink is not null
$function$;

revoke all on function public.soolgyul_get_suggested_drinks_for(uuid, boolean) from public, anon, authenticated;
grant execute on function public.soolgyul_get_suggested_drinks_for(uuid, boolean) to service_role;

-- The record search still asks for its own list as the caller.
create or replace function public.soolgyul_get_suggested_drinks(p_for_everyone boolean default false)
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select public.soolgyul_get_suggested_drinks_for(auth.uid(), p_for_everyone);
$function$;
