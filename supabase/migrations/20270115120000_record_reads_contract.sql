-- The app reads a member's records only through named functions of the
-- contract (contracts/openapi.yaml): one record summary that home and 기록하기
-- both judge "no record yet" by, the 취향 tab's history with the place words,
-- one line and photo URL made here, and whether a drink is saved. The table
-- reads the app made are closed: drink_records, taste_cards' two columns for
-- its join, and user_saved_drinks.
set local lock_timeout = '5s';

-- A stored 구입처 in words: the five places an earlier app offered were
-- stored by key.
create function public.soolgyul_purchase_place_words(p_place text)
 returns text
 language sql
 immutable
 set search_path to ''
as $function$
  select case p_place
    when 'convenience_mart' then '편의점·마트'
    when 'smart_order_shop' then '스마트오더·샵'
    when 'restaurant_pub' then '식당·주점'
    when 'bar' then '바'
    when 'duty_free_abroad' then '면세·해외'
    else nullif(btrim(p_place), '') end
$function$;

revoke all on function public.soolgyul_purchase_place_words(text) from public, anon, authenticated;

-- A published product photo's URL, relative to the server's address.
create function public.soolgyul_catalog_photo_url(p_media_path text)
 returns text
 language sql
 immutable
 set search_path to ''
as $function$
  select '/storage/v1/object/public/alcohol-product-images/' || nullif(p_media_path, '')
$function$;

revoke all on function public.soolgyul_catalog_photo_url(text) from public, anon, authenticated;

create or replace function public.soolgyul_tasting_note_view(p_record_id uuid)
 returns jsonb
 language sql
 stable
 set search_path to ''
as $function$
  select jsonb_build_object(
    'appearance', n.appearance,
    'appearance_texture', n.appearance_texture,
    'serving', coalesce(to_jsonb(n.serving), '[]'::jsonb),
    'aroma_memo', n.aroma_memo,
    'palate_memo', n.palate_memo,
    'finish_memo', n.finish_memo,
    'pairing', n.pairing,
    'companion_place', n.companion_place,
    'rating', n.rating,
    'purchased_on', n.purchased_on,
    'price_won', n.purchase_price_won,
    'purchase_place', public.soolgyul_purchase_place_words(n.purchase_place),
    'memo', n.one_line_note)
  from (select p_record_id as id) record
  left join public.tasting_notes n on n.drink_record_id = record.id
$function$;

-- The contract's RecordSummary: records that have a card, as the history
-- lists them.
create function public.soolgyul_get_my_record_summary()
 returns jsonb
 language plpgsql
 stable
 security definer
 set search_path to ''
as $function$
declare
  target_user_id uuid := auth.uid();
begin
  if target_user_id is null then
    raise exception using errcode = '28000', message = 'authentication_required';
  end if;
  return (
    select jsonb_build_object(
      'card_count', count(*),
      'latest_recorded_at', max(r.created_at))
    from public.drink_records r
    where r.user_id = target_user_id
      and public.soolgyul_account_active(target_user_id)
      and exists (
        select 1 from public.taste_cards c
        where c.drink_record_id = r.id and c.lifecycle = 'final')
  );
end
$function$;

revoke all on function public.soolgyul_get_my_record_summary() from public, anon;
grant execute on function public.soolgyul_get_my_record_summary() to authenticated, service_role;

-- The contract's DrinkHistoryEntry list. It replaces
-- soolgyul_my_drink_history, whose span was capped at 45 days: the tab asks
-- for a month or for everything.
drop function public.soolgyul_my_drink_history(timestamp with time zone, timestamp with time zone);

create function public.soolgyul_get_my_drink_history(
  p_from timestamp with time zone default null,
  p_to timestamp with time zone default null
)
 returns jsonb
 language plpgsql
 stable
 security definer
 set search_path to ''
as $function$
declare
  target_user_id uuid := auth.uid();
begin
  if target_user_id is null then
    raise exception using errcode = '28000', message = 'authentication_required';
  end if;
  return (
    select coalesce(jsonb_agg(t.entry order by t.created_at, t.id), '[]'::jsonb)
    from (
      select c.id, r.created_at,
        jsonb_build_object(
          'card_id', c.id,
          'recorded_at', r.created_at,
          'drink_id', r.alcohol_item_id,
          'name', item_row.name_ko,
          'category_key', category_row.category_key,
          'category_label', coalesce(category_row.name_ko, '기타 주류'),
          'photo_url', public.soolgyul_catalog_photo_url(media_row.media_path),
          'one_line', coalesce(
            nullif(btrim(c.rendered_snapshot #>> '{bite,brief}'), ''),
            -- A card made before the brief: its summary without bold marks.
            nullif(btrim(replace(c.rendered_snapshot #>> '{bite,summary}', '**', '')), '')),
          'memo', nullif(btrim(note_row.one_line_note), ''),
          'price_won', note_row.purchase_price_won,
          'purchase_place', public.soolgyul_purchase_place_words(note_row.purchase_place),
          'tags', coalesce((
            select jsonb_agg(jsonb_build_object(
              'label', tag ->> 'label',
              'kind', case
                when tag ->> 'kind' in ('liked', 'less', 'burden', 'more', 'fine')
                  then tag ->> 'kind'
                else 'fine' end))
            from jsonb_array_elements(
              case jsonb_typeof(c.rendered_snapshot #> '{bite,tags}')
                when 'array' then c.rendered_snapshot #> '{bite,tags}'
                else '[]'::jsonb
              end
            ) as tag
            where coalesce(tag ->> 'label', '') <> ''
          ), '[]'::jsonb)
        ) as entry
      from public.drink_records r
      join public.taste_cards c
        on c.drink_record_id = r.id and c.lifecycle = 'final'
      join public.alcohol_items item_row on item_row.id = r.alcohol_item_id
      left join public.tasting_notes note_row on note_row.drink_record_id = r.id
      left join public.alcohol_categories category_row
        on category_row.id = item_row.alcohol_category_id
      left join public.catalog_media_assets media_row
        on media_row.alcohol_item_id = item_row.id
        and item_row.publish_status = 'published'
        and media_row.publish_status = 'published'
        and media_row.published_at is not null
      where r.user_id = target_user_id
        and public.soolgyul_account_active(target_user_id)
        and (p_from is null or r.created_at >= p_from)
        and (p_to is null or r.created_at < p_to)
    ) t
  );
end
$function$;

revoke all on function public.soolgyul_get_my_drink_history(timestamp with time zone, timestamp with time zone) from public, anon;
grant execute on function public.soolgyul_get_my_drink_history(timestamp with time zone, timestamp with time zone) to authenticated, service_role;

create function public.soolgyul_is_my_drink_saved(p_drink_id uuid)
 returns boolean
 language plpgsql
 stable
 security definer
 set search_path to ''
as $function$
declare
  target_user_id uuid := auth.uid();
begin
  if target_user_id is null then
    raise exception using errcode = '28000', message = 'authentication_required';
  end if;
  return exists (
    select 1 from public.user_saved_drinks
    where user_id = target_user_id and alcohol_item_id = p_drink_id);
end
$function$;

revoke all on function public.soolgyul_is_my_drink_saved(uuid) from public, anon;
grant execute on function public.soolgyul_is_my_drink_saved(uuid) to authenticated, service_role;

-- The app reads none of these tables any more.
drop policy drink_records_owner_select on public.drink_records;
revoke select on table public.drink_records from authenticated;
drop policy taste_cards_owner_select on public.taste_cards;
revoke select (id, drink_record_id) on table public.taste_cards from authenticated;
drop policy user_saved_drinks_owner_select on public.user_saved_drinks;
revoke select on table public.user_saved_drinks from authenticated;
