-- The administrator web reaches the server only through named operations of
-- the contract (contracts/openapi.yaml): the caller's role, the posts with
-- photo URLs made here, photo uploads the server hands out and checks, photo
-- order, the site's notices and FAQ answers, and the support inbox with a
-- photo count instead of storage paths. The console's table writes, its
-- reads of the role table and of unpublished rows, and its storage policies
-- are closed. Members' reads of published posts stay until they move too.
set local lock_timeout = '5s';

-- Whether the caller may change the post: an admin any post, an editor an
-- unpublished draft.
create function public.soolgyul_admin_article_editable(p_article_id uuid)
 returns boolean
 language sql
 stable
 security definer
 set search_path to ''
as $function$
  select public.soolgyul_admin_has_role(array['admin'])
    or (
      public.soolgyul_admin_has_role(array['editor'])
      and exists (
        select 1 from public.editorial_articles article
        where article.id = p_article_id
          and article.status = 'draft'
          and article.published_at is null
      )
    )
$function$;

revoke all on function public.soolgyul_admin_article_editable(uuid) from public, anon, authenticated;

-- One photo of a post: its URL relative to the server's address, or the
-- path of a photo shipped with the app.
create function public.soolgyul_editorial_photo(p_id uuid, p_bucket text, p_path text)
 returns jsonb
 language sql
 immutable
 set search_path to ''
as $function$
  select jsonb_build_object(
    'id', p_id,
    'url', case when p_bucket <> 'flutter-assets'
      then '/storage/v1/object/public/' || p_bucket || '/' || p_path end,
    'app_asset', case when p_bucket = 'flutter-assets' then p_path end)
$function$;

revoke all on function public.soolgyul_editorial_photo(uuid, text, text) from public, anon, authenticated;

-- The caller's role in the console; null for an account without one.
create function public.soolgyul_admin_get_my_role()
 returns text
 language sql
 stable
 security definer
 set search_path to ''
as $function$
  select access_grant.role
  from public.admin_user_roles access_grant
  where access_grant.user_id = (select auth.uid())
    and public.soolgyul_admin_has_role(array[access_grant.role])
$function$;

revoke all on function public.soolgyul_admin_get_my_role() from public, anon;
grant execute on function public.soolgyul_admin_get_my_role() to authenticated;

-- Every post, whatever its status, the last changed first.
create function public.soolgyul_admin_list_editorial_articles()
 returns jsonb
 language plpgsql
 stable
 security definer
 set search_path to ''
as $function$
begin
  if not public.soolgyul_admin_has_role() then
    raise exception 'admin_role_required' using errcode = '42501';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', article.id,
      'body', article.body,
      'instagram_url', article.instagram_url,
      'status', article.status,
      'published_at', article.published_at,
      'updated_at', article.updated_at,
      'photos', coalesce((
        select jsonb_agg(public.soolgyul_editorial_photo(
          media.id, media.storage_bucket, media.storage_object_path)
          order by media.sort_order, media.created_at, media.id)
        from public.editorial_article_media_assets media
        where media.article_id = article.id), '[]'::jsonb),
      'interest_keys', coalesce((
        select jsonb_agg(interest.interest_key order by interest.interest_key)
        from public.editorial_article_interests interest
        where interest.article_id = article.id), '[]'::jsonb)
    ) order by article.updated_at desc, article.id)
    from public.editorial_articles article
  ), '[]'::jsonb);
end
$function$;

revoke all on function public.soolgyul_admin_list_editorial_articles() from public, anon;
grant execute on function public.soolgyul_admin_list_editorial_articles() to authenticated;

-- Where a new photo of the post is uploaded: a fresh key under the post.
-- The photo-upload function signs the upload for this key.
create function public.soolgyul_admin_new_editorial_photo_key(
  p_article_id uuid,
  p_format text
)
 returns text
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  if not public.soolgyul_admin_has_role() then
    raise exception 'admin_role_required' using errcode = '42501';
  end if;
  if not exists (select 1 from public.editorial_articles where id = p_article_id) then
    raise exception 'article_not_found' using errcode = 'P0002';
  end if;
  if not public.soolgyul_admin_article_editable(p_article_id) then
    raise exception 'article_not_editable' using errcode = '42501';
  end if;
  if p_format is null or p_format not in ('jpeg', 'png', 'webp') then
    raise exception 'photo_format_invalid' using errcode = '22023';
  end if;
  return p_article_id::text || '/' || gen_random_uuid()::text
    || case p_format when 'jpeg' then '.jpg' else '.' || p_format end;
end
$function$;

revoke all on function public.soolgyul_admin_new_editorial_photo_key(uuid, text) from public, anon;
grant execute on function public.soolgyul_admin_new_editorial_photo_key(uuid, text) to authenticated;

-- Adds an uploaded photo at the end of the post's gallery. The key must be
-- one handed out for this post and the file must be there; adding it again
-- gives the same photo.
create function public.soolgyul_admin_add_editorial_photo(
  p_article_id uuid,
  p_upload_key text
)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  photo record;
begin
  if not public.soolgyul_admin_has_role() then
    raise exception 'admin_role_required' using errcode = '42501';
  end if;
  -- One photo at a time per post, so two get different places.
  perform 1 from public.editorial_articles where id = p_article_id for update;
  if not found then
    raise exception 'article_not_found' using errcode = 'P0002';
  end if;
  if not public.soolgyul_admin_article_editable(p_article_id) then
    raise exception 'article_not_editable' using errcode = '42501';
  end if;
  if p_upload_key is null
    or p_upload_key !~ ('^' || p_article_id::text
      || '/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(jpg|png|webp)$')
    or not exists (
      select 1 from storage.objects object
      where object.bucket_id = 'soolgyul-editorial' and object.name = p_upload_key)
  then
    raise exception 'photo_upload_not_found' using errcode = 'P0002';
  end if;

  select media.id, media.storage_bucket, media.storage_object_path into photo
  from public.editorial_article_media_assets media
  where media.storage_bucket = 'soolgyul-editorial'
    and media.storage_object_path = p_upload_key;
  if not found then
    insert into public.editorial_article_media_assets
      (article_id, storage_bucket, storage_object_path, sort_order)
    values (
      p_article_id, 'soolgyul-editorial', p_upload_key,
      coalesce((
        select max(media.sort_order) + 1
        from public.editorial_article_media_assets media
        where media.article_id = p_article_id), 0))
    returning id, storage_bucket, storage_object_path into photo;
  end if;
  return public.soolgyul_editorial_photo(
    photo.id, photo.storage_bucket, photo.storage_object_path);
end
$function$;

revoke all on function public.soolgyul_admin_add_editorial_photo(uuid, text) from public, anon;
grant execute on function public.soolgyul_admin_add_editorial_photo(uuid, text) to authenticated;

-- Takes a photo off its post and gives the stored file's key for the
-- photo-upload function to remove; null for a photo shipped with the app.
create function public.soolgyul_admin_delete_editorial_photo(p_photo_id uuid)
 returns text
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  photo record;
begin
  if not public.soolgyul_admin_has_role() then
    raise exception 'admin_role_required' using errcode = '42501';
  end if;
  select media.article_id, media.storage_bucket, media.storage_object_path
    into photo
  from public.editorial_article_media_assets media
  where media.id = p_photo_id;
  if not found then
    raise exception 'photo_not_found' using errcode = 'P0002';
  end if;
  if not public.soolgyul_admin_article_editable(photo.article_id) then
    raise exception 'article_not_editable' using errcode = '42501';
  end if;
  delete from public.editorial_article_media_assets where id = p_photo_id;
  return case when photo.storage_bucket = 'soolgyul-editorial'
    then photo.storage_object_path end;
end
$function$;

revoke all on function public.soolgyul_admin_delete_editorial_photo(uuid) from public, anon;
grant execute on function public.soolgyul_admin_delete_editorial_photo(uuid) to authenticated;

-- The post's gallery order: the first id is the cover. Ids of other posts'
-- photos are passed over.
create function public.soolgyul_admin_reorder_editorial_photos(
  p_article_id uuid,
  p_photo_ids uuid[]
)
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  if not public.soolgyul_admin_has_role() then
    raise exception 'admin_role_required' using errcode = '42501';
  end if;
  if not exists (select 1 from public.editorial_articles where id = p_article_id) then
    raise exception 'article_not_found' using errcode = 'P0002';
  end if;
  if not public.soolgyul_admin_article_editable(p_article_id) then
    raise exception 'article_not_editable' using errcode = '42501';
  end if;
  update public.editorial_article_media_assets media
  set sort_order = placed.position - 1
  from unnest(coalesce(p_photo_ids, '{}'::uuid[])) with ordinality as placed(id, position)
  where media.id = placed.id
    and media.article_id = p_article_id;
end
$function$;

revoke all on function public.soolgyul_admin_reorder_editorial_photos(uuid, uuid[]) from public, anon;
grant execute on function public.soolgyul_admin_reorder_editorial_photos(uuid, uuid[]) to authenticated;

-- Every notice and FAQ answer, whatever its status.
create function public.soolgyul_admin_list_site_posts()
 returns jsonb
 language plpgsql
 stable
 security definer
 set search_path to ''
as $function$
begin
  if not public.soolgyul_admin_has_role() then
    raise exception 'admin_role_required' using errcode = '42501';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', post.id,
      'kind', post.kind,
      'title', post.title,
      'body', post.body,
      'sort_order', post.sort_order,
      'status', post.status,
      'published_at', post.published_at,
      'updated_at', post.updated_at
    ) order by post.sort_order, post.updated_at desc, post.id)
    from public.site_posts post
  ), '[]'::jsonb);
end
$function$;

revoke all on function public.soolgyul_admin_list_site_posts() from public, anon;
grant execute on function public.soolgyul_admin_list_site_posts() to authenticated;

-- Writes a notice or FAQ answer: a new one without an id. An editor writes
-- drafts only, and only over a draft.
create function public.soolgyul_admin_save_site_post(
  p_id uuid,
  p_kind text,
  p_title text,
  p_body text,
  p_sort_order integer,
  p_status text
)
 returns uuid
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  is_admin boolean := public.soolgyul_admin_has_role(array['admin']);
  saved_id uuid;
begin
  if not is_admin and not public.soolgyul_admin_has_role(array['editor']) then
    raise exception 'admin_role_required' using errcode = '42501';
  end if;
  if not is_admin and p_status is distinct from 'draft' then
    raise exception 'editors_save_drafts_only' using errcode = '42501';
  end if;
  if p_id is null then
    insert into public.site_posts (kind, title, body, sort_order, status)
    values (p_kind, p_title, coalesce(p_body, ''), coalesce(p_sort_order, 0), p_status)
    returning id into saved_id;
  else
    update public.site_posts
    set kind = p_kind,
        title = p_title,
        body = coalesce(p_body, ''),
        sort_order = coalesce(p_sort_order, 0),
        status = p_status
    where id = p_id
      and (is_admin or status = 'draft')
    returning id into saved_id;
    if saved_id is null then
      raise exception 'site_post_not_editable' using errcode = '42501';
    end if;
  end if;
  return saved_id;
end
$function$;

revoke all on function public.soolgyul_admin_save_site_post(uuid, text, text, text, integer, text) from public, anon;
grant execute on function public.soolgyul_admin_save_site_post(uuid, text, text, text, integer, text) to authenticated;

-- Deletes a notice or FAQ answer; admins only.
create function public.soolgyul_admin_delete_site_post(p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  if not public.soolgyul_admin_has_role(array['admin']) then
    raise exception 'admin_role_required' using errcode = '42501';
  end if;
  delete from public.site_posts where id = p_id;
  if not found then
    raise exception 'site_post_not_found' using errcode = 'P0002';
  end if;
end
$function$;

revoke all on function public.soolgyul_admin_delete_site_post(uuid) from public, anon;
grant execute on function public.soolgyul_admin_delete_site_post(uuid) to authenticated;

-- The inbox gives how many photos an inquiry has; their links come from
-- the inquiry-photo function, which reads the keys below.
drop function public.soolgyul_admin_list_support_inquiries();

create function public.soolgyul_admin_list_support_inquiries()
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  inbox jsonb;
  listed uuid[];
begin
  if not public.soolgyul_admin_has_role(array['admin']) then
    raise exception 'admin_role_required' using errcode = '42501';
  end if;
  select
    coalesce(jsonb_agg(jsonb_build_object(
      'id', i.id,
      'type', case when i.inquiry_type in ('bug', 'usage', 'suggestion')
        then i.inquiry_type else 'other' end,
      'reply_email', i.reply_email,
      'content', i.content,
      'photo_count', coalesce(cardinality(i.attachment_paths), 0),
      'created_at', i.created_at,
      'answered_at', i.answered_at
    ) order by i.answered_at is not null, i.created_at desc), '[]'::jsonb),
    coalesce(array_agg(i.id), '{}')
  into inbox, listed
  from (
    select * from public.support_inquiries
    order by answered_at is not null, created_at desc
    limit 200
  ) i;
  insert into public.admin_access_logs (admin_user_id, action, inquiry_ids, ip)
  values ((select auth.uid()), 'list_support_inquiries', listed,
    public.soolgyul_request_ip());
  return inbox;
end
$function$;

revoke all on function public.soolgyul_admin_list_support_inquiries() from public, anon;
grant execute on function public.soolgyul_admin_list_support_inquiries() to authenticated;

-- The stored keys of an inquiry's photos, in order; admins only.
create function public.soolgyul_admin_support_inquiry_photo_keys(p_inquiry_id uuid)
 returns text[]
 language plpgsql
 stable
 security definer
 set search_path to ''
as $function$
declare
  keys text[];
begin
  if not public.soolgyul_admin_has_role(array['admin']) then
    raise exception 'admin_role_required' using errcode = '42501';
  end if;
  select coalesce(i.attachment_paths, '{}') into keys
  from public.support_inquiries i
  where i.id = p_inquiry_id;
  if not found then
    raise exception 'support_inquiry_not_found' using errcode = 'P0002';
  end if;
  return keys;
end
$function$;

revoke all on function public.soolgyul_admin_support_inquiry_photo_keys(uuid) from public, anon;
grant execute on function public.soolgyul_admin_support_inquiry_photo_keys(uuid) to authenticated;

-- The console's table access is closed, and members read published posts
-- through soolgyul_get_published_posts, so no signed-in client reads or
-- writes the editorial tables.
revoke all on public.editorial_articles,
  public.editorial_article_media_assets, public.editorial_article_interests
  from authenticated;
drop policy editorial_articles_admin_insert on public.editorial_articles;
drop policy editorial_articles_admin_update on public.editorial_articles;
drop policy editorial_articles_admin_delete_draft on public.editorial_articles;
drop policy editorial_article_media_admin_insert on public.editorial_article_media_assets;
drop policy editorial_article_media_admin_update on public.editorial_article_media_assets;
drop policy editorial_article_media_admin_delete on public.editorial_article_media_assets;
drop policy editorial_article_interests_admin_insert on public.editorial_article_interests;
drop policy editorial_article_interests_admin_delete on public.editorial_article_interests;
drop policy editorial_articles_authenticated_select on public.editorial_articles;
drop policy editorial_article_media_authenticated_select on public.editorial_article_media_assets;
drop policy editorial_article_interests_authenticated_select on public.editorial_article_interests;

-- The site reads published notices with the publishable key; no signed-in
-- client reads or writes them.
revoke all on public.site_posts from authenticated;
drop policy site_posts_authenticated_select on public.site_posts;
drop policy site_posts_admin_insert on public.site_posts;
drop policy site_posts_admin_update on public.site_posts;
drop policy site_posts_admin_delete on public.site_posts;

revoke all on public.admin_user_roles from authenticated;
drop policy admin_user_roles_owner_select on public.admin_user_roles;

-- Post photos are uploaded through a signed upload and removed by the
-- photo-upload function; inquiry photos are signed by the inquiry-photo
-- function. No client policy on these files is left.
drop policy soolgyul_editorial_media_admin_select on storage.objects;
drop policy soolgyul_editorial_media_admin_insert on storage.objects;
drop policy soolgyul_editorial_media_admin_update on storage.objects;
drop policy soolgyul_editorial_media_admin_delete on storage.objects;
drop policy soolgyul_private_admin_inquiry_read on storage.objects;
drop function public.soolgyul_editorial_object_editable(text);
