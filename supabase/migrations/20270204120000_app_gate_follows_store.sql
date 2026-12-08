-- Every release in the stores is a required update. The minimum version was
-- raised by hand, and raising it before the store carries the version locks
-- every member out. An hourly job now reads the version each store gives
-- out and raises the minimum to it, never lowering it; the job holds one
-- secret that opens this function alone.
set local lock_timeout = '5s';

-- The hourly job's secret is kept in the vault under this name.
create function public.soolgyul_require_app_gate_job(job_secret text)
returns void
language plpgsql stable security definer
set search_path to ''
as $$
declare expected text;
begin
  select decrypted_secret into expected from vault.decrypted_secrets
  where name = 'app_gate_job_secret';
  if expected is null or job_secret is null or job_secret <> expected then
    raise exception using errcode = 'P0001', message = 'app_gate_job_refused';
  end if;
end;
$$;
revoke all on function public.soolgyul_require_app_gate_job(text)
  from public, anon, authenticated;

-- Raises [p_platform]'s minimum to [store_version], the version its store
-- gives out now; a version not above the minimum leaves it. Answers the
-- minimum held afterwards and whether it was raised.
create function public.soolgyul_raise_app_minimum(
  job_secret text,
  p_platform text,
  store_version text
)
returns jsonb
language plpgsql security definer
set search_path to ''
as $$
declare
  wanted text[] := regexp_match(
    coalesce(store_version, ''), '^([0-9]{1,4})[.]([0-9]{1,4})[.]([0-9]{1,4})$');
  held text;
begin
  perform public.soolgyul_require_app_gate_job(job_secret);
  if p_platform is null or p_platform not in ('ios', 'android') then
    raise exception using errcode = '22023', message = 'app_platform_invalid';
  end if;
  if wanted is null then
    raise exception using errcode = '22023', message = 'store_version_invalid';
  end if;
  insert into public.app_gates (platform) values (p_platform)
  on conflict (platform) do nothing;
  select minimum_version into held from public.app_gates
  where platform = p_platform for update;
  if wanted::int[] <= (regexp_match(held, '^([0-9]+)[.]([0-9]+)[.]([0-9]+)$'))::int[] then
    return jsonb_build_object('minimum_version', held, 'raised', false);
  end if;
  update public.app_gates
  set minimum_version = store_version, updated_at = now()
  where platform = p_platform;
  return jsonb_build_object('minimum_version', store_version, 'raised', true);
end;
$$;
revoke all on function public.soolgyul_raise_app_minimum(text, text, text)
  from public, authenticated;
grant execute on function public.soolgyul_raise_app_minimum(text, text, text)
  to anon, service_role;
