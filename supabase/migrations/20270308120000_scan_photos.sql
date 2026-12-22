-- Members can contribute the full image for recognition review.
-- Keep it separate from catalog research and retain no account or judgment ID.
create table public.scan_photos (
  id uuid primary key,
  source text not null check (source in ('bottle', 'menu', 'album')),
  photo_path text generated always as ('scan-photos/' || source || '/' || id::text || '.jpg') stored unique,
  consent_version text not null check (consent_version = 'scan-v1'),
  captured_at timestamptz,
  created_at timestamptz not null default now(),
  lines text[] not null check (cardinality(lines) <= 400),
  cut boolean not null,
  state text not null check (state in ('sure', 'brand', 'unsure', 'none', 'unreadable', 'error')),
  drink_ids uuid[] not null,
  check_model text
);
create index scan_photos_expiry on public.scan_photos(created_at);
alter table public.scan_photos enable row level security;
revoke all on public.scan_photos from public, anon, authenticated;
grant select on public.scan_photos to service_role;

-- Reserve a path before uploading. Retries with the same shot id can't
-- overwrite a photo or extend the retention period.
create function public.soolgyul_reserve_scan_photo(
  p_user_id uuid, p_id uuid, p_source text, p_consent_version text, p_captured_at timestamptz,
  p_lines text[], p_cut boolean, p_state text, p_drink_ids uuid[], p_check_model text
) returns text language plpgsql security definer set search_path = '' as $$
declare
  reserved text;
begin
  if p_user_id is null or not coalesce(public.soolgyul_account_active(p_user_id), false)
     or not coalesce(public.soolgyul_adult_profile_complete(p_user_id), false)
     or p_consent_version is distinct from 'scan-v1'
     or exists (select from storage.objects where bucket_id = 'soolgyul-private'
       and name = 'scan-photos/' || p_source || '/' || p_id::text || '.jpg') then
    return null;
  end if;
  insert into public.scan_photos(id, source, consent_version, captured_at, lines, cut, state, drink_ids, check_model)
    values (p_id, p_source, p_consent_version, p_captured_at, p_lines, p_cut, p_state, p_drink_ids, p_check_model)
    on conflict (id) do nothing returning photo_path into reserved;
  return reserved;
end
$$;

-- Drop expired readings and abandoned reservations. Storage remains the
-- queue until the worker actually deletes each file through the Storage API.
create function public.soolgyul_expire_scan_photos()
 returns setof text language plpgsql security definer set search_path = '' as $$
begin
  delete from public.scan_photos p
   where p.created_at <= now() - interval '90 days'
      or (p.created_at < now() - interval '1 hour' and not exists (
        select from storage.objects o
         where o.bucket_id = 'soolgyul-private' and o.name = p.photo_path));
  return query
    select o.name from storage.objects o
     where o.bucket_id = 'soolgyul-private'
       and o.name ~ '^scan-photos/(bottle|menu|album)/[0-9a-f-]{36}\.jpg$'
       and not exists (select from public.scan_photos p where p.photo_path = o.name)
     order by o.created_at limit 500;
end
$$;

revoke all on function public.soolgyul_reserve_scan_photo(uuid,uuid,text,text,timestamptz,text[],boolean,text,uuid[],text) from public, anon, authenticated;
revoke all on function public.soolgyul_expire_scan_photos() from public, anon, authenticated;
grant execute on function public.soolgyul_reserve_scan_photo(uuid,uuid,text,text,timestamptz,text[],boolean,text,uuid[],text) to service_role;
grant execute on function public.soolgyul_expire_scan_photos() to service_role;
