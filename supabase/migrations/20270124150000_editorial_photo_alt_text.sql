-- Card-news photos carry their title and text inside the picture, which a
-- phone's screen reader cannot read. Each post photo may now keep a short
-- description that the app reads out in the photo's place; it is never shown.
-- Readers get it with each photo of getPublishedPosts, the administrator web
-- with each photo of its posts, and an editor writes it through
-- describeAdminArticlePhotos on a post they may change.

alter table public.editorial_article_media_assets
  add column alt_text text,
  add constraint editorial_article_media_assets_alt_text_check
    check (alt_text is null or btrim(alt_text) <> '');

comment on column public.editorial_article_media_assets.alt_text is
  'What a screen reader says for this photo, written by the editor. Null reads only the photo''s place in the gallery.';

-- One photo of a post as the administrator web reads it, with its
-- description.
create or replace function public.soolgyul_editorial_photo(p_id uuid, p_bucket text, p_path text)
 returns jsonb
 language sql
 stable
 set search_path to ''
as $function$
  select jsonb_build_object(
    'id', p_id,
    'url', case when p_bucket <> 'flutter-assets'
      then '/storage/v1/object/public/' || p_bucket || '/' || p_path end,
    'app_asset', case when p_bucket = 'flutter-assets' then p_path end,
    'alt_text', (
      select media.alt_text
      from public.editorial_article_media_assets media
      where media.id = p_id))
$function$;

revoke all on function public.soolgyul_editorial_photo(uuid, text, text) from public, anon, authenticated;

create or replace function public.soolgyul_get_published_posts()
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select coalesce(jsonb_agg(post.answer order by post.published_at desc, post.id), '[]'::jsonb)
  from (
    select article.id, article.published_at, jsonb_build_object(
      'id', article.id,
      'body', article.body,
      'instagram_url', article.instagram_url,
      'published_at', article.published_at,
      'photos', coalesce((
        select jsonb_agg(jsonb_build_object(
          'id', media.id,
          'url', public.soolgyul_post_photo_url(media.storage_bucket, media.storage_object_path),
          'asset_path', case when media.storage_bucket = 'flutter-assets'
            then media.storage_object_path end,
          'alt_text', media.alt_text
        ) order by media.sort_order, media.id)
        from public.editorial_article_media_assets media
        where media.article_id = article.id
      ), '[]'::jsonb),
      'interest_keys', coalesce((
        select jsonb_agg(interest.interest_key order by interest.interest_key)
        from public.editorial_article_interests interest
        where interest.article_id = article.id
      ), '[]'::jsonb)
    ) as answer
    from public.editorial_articles article
    where article.status = 'published'
      and article.published_at is not null
      and article.published_at <= now()
  ) post
$function$;

-- Sets the description of each named photo of the post: a photo id to its
-- words, or to null to clear them. Ids of other posts' photos are passed
-- over; blank words are refused.
create function public.soolgyul_admin_describe_editorial_photos(
  p_article_id uuid,
  p_alt_texts jsonb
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
  if jsonb_typeof(p_alt_texts) is distinct from 'object' or exists (
    select 1 from jsonb_each(p_alt_texts) described
    where jsonb_typeof(described.value) not in ('string', 'null')
      or btrim(described.value #>> '{}') = ''
      or described.key !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  ) then
    raise exception 'photo_description_invalid' using errcode = '22023';
  end if;
  update public.editorial_article_media_assets media
  set alt_text = btrim(described.value #>> '{}')
  from jsonb_each(p_alt_texts) described
  where media.id = described.key::uuid
    and media.article_id = p_article_id;
end
$function$;

revoke all on function public.soolgyul_admin_describe_editorial_photos(uuid, jsonb) from public, anon;
grant execute on function public.soolgyul_admin_describe_editorial_photos(uuid, jsonb) to authenticated;
