-- A member may set a profile photo that friends see next to their name. The photo sits in its own public
-- bucket under the member's folder, named by its content's SHA-256, so the
-- address is not guessed from the account alone and the same photo sent
-- again lands in place. The app uploads it as the member; only the server
-- (the friends function) points users.photo_path at it and removes the
-- photo it replaces. Withdrawal removes the folder with the private one.
set local lock_timeout = '5s';

alter table public.users
  add column photo_path text
    check (photo_path is null
      or photo_path ~ '^[0-9a-f-]{36}/[0-9a-f]{64}[.](jpg|png|webp)$');

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('soolgyul-profile', 'soolgyul-profile', true, 5242880,
        '{image/jpeg,image/png,image/webp}');

-- A profile photo goes only to <own id>/<sha256>.<format>, twenty a day at most.
create function public.soolgyul_profile_upload_allowed(object_name text) returns boolean
language sql stable security definer
set search_path to ''
as $$
  select public.soolgyul_my_account_ready()
    and object_name ~ ('^' || auth.uid()::text || '/[0-9a-f]{64}[.](jpg|png|webp)$')
    and (
      select count(*)
      from storage.objects stored
      where stored.bucket_id = 'soolgyul-profile'
        and stored.name like auth.uid()::text || '/%'
        and stored.name <> object_name
        and stored.created_at > now() - interval '24 hours'
    ) < 20;
$$;
revoke all on function public.soolgyul_profile_upload_allowed(text) from public, anon;
grant execute on function public.soolgyul_profile_upload_allowed(text) to authenticated, service_role;

create policy soolgyul_profile_owner_insert on storage.objects
  for insert to authenticated
  with check (bucket_id = 'soolgyul-profile'
    and public.soolgyul_profile_upload_allowed(name));

-- Sending the same photo again replaces it in place (an upsert reads first).
create policy soolgyul_profile_owner_read on storage.objects
  for select to authenticated
  using (bucket_id = 'soolgyul-profile'
    and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy soolgyul_profile_owner_update on storage.objects
  for update to authenticated
  using (bucket_id = 'soolgyul-profile'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and (select public.soolgyul_my_account_ready()))
  with check (bucket_id = 'soolgyul-profile'
    and public.soolgyul_profile_upload_allowed(name));
