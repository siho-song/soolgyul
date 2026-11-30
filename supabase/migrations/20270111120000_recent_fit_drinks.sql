-- 최근 찾은 술: the bottles whose fit page a member opened, newest first, so
-- the home can lead back to them without a new search or photo. Kept on the
-- account so the app and the web show the same list. Only the last twenty
-- are kept; a bottle opened again moves to the top. The faces are drawn from
-- the member's cards when the list is shown, so no badge is stored. The
-- analytics rows (drink_discovery_events) are not reused: they outlive a
-- clear and are anonymized on withdrawal.
set local lock_timeout = '5s';

create table public.user_recent_fit_drinks (
  user_id uuid not null references public.users (id) on delete cascade,
  alcohol_item_id uuid not null references public.alcohol_items (id) on delete cascade,
  viewed_at timestamp with time zone not null default now(),
  constraint user_recent_fit_drinks_pkey primary key (user_id, alcohol_item_id)
);

comment on table public.user_recent_fit_drinks is
  'Private owner-only list of the last catalog bottles a member opened on the fit page.';

create index user_recent_fit_drinks_item_idx on public.user_recent_fit_drinks (alcohol_item_id);
create index user_recent_fit_drinks_owner_recent_idx
  on public.user_recent_fit_drinks (user_id, viewed_at desc);

-- No client reads or writes the table itself: the three functions below do.
alter table public.user_recent_fit_drinks enable row level security;
revoke all on table public.user_recent_fit_drinks from public, anon, authenticated;
grant all on table public.user_recent_fit_drinks to service_role;

create function public.soolgyul_note_my_fit_view(p_alcohol_item_id uuid) returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  target_user_id uuid := auth.uid();
begin
  if target_user_id is null then
    raise exception using errcode = '28000', message = 'authentication_required';
  end if;
  if not public.soolgyul_my_account_ready() then
    raise exception using errcode = '42501', message = 'active_account_required';
  end if;
  if not exists (
    select 1
    from public.alcohol_items item
    where item.id = p_alcohol_item_id
      and item.publish_status = 'published'
  ) then
    raise exception using errcode = 'P0002', message = 'drink_not_found';
  end if;

  insert into public.user_recent_fit_drinks (user_id, alcohol_item_id)
  values (target_user_id, p_alcohol_item_id)
  on conflict (user_id, alcohol_item_id) do update set viewed_at = now();

  -- Only the last twenty stay.
  delete from public.user_recent_fit_drinks old
  where old.user_id = target_user_id
    and old.alcohol_item_id not in (
      select kept.alcohol_item_id
      from public.user_recent_fit_drinks kept
      where kept.user_id = target_user_id
      order by kept.viewed_at desc, kept.alcohol_item_id desc
      limit 20
    );
end
$function$;

create function public.soolgyul_clear_my_recent_fit_drinks() returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  target_user_id uuid := auth.uid();
begin
  if target_user_id is null then
    raise exception using errcode = '28000', message = 'authentication_required';
  end if;
  if not public.soolgyul_account_active(target_user_id) then
    raise exception using errcode = '42501', message = 'active_account_required';
  end if;
  delete from public.user_recent_fit_drinks where user_id = target_user_id;
end
$function$;

-- The owner's last bottles, newest first, each as a search result row so the
-- app shows it like one (the shape of soolgyul_my_saved_drinks).
create function public.soolgyul_my_recent_fit_drinks(p_limit integer default 10) returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  with recent as (
    select
      seen.alcohol_item_id,
      seen.viewed_at,
      item.name_ko,
      item.name_en,
      item.style_key,
      item.region_key,
      item.abv_percent,
      item.country_code,
      item.alcohol_category_id
    from public.user_recent_fit_drinks seen
    join public.alcohol_items item
      on item.id = seen.alcohol_item_id
      and item.publish_status = 'published'
    where seen.user_id = auth.uid()
      and public.soolgyul_account_active(auth.uid())
    order by seen.viewed_at desc, seen.alcohol_item_id desc
    limit least(greatest(coalesce(p_limit, 10), 0), 20)
  )
  select coalesce((
    select jsonb_agg(
      jsonb_build_object(
        'id', recent.alcohol_item_id::text,
        'viewed_at', recent.viewed_at,
        'name_ko', recent.name_ko,
        'name_en', recent.name_en,
        'category_key', category.category_key,
        'style_key', recent.style_key,
        'style_label', coalesce(style_term.label_ko, category.name_ko),
        'abv_percent', recent.abv_percent,
        'media_path', (
          select media.media_path
          from public.catalog_media_assets media
          where media.alcohol_item_id = recent.alcohol_item_id
            and media.publish_status = 'published'
            and media.published_at is not null
        ),
        'country_code', recent.country_code,
        'region', region_term.label_ko
      )
      order by recent.viewed_at desc, recent.alcohol_item_id desc
    )
    from recent
    join public.alcohol_categories category
      on category.id = recent.alcohol_category_id
    left join public.catalog_taxonomy style_term
      on style_term.term_type = 'style'
      and style_term.term_key = recent.style_key
      and style_term.is_active
    left join public.catalog_taxonomy region_term
      on region_term.term_type = 'region'
      and region_term.term_key = recent.region_key
  ), '[]'::jsonb);
$function$;

revoke all on function public.soolgyul_note_my_fit_view(uuid) from public, anon;
revoke all on function public.soolgyul_clear_my_recent_fit_drinks() from public, anon;
revoke all on function public.soolgyul_my_recent_fit_drinks(integer) from public, anon;
grant execute on function public.soolgyul_note_my_fit_view(uuid) to authenticated, service_role;
grant execute on function public.soolgyul_clear_my_recent_fit_drinks() to authenticated, service_role;
grant execute on function public.soolgyul_my_recent_fit_drinks(integer) to authenticated, service_role;
