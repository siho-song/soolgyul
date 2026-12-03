-- An active member has no deletion date, so the restore check compared a
-- null and answered null. The contract says a boolean, and the app reads
-- this at every sign-in: the null broke every sign-in. Nothing to restore
-- is false.
create or replace function public.soolgyul_get_my_deletion_state() returns jsonb
    language plpgsql security definer
    set search_path to ''
    as $$
declare u public.users%rowtype;
begin
 if auth.uid() is null then raise exception 'authentication_required'; end if;
 select * into u from public.users where id=auth.uid();
 if not found then raise exception 'account_not_found'; end if;
 return jsonb_build_object('deletion_state',case when u.purged_at is not null then 'purged'
   when u.deletion_requested_at is not null then 'scheduled' else 'active' end,
  'requested_at',u.deletion_requested_at,
  'scheduled_deletion_at',public.soolgyul_deletion_due_at(u.deletion_requested_at),
  'restore_available',coalesce(u.purged_at is null and u.disabled_at is null
    and public.soolgyul_deletion_due_at(u.deletion_requested_at)>statement_timestamp(), false),
  'provider_revoked',u.deletion_provider_revoked_at is not null);
end; $$;
