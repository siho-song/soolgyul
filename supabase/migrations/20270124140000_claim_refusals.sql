-- A web card claimed by another account, or claimed after its week, was
-- refused with the same 'access denied' as a forged proof, so the app could
-- only say that something failed. The two now raise their own messages
-- (anonymous_result_claimed, anonymous_result_expired), which the claim
-- function answers with their own error codes. The proof is still checked
-- first; the owner's own retry stays a no-op, expired or not.
set local lock_timeout = '5s';

create or replace function public.soolgyul_convert_anonymous_taste_card(target_user_id uuid, target_result_summary_id uuid, target_anonymous_session_digest text, target_idempotency_key uuid)
 RETURNS TABLE(drink_record_id uuid, result_summary_id uuid, claim_snapshot_id uuid, converted boolean)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  target_record public.drink_records%rowtype;
  target_snapshot_id uuid;
  did_convert boolean := false;
begin
  if target_user_id is null
    or target_result_summary_id is null
    or target_idempotency_key is null
    or target_anonymous_session_digest is null
    or target_anonymous_session_digest !~ '^[0-9a-f]{64}$'
  then
    raise exception using
      errcode = '22023',
      message = 'invalid anonymous taste card conversion request';
  end if;

  -- Use the same user-then-record lock order as account/profile writes.
  perform 1 from public.users u where u.id = target_user_id for update;
  if not found or not public.soolgyul_account_active(target_user_id) then
    raise exception using
      errcode = '42501',
      message = 'active account required';
  end if;

  if not public.soolgyul_adult_profile_complete(target_user_id) then
    raise exception using
      errcode = '42501',
      message = 'completed adult profile required';
  end if;

  select record_row.*
  into target_record
  from public.taste_cards summary_row
  join public.drink_records record_row
    on record_row.id = summary_row.drink_record_id
  where summary_row.lifecycle = 'final' and summary_row.id = target_result_summary_id
  for update of record_row;

  if not found then
    raise exception using
      errcode = 'P0002',
      message = 'taste card result not found';
  end if;

  select summary_row.snapshot_id
  into target_snapshot_id
  from public.taste_cards summary_row
  where summary_row.lifecycle = 'final' and summary_row.id = target_result_summary_id;

  if target_snapshot_id is null then
    raise exception using
      errcode = '55000',
      message = 'final taste card snapshot required';
  end if;

  if not exists (
    select 1
    from public.taste_card_generation_attempts attempt_row
    where attempt_row.anonymous_session_digest = target_anonymous_session_digest
      and attempt_row.result_summary_id = target_result_summary_id
      and attempt_row.claim_snapshot_id = target_snapshot_id
      and attempt_row.state = 'final'
  ) then
    raise exception using
      errcode = '42501',
      message = 'anonymous taste card proof is invalid';
  end if;

  if target_record.user_id is not null
    and target_record.user_id <> target_user_id
  then
    raise exception using
      errcode = 'P0001',
      message = 'anonymous_result_claimed';
  end if;

  if target_record.user_id is null then
    if not exists (
      select 1
      from public.taste_card_generation_attempts attempt_row
      where attempt_row.anonymous_session_digest = target_anonymous_session_digest
        and attempt_row.result_summary_id = target_result_summary_id
        and attempt_row.claim_snapshot_id = target_snapshot_id
        and attempt_row.state = 'final'
        and attempt_row.conversion_expires_at > now()
    ) then
      raise exception using
        errcode = 'P0001',
        message = 'anonymous_result_expired';
    end if;

    update public.drink_records
    set user_id = target_user_id,
        anonymous_session_id = null,
        updated_at = now()
    where id = target_record.id;
    did_convert := true;
  end if;

  return query
  select
    target_record.id,
    target_result_summary_id,
    target_snapshot_id,
    did_convert;
end;
$function$;
