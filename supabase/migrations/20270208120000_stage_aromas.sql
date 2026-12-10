-- The questionnaire's 맛과 질감 and 여운 pages now have a 느낀 향 tab: a
-- member may also say which aromas were felt in the mouth and which
-- stayed after. They are what the member wrote, not
-- answers: the card and the fit do not read them, so they sit on the
-- record's tasting note (dictionary aroma keys, in the order picked), come
-- with the request that makes the card like the look, and are changed
-- through the note's RPC. Older records have none.
set local lock_timeout = '5s';

alter table public.tasting_notes
  add column palate_aromas text[],
  add column finish_aromas text[],
  add constraint tasting_notes_palate_aromas_check
    check (palate_aromas is null or (cardinality(palate_aromas) >= 1
      and public.soolgyul_catalog_text_array_is_valid(
        palate_aromas, 40, '^[a-z][a-z0-9_]{0,59}$'))),
  add constraint tasting_notes_finish_aromas_check
    check (finish_aromas is null or (cardinality(finish_aromas) >= 1
      and public.soolgyul_catalog_text_array_is_valid(
        finish_aromas, 40, '^[a-z][a-z0-9_]{0,59}$'))),
  drop constraint tasting_notes_not_empty,
  add constraint tasting_notes_not_empty
    check (num_nonnulls(purchase_price_won, purchase_place, appearance,
      appearance_texture, serving, aroma_memo, palate_memo, finish_memo,
      one_line_note, companion_place, pairing, purchased_on, rating,
      vintage_year, palate_aromas, finish_aromas) > 0);

-- Aroma keys as a note keeps them: each once, in the order first sent;
-- null for none, for an empty list and for anything not a list.
create function public.soolgyul_note_aromas(p_aromas jsonb)
 returns text[]
 language sql
 immutable
 set search_path to ''
as $function$
  select array_agg(aroma.key order by aroma.first_at)
  from (
    select aroma.key, min(aroma.at) as first_at
    from jsonb_array_elements_text(
      case jsonb_typeof(p_aromas) when 'array' then p_aromas else '[]'::jsonb end
    ) with ordinality as aroma(key, at)
    group by aroma.key
  ) aroma
$function$;

revoke all on function public.soolgyul_note_aromas(jsonb) from public, anon, authenticated;
grant execute on function public.soolgyul_note_aromas(jsonb) to service_role;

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
    'serving', 'aroma_memo', 'palate_memo', 'finish_memo', 'memo', 'pairing',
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
        note_row.serving, note_row.aroma_memo, note_row.palate_memo,
        note_row.finish_memo, note_row.one_line_note, note_row.pairing,
        note_row.companion_place, note_row.purchased_on, note_row.rating,
        note_row.vintage_year, note_row.palate_aromas,
        note_row.finish_aromas) = 0 then
      delete from public.tasting_notes where drink_record_id = p_record_id;
    else
      insert into public.tasting_notes as note (
        drink_record_id, purchase_price_won, purchase_price_unit, purchase_place,
        appearance, appearance_texture, serving, aroma_memo, palate_memo,
        finish_memo, one_line_note, pairing, companion_place, purchased_on,
        rating, vintage_year, palate_aromas, finish_aromas)
      values (
        p_record_id, note_row.purchase_price_won, note_row.purchase_price_unit,
        note_row.purchase_place, note_row.appearance, note_row.appearance_texture,
        note_row.serving, note_row.aroma_memo, note_row.palate_memo,
        note_row.finish_memo, note_row.one_line_note, note_row.pairing,
        note_row.companion_place, note_row.purchased_on, note_row.rating,
        note_row.vintage_year, note_row.palate_aromas, note_row.finish_aromas)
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


create or replace function public.soolgyul_finalize_taste_card_generation(input_bundle jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  attempt_row public.taste_card_generation_attempts%rowtype;
  request_row jsonb := input_bundle->'request';
  identification_row jsonb := input_bundle->'alcohol_identification';
  rendered_row jsonb := input_bundle->'rendered_view';
  snapshot_row jsonb := input_bundle->'semantic_snapshot';
  answer_row jsonb;
  generated_snapshot_id uuid := gen_random_uuid();
  principal_kind text := input_bundle #>> '{principal,kind}';
  selected_catalog_id uuid;
  resolved_alcohol_item_id uuid;
begin
  if jsonb_typeof(input_bundle) is distinct from 'object'
    or jsonb_typeof(request_row) is distinct from 'object'
    or jsonb_typeof(identification_row) is distinct from 'object'
    or jsonb_typeof(rendered_row) is distinct from 'object'
    or jsonb_typeof(snapshot_row) is distinct from 'object'
  then
    raise exception using
      errcode = '22023',
      message = 'taste card finalization bundle is invalid';
  end if;

  if input_bundle->>'wire_schema_version' is distinct from 'taste-card-result-wire-v3' then
    raise exception using
      errcode = '22023',
      message = 'taste card wire schema version is invalid';
  end if;

  if (
    rendered_row #>> '{metadata,schema_version}' is distinct from '3'
    or rendered_row #>> '{metadata,snapshot_ref}'
      is distinct from input_bundle->>'snapshot_ref'
    or nullif(btrim(coalesce(input_bundle->>'engine_version', '')), '') is null
    or pg_column_size(rendered_row) > 131072
    or pg_column_size(snapshot_row) > 524288
  ) then
    raise exception using
      errcode = '22023',
      message = 'taste card snapshot is invalid';
  end if;

  select existing_attempt.*
  into attempt_row
  from public.taste_card_generation_attempts existing_attempt
  where existing_attempt.attempt_ref = input_bundle->>'attempt_ref'
  for update;

  if not found then
    raise exception using
      errcode = 'P0002',
      message = 'generation attempt not found';
  end if;
  if attempt_row.request_digest is distinct from input_bundle->>'request_digest' then
    raise exception using errcode = '22023', message = 'idempotency_conflict';
  end if;
  if attempt_row.idempotency_key is distinct from
    (request_row->>'idempotency_key')::uuid
  then
    raise exception using errcode = '22023', message = 'idempotency key mismatch';
  end if;

  if principal_kind = 'authenticated' then
    if attempt_row.owner_user_id is distinct from
      (input_bundle #>> '{principal,user_id}')::uuid
    then
      raise exception using errcode = '42501', message = 'generation principal mismatch';
    end if;
    if not public.soolgyul_account_active(attempt_row.owner_user_id)
      or not public.soolgyul_adult_profile_complete(attempt_row.owner_user_id)
    then
      raise exception using errcode = '42501', message = 'completed adult profile required';
    end if;
  elsif principal_kind = 'anonymous' then
    if attempt_row.anonymous_session_digest is distinct from
      input_bundle #>> '{principal,anonymous_session_digest}'
    then
      raise exception using errcode = '42501', message = 'generation principal mismatch';
    end if;
    if encode(
      extensions.digest(request_row->>'anonymous_session_id', 'sha256'),
      'hex'
    ) is distinct from attempt_row.anonymous_session_digest
    then
      raise exception using errcode = '42501', message = 'anonymous session mismatch';
    end if;
  else
    raise exception using errcode = '22023', message = 'generation principal invalid';
  end if;

  if attempt_row.state = 'final' then
    return public.soolgyul_build_taste_card_result(attempt_row.result_summary_id);
  end if;

  if identification_row->>'mode' is distinct from 'catalog_match' then
    raise exception using errcode = '22023', message = 'identification mode is invalid';
  end if;

  selected_catalog_id := nullif(
    identification_row->>'alcohol_item_id',
    ''
  )::uuid;
  if selected_catalog_id is null then
    raise exception using errcode = '22023', message = 'catalog identifier required';
  end if;

  select item_row.id
  into resolved_alcohol_item_id
  from public.alcohol_items item_row
  where item_row.id = selected_catalog_id
    and item_row.publish_status = 'published';

  if resolved_alcohol_item_id is null then
    raise exception using errcode = '22023', message = 'catalog identifier is not publishable';
  end if;

  insert into public.drink_records (
    id,
    user_id,
    anonymous_session_id,
    questionnaire_version,
    alcohol_item_id,
    idempotency_key
  )
  values (
    attempt_row.reserved_record_id,
    case when principal_kind = 'authenticated' then attempt_row.owner_user_id else null end,
    case when principal_kind = 'anonymous' then request_row->>'anonymous_session_id' else null end,
    request_row->>'questionnaire_version',
    resolved_alcohol_item_id,
    request_row->>'idempotency_key'
  );

  -- The record's first note: the memo written with the answers, and the
  -- look chosen with them (input_bundle.look, which the function that
  -- writes the card has checked against the choices of the drink's kind),
  -- the wine's year entered with the drink, and the aromas picked for the
  -- palate and the finish (checked by that function against the
  -- questionnaire's aromas).
  insert into public.tasting_notes (
    drink_record_id, one_line_note, appearance, appearance_texture,
    vintage_year, palate_aromas, finish_aromas)
  select attempt_row.reserved_record_id, first_note.memo,
    first_note.appearance, first_note.appearance_texture,
    first_note.vintage_year, first_note.palate_aromas,
    first_note.finish_aromas
  from (
    select
      case when btrim(coalesce(request_row->>'q7_free_text', '')) <> ''
        then request_row->>'q7_free_text' end as memo,
      input_bundle #>> '{look,appearance}' as appearance,
      input_bundle #>> '{look,appearance_texture}' as appearance_texture,
      (identification_row->>'vintage_year')::integer as vintage_year,
      public.soolgyul_note_aromas(request_row->'palate_aromas') as palate_aromas,
      public.soolgyul_note_aromas(request_row->'finish_aromas') as finish_aromas
  ) first_note
  where num_nonnulls(first_note.memo, first_note.appearance,
    first_note.appearance_texture, first_note.vintage_year,
    first_note.palate_aromas, first_note.finish_aromas) > 0;

  for answer_row in
    select value
    from jsonb_array_elements(coalesce(request_row->'answers', '[]'::jsonb))
  loop
    insert into public.drink_record_answers (
      drink_record_id,
      question_key,
      selected_option_keys
    )
    values (
      attempt_row.reserved_record_id,
      answer_row->>'question_key',
      array(
        select jsonb_array_elements_text(
          coalesce(answer_row->'selected_option_keys', '[]'::jsonb)
        )
      )
    );
  end loop;

  insert into public.taste_cards (
    id,
    drink_record_id,
    snapshot_id,
    snapshot_ref,
    lifecycle,
    canonical_schema_version,
    semantic_snapshot,
    rendered_snapshot,
    snapshot_created_at
  )
  values (
    attempt_row.reserved_result_summary_id,
    attempt_row.reserved_record_id,
    generated_snapshot_id,
    input_bundle->>'snapshot_ref',
    'final',
    input_bundle->>'engine_version',
    snapshot_row,
    rendered_row,
    now()
  );

  update public.taste_card_generation_attempts
  set state = 'final',
      error_code = null,
      retry_after = null,
      result_summary_id = attempt_row.reserved_result_summary_id,
      claim_snapshot_id = generated_snapshot_id,
      conversion_key_version = input_bundle->>'conversion_key_version',
      conversion_expires_at = nullif(
        input_bundle->>'conversion_expires_at',
        ''
      )::timestamptz,
      completed_at = now(),
      updated_at = now()
  where id = attempt_row.id;

  return public.soolgyul_build_taste_card_result(
    attempt_row.reserved_result_summary_id
  );
end;
$function$;

