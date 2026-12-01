-- The per-person limits (a session's ten, an address's five a day) are the
-- point; the cap on all visitors together is dropped for now. A refused
-- visitor is told when the next card can be made: the refusal's detail is
-- the moment the binding limit's oldest counted attempt leaves its 24 hours.
create or replace function public.soolgyul_limit_anonymous_taste_card_attempts() returns trigger
language plpgsql security definer
set search_path to ''
as $$
declare
  session_retry_at timestamptz;
  address_retry_at timestamptz;
  retry_at timestamptz;
begin
  if new.anonymous_session_digest is null then
    return new;
  end if;
  -- Requests of one session, and of one address, wait for each other, so
  -- the counts below see every earlier one.
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(new.anonymous_session_digest, 0)
  );
  -- At the limit, a card may be made again once the tenth newest attempt
  -- of the last 24 hours leaves them; under it there is no tenth.
  select attempt_row.created_at + interval '24 hours'
  into session_retry_at
  from public.taste_card_generation_attempts attempt_row
  where attempt_row.anonymous_session_digest = new.anonymous_session_digest
    and attempt_row.created_at > now() - interval '24 hours'
  order by attempt_row.created_at desc
  offset 9
  limit 1;
  if new.client_address_digest is not null then
    perform pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended(new.client_address_digest, 1)
    );
    select attempt_row.created_at + interval '24 hours'
    into address_retry_at
    from public.taste_card_generation_attempts attempt_row
    where attempt_row.client_address_digest = new.client_address_digest
      and attempt_row.created_at > now() - interval '24 hours'
    order by attempt_row.created_at desc
    offset 4
    limit 1;
  end if;
  -- Both limits must let the visitor through: the later moment binds.
  retry_at := greatest(session_retry_at, address_retry_at);
  if retry_at is not null then
    raise exception using
      errcode = 'P0001',
      message = 'anonymous_generation_limit_reached',
      detail = pg_catalog.to_char(
        retry_at at time zone 'UTC',
        'YYYY-MM-DD"T"HH24:MI:SS"Z"'
      );
  end if;
  return new;
end;
$$;
