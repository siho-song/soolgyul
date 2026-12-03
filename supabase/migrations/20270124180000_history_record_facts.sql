-- The 기록 tab's record card shows only what the member wrote of the
-- drinking: besides the price, with whom and where, the pairing and the
-- stars. The card's 핵심 요약 tags and its one line are no longer shown
-- there, so they are no longer sent.
create or replace function public.soolgyul_get_my_drink_history(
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
          'memo', nullif(btrim(note_row.one_line_note), ''),
          'price_won', note_row.purchase_price_won,
          'purchase_place', public.soolgyul_purchase_place_words(note_row.purchase_place),
          'companion_place', nullif(btrim(note_row.companion_place), ''),
          'pairing', nullif(btrim(note_row.pairing), ''),
          'rating', note_row.rating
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
