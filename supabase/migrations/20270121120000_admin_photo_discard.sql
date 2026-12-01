-- An admin photo upload whose add step failed left its file in the bucket
-- with nothing pointing at it. The console now discards such an upload: the
-- database checks the key was one handed out for a post the caller may
-- change and that no photo uses it, and gives the key for the photo
-- function to remove.
set local lock_timeout = '5s';

create function public.soolgyul_admin_discard_editorial_photo_upload(p_upload_key text)
 returns text
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  article_id uuid;
begin
  if not public.soolgyul_admin_has_role() then
    raise exception 'admin_role_required' using errcode = '42501';
  end if;
  if p_upload_key is null or p_upload_key !~
    '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(jpg|png|webp)$'
  then
    raise exception 'photo_upload_not_found' using errcode = 'P0002';
  end if;
  article_id := split_part(p_upload_key, '/', 1)::uuid;
  if not exists (select 1 from public.editorial_articles where id = article_id) then
    raise exception 'article_not_found' using errcode = 'P0002';
  end if;
  if not public.soolgyul_admin_article_editable(article_id) then
    raise exception 'article_not_editable' using errcode = '42501';
  end if;
  -- A file a photo uses is that photo's; deleting the photo removes it.
  if exists (
    select 1 from public.editorial_article_media_assets media
    where media.storage_bucket = 'soolgyul-editorial'
      and media.storage_object_path = p_upload_key)
  then
    return null;
  end if;
  return p_upload_key;
end
$function$;

revoke all on function public.soolgyul_admin_discard_editorial_photo_upload(text) from public, anon;
grant execute on function public.soolgyul_admin_discard_editorial_photo_upload(text) to authenticated;
