-- The app no longer lets a member write a note on the aroma, the palate or
-- the finish: the three memo columns go, with what they held. The note's
-- read and save RPCs are made again first (they name the columns), then the
-- columns are dropped. A note that held only memos is empty now and goes,
-- as the save RPC removes an empty note. The friends' notes read also takes
-- one friend, for the page of a single friend's notes.
set local lock_timeout = '5s';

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
    'pairing', n.pairing,
    'companion_place', n.companion_place,
    'rating', n.rating,
    'purchased_on', n.purchased_on,
    'price_won', n.purchase_price_won,
    'purchase_place', public.soolgyul_purchase_place_words(n.purchase_place),
    'memo', n.one_line_note,
    'vintage_year', n.vintage_year,
    'palate_aromas', coalesce(to_jsonb(n.palate_aromas), '[]'::jsonb),
    'finish_aromas', coalesce(to_jsonb(n.finish_aromas), '[]'::jsonb))
  from (select p_record_id as id) record
  left join public.tasting_notes n on n.drink_record_id = record.id
$function$;


create or replace function public.soolgyul_save_my_tasting_note(p_record_id uuid, p_note jsonb)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  target_user_id uuid := auth.uid();
  fields constant text[] := array[
    'price_won', 'purchase_place', 'appearance', 'appearance_texture',
    'serving', 'memo', 'pairing',
    'companion_place', 'purchased_on', 'rating', 'vintage_year',
    'palate_aromas', 'finish_aromas'];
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
          when 'vintage_year' then 'number'
          when 'serving' then 'array'
          when 'palate_aromas' then 'array'
          when 'finish_aromas' then 'array'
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
    if p_note ? 'vintage_year' then
      note_row.vintage_year := (p_note ->> 'vintage_year')::integer;
    end if;
    if p_note ? 'memo' then
      note_row.one_line_note := nullif(btrim(p_note ->> 'memo'), '');
    end if;
    -- The aromas of the palate and of the finish: each once, in the order
    -- sent; none clears the field. The keys are checked by the table.
    if p_note ? 'palate_aromas' then
      note_row.palate_aromas := public.soolgyul_note_aromas(p_note -> 'palate_aromas');
    end if;
    if p_note ? 'finish_aromas' then
      note_row.finish_aromas := public.soolgyul_note_aromas(p_note -> 'finish_aromas');
    end if;

    if num_nonnulls(note_row.purchase_price_won, note_row.purchase_price_unit,
        note_row.purchase_place, note_row.appearance, note_row.appearance_texture,
        note_row.serving, note_row.one_line_note, note_row.pairing,
        note_row.companion_place, note_row.purchased_on, note_row.rating,
        note_row.vintage_year, note_row.palate_aromas,
        note_row.finish_aromas) = 0 then
      delete from public.tasting_notes where drink_record_id = p_record_id;
    else
      insert into public.tasting_notes as note (
        drink_record_id, purchase_price_won, purchase_price_unit, purchase_place,
        appearance, appearance_texture, serving, one_line_note, pairing,
        companion_place, purchased_on, rating, vintage_year, palate_aromas, finish_aromas)
      values (
        p_record_id, note_row.purchase_price_won, note_row.purchase_price_unit,
        note_row.purchase_place, note_row.appearance, note_row.appearance_texture,
        note_row.serving, note_row.one_line_note, note_row.pairing,
        note_row.companion_place, note_row.purchased_on, note_row.rating,
        note_row.vintage_year, note_row.palate_aromas, note_row.finish_aromas)
      on conflict (drink_record_id) do update set
        purchase_price_won = excluded.purchase_price_won,
        purchase_price_unit = excluded.purchase_price_unit,
        purchase_place = excluded.purchase_place,
        appearance = excluded.appearance,
        appearance_texture = excluded.appearance_texture,
        serving = excluded.serving,
        one_line_note = excluded.one_line_note,
        pairing = excluded.pairing,
        companion_place = excluded.companion_place,
        purchased_on = excluded.purchased_on,
        rating = excluded.rating,
        vintage_year = excluded.vintage_year,
        palate_aromas = excluded.palate_aromas,
        finish_aromas = excluded.finish_aromas,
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

alter table public.tasting_notes
  drop column aroma_memo,
  drop column palate_memo,
  drop column finish_memo;

delete from public.tasting_notes
where num_nonnulls(purchase_price_won, purchase_place, appearance,
    appearance_texture, serving, one_line_note, companion_place, pairing,
    purchased_on, rating, vintage_year, palate_aromas, finish_aromas) = 0;

-- Dropping a column drops the check that named it.
alter table public.tasting_notes
  drop constraint if exists tasting_notes_not_empty,
  add constraint tasting_notes_not_empty
    check (num_nonnulls(purchase_price_won, purchase_place, appearance,
      appearance_texture, serving, one_line_note, companion_place, pairing,
      purchased_on, rating, vintage_year, palate_aromas, finish_aromas) > 0);

-- The friends' notes the member sees, the newest first: at most p_limit
-- recorded before p_before (every one when null), and with p_friend_id only
-- that friend's. Each carries the friend, the bottle, the one-line note and
-- the 나도 궁금해요 count.
drop function public.soolgyul_friend_notes(uuid, timestamp with time zone, integer);

create function public.soolgyul_friend_notes(
  p_user_id uuid,
  p_before timestamp with time zone,
  p_limit integer,
  p_friend_id uuid default null
) returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select coalesce(jsonb_agg(note order by note ->> 'recorded_at' desc, note ->> 'id' desc), '[]'::jsonb)
  from (
    select jsonb_build_object(
      'id', record.id,
      'friend_id', friend.id,
      'friend_name', nullif(btrim(friend.display_name), ''),
      'drink_id', record.alcohol_item_id,
      'recorded_at', record.created_at,
      'note', nullif(btrim(written.one_line_note), '')) as note
    from public.user_friends pair
    join public.users friend
      on friend.id = case when pair.user_low = p_user_id then pair.user_high else pair.user_low end
     and friend.account_status = 'active'
    join public.drink_records record on record.user_id = friend.id and record.is_public
    left join public.tasting_notes written on written.drink_record_id = record.id
    where (pair.user_low = p_user_id or pair.user_high = p_user_id)
      and (p_friend_id is null or friend.id = p_friend_id)
      and (p_before is null or record.created_at < p_before)
      and exists (
        select 1 from public.taste_cards card
        where card.drink_record_id = record.id and card.lifecycle = 'final')
    order by record.created_at desc, record.id desc
    limit p_limit
  ) page
$function$;

revoke all on function public.soolgyul_friend_notes(uuid, timestamp with time zone, integer, uuid) from public, anon, authenticated;
grant execute on function public.soolgyul_friend_notes(uuid, timestamp with time zone, integer, uuid) to service_role;
