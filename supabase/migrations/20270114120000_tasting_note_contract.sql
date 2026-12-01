-- The app reads a record's 테이스팅 노트 through a named function and gets the
-- note as the contract's TastingNote (contracts/openapi.yaml), instead of
-- selecting the table's columns itself; saving returns the note as saved.
-- The server names an old stored 구입처 choice and drops an old price unit
-- when the price is written again, so the app knows neither. The app no
-- longer reads the table, so its select grant goes.
set local lock_timeout = '5s';

-- The note of one record as the contract's TastingNote: every field, null
-- for nothing written. It checks nothing; its callers check the owner.
create function public.soolgyul_tasting_note_view(p_record_id uuid)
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
    'purchase_place', case n.purchase_place
      -- The five places an earlier app offered, stored by key.
      when 'convenience_mart' then '편의점·마트'
      when 'smart_order_shop' then '스마트오더·샵'
      when 'restaurant_pub' then '식당·주점'
      when 'bar' then '바'
      when 'duty_free_abroad' then '면세·해외'
      else n.purchase_place end,
    'memo', n.one_line_note)
  from (select p_record_id as id) record
  left join public.tasting_notes n on n.drink_record_id = record.id
$function$;

revoke all on function public.soolgyul_tasting_note_view(uuid) from public, anon, authenticated;

create function public.soolgyul_get_my_tasting_note(p_record_id uuid)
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
  if p_record_id is null then
    raise exception using errcode = '22023', message = 'record_id_required';
  end if;
  if not exists (
    select 1 from public.drink_records
    where id = p_record_id and user_id = target_user_id
  ) then
    raise exception using errcode = 'P0002', message = 'record_not_found';
  end if;
  return public.soolgyul_tasting_note_view(p_record_id);
end
$function$;

revoke all on function public.soolgyul_get_my_tasting_note(uuid) from public, anon;
grant execute on function public.soolgyul_get_my_tasting_note(uuid) to authenticated, service_role;

-- Saving now answers with the note as saved, and no longer takes a price
-- unit: writing the price drops a unit an older app stored with it.
drop function public.soolgyul_save_my_tasting_note(uuid, jsonb);

create function public.soolgyul_save_my_tasting_note(p_record_id uuid, p_note jsonb)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  target_user_id uuid := auth.uid();
  fields constant text[] := array[
    'price_won', 'purchase_place', 'appearance', 'appearance_texture',
    'serving', 'aroma_memo', 'palate_memo', 'finish_memo', 'memo', 'pairing',
    'companion_place', 'purchased_on', 'rating'];
  note_row public.tasting_notes%rowtype;
begin
  if target_user_id is null then
    raise exception using errcode = '28000', message = 'authentication_required';
  end if;
  if p_record_id is null then
    raise exception using errcode = '22023', message = 'record_id_required';
  end if;
  if not public.soolgyul_account_active(target_user_id) then
    raise exception using errcode = '42501', message = 'active_account_required';
  end if;
  if p_note is null or jsonb_typeof(p_note) <> 'object' or exists (
    select 1 from jsonb_each(p_note) field
    where field.key <> all (fields)
      or jsonb_typeof(field.value) not in (
        'null', case field.key
          when 'price_won' then 'number'
          when 'rating' then 'number'
          when 'serving' then 'array'
          else 'string' end)
  ) then
    raise exception using errcode = '22023', message = 'note_invalid';
  end if;

  perform 1 from public.drink_records
    where id = p_record_id and user_id = target_user_id
    for update;
  if not found then
    raise exception using errcode = 'P0002', message = 'record_not_found';
  end if;

  select * into note_row from public.tasting_notes
    where drink_record_id = p_record_id;
  begin
    if p_note ? 'price_won' then
      note_row.purchase_price_won := (p_note ->> 'price_won')::integer;
      note_row.purchase_price_unit := null;
    end if;
    if p_note ? 'purchase_place' then
      note_row.purchase_place := nullif(btrim(p_note ->> 'purchase_place'), '');
    end if;
    if p_note ? 'appearance' then
      note_row.appearance := p_note ->> 'appearance';
    end if;
    if p_note ? 'appearance_texture' then
      note_row.appearance_texture := p_note ->> 'appearance_texture';
    end if;
    if p_note ? 'serving' then
      -- Each way once, in the order sent; none clears the field.
      note_row.serving := (
        select array_agg(way.key order by way.first_at)
        from (
          select way.key, min(way.at) as first_at
          from jsonb_array_elements_text(
            case jsonb_typeof(p_note -> 'serving')
              when 'array' then p_note -> 'serving' else '[]'::jsonb end
          ) with ordinality as way(key, at)
          group by way.key
        ) way);
    end if;
    if p_note ? 'aroma_memo' then
      note_row.aroma_memo := nullif(btrim(p_note ->> 'aroma_memo'), '');
    end if;
    if p_note ? 'palate_memo' then
      note_row.palate_memo := nullif(btrim(p_note ->> 'palate_memo'), '');
    end if;
    if p_note ? 'finish_memo' then
      note_row.finish_memo := nullif(btrim(p_note ->> 'finish_memo'), '');
    end if;
    if p_note ? 'rating' then
      note_row.rating := (p_note ->> 'rating')::numeric;
    end if;
    if p_note ? 'pairing' then
      note_row.pairing := nullif(btrim(p_note ->> 'pairing'), '');
    end if;
    if p_note ? 'companion_place' then
      note_row.companion_place := nullif(btrim(p_note ->> 'companion_place'), '');
    end if;
    if p_note ? 'purchased_on' then
      note_row.purchased_on := (p_note ->> 'purchased_on')::date;
    end if;
    if p_note ? 'memo' then
      note_row.one_line_note := nullif(btrim(p_note ->> 'memo'), '');
    end if;

    if num_nonnulls(note_row.purchase_price_won, note_row.purchase_price_unit,
        note_row.purchase_place, note_row.appearance, note_row.appearance_texture,
        note_row.serving, note_row.aroma_memo, note_row.palate_memo,
        note_row.finish_memo, note_row.one_line_note, note_row.pairing,
        note_row.companion_place, note_row.purchased_on, note_row.rating) = 0 then
      delete from public.tasting_notes where drink_record_id = p_record_id;
    else
      insert into public.tasting_notes as note (
        drink_record_id, purchase_price_won, purchase_price_unit, purchase_place,
        appearance, appearance_texture, serving, aroma_memo, palate_memo,
        finish_memo, one_line_note, pairing, companion_place, purchased_on,
        rating)
      values (
        p_record_id, note_row.purchase_price_won, note_row.purchase_price_unit,
        note_row.purchase_place, note_row.appearance, note_row.appearance_texture,
        note_row.serving, note_row.aroma_memo, note_row.palate_memo,
        note_row.finish_memo, note_row.one_line_note, note_row.pairing,
        note_row.companion_place, note_row.purchased_on, note_row.rating)
      on conflict (drink_record_id) do update set
        purchase_price_won = excluded.purchase_price_won,
        purchase_price_unit = excluded.purchase_price_unit,
        purchase_place = excluded.purchase_place,
        appearance = excluded.appearance,
        appearance_texture = excluded.appearance_texture,
        serving = excluded.serving,
        aroma_memo = excluded.aroma_memo,
        palate_memo = excluded.palate_memo,
        finish_memo = excluded.finish_memo,
        one_line_note = excluded.one_line_note,
        pairing = excluded.pairing,
        companion_place = excluded.companion_place,
        purchased_on = excluded.purchased_on,
        rating = excluded.rating,
        updated_at = now();
    end if;
  exception
    when check_violation or invalid_text_representation
        or numeric_value_out_of_range
        or invalid_datetime_format or datetime_field_overflow then
      raise exception using errcode = '22023', message = 'note_invalid';
  end;
  return public.soolgyul_tasting_note_view(p_record_id);
end
$function$;

revoke all on function public.soolgyul_save_my_tasting_note(uuid, jsonb) from public, anon;
grant execute on function public.soolgyul_save_my_tasting_note(uuid, jsonb) to authenticated, service_role;

drop policy tasting_notes_owner_select on public.tasting_notes;
revoke select on table public.tasting_notes from authenticated;
