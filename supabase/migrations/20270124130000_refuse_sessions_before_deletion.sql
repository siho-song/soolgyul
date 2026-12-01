-- A phone still signed in to an account whose deletion was asked for on
-- another phone keeps its access token for up to an hour, and its reads
-- came back empty, as if every record were gone. Every API call made with a
-- token issued before the deletion request is now refused with
-- account_deletion_requested, which the app reads as the sign-out it is.
-- A token of a new sign-in (the restore within seven days) is issued after
-- the request and passes.
create or replace function public.soolgyul_refuse_sessions_before_deletion()
returns void
language plpgsql
stable
security definer
set search_path to ''
as $$
declare
  claims jsonb := nullif(current_setting('request.jwt.claims', true), '')::jsonb;
begin
  if claims is null
    or claims ->> 'role' is distinct from 'authenticated'
    or jsonb_typeof(claims -> 'iat') is distinct from 'number'
  then
    return;
  end if;
  if exists (
    select 1
    from public.users u
    where u.id = auth.uid()
      and u.deletion_requested_at > to_timestamp((claims ->> 'iat')::double precision)
  ) then
    raise exception using errcode = '42501', message = 'account_deletion_requested';
  end if;
end
$$;

-- PostgREST runs it before every request, as the caller's role.
revoke all on function public.soolgyul_refuse_sessions_before_deletion() from public;
grant execute on function public.soolgyul_refuse_sessions_before_deletion()
  to anon, authenticated, service_role;

-- The role exists on a Supabase project only, so a plain Postgres is left
-- as it is.
do $$
begin
  if exists (select 1 from pg_catalog.pg_roles where rolname = 'authenticator') then
    alter role authenticator
      set pgrst.db_pre_request = 'public.soolgyul_refuse_sessions_before_deletion';
    notify pgrst, 'reload config';
  end if;
end
$$;
