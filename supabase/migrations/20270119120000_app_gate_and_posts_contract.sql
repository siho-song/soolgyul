-- The app read the update gate and the posts as tables: it compared versions
-- itself, embedded the post tables and made the photos' storage URLs. Both
-- are now operations of the contract (getAppGate, getPublishedPosts): the
-- server decides whether an app goes on and hands out each photo's URL. No
-- visitor reads the post tables any more; signed-in reads of them stay for
-- the administrator web, which edits them. The gate table stays readable:
-- the 1.0 apps in the stores read it directly, and it is the only way to
-- tell them to update.
set local lock_timeout = '5s';

-- Whether an app of [p_platform] at [p_installed_version] may go on: a pause
-- comes before an update, and a version that cannot be read is never too
-- old (the gate must not shut on what it does not understand). The web
-- sends no version.
create function public.soolgyul_get_app_gate(
  p_platform text,
  p_installed_version text default null
) returns jsonb
language plpgsql
stable
security definer
set search_path to ''
as $function$
declare
  gate public.app_gates%rowtype;
  installed text[] := regexp_match(
    btrim(coalesce(p_installed_version, '')), '^([0-9]{1,6})[.]([0-9]{1,6})[.]([0-9]{1,6})');
  minimum text[];
begin
  if p_platform is null or p_platform not in ('ios', 'android', 'web') then
    raise exception using errcode = '22023', message = 'app_platform_invalid';
  end if;
  select * into gate from public.app_gates where platform = p_platform;
  if not found then
    return jsonb_build_object('state', 'open', 'notice', null);
  end if;
  if nullif(btrim(gate.maintenance_message), '') is not null then
    return jsonb_build_object('state', 'maintenance', 'notice', btrim(gate.maintenance_message));
  end if;
  minimum := regexp_match(gate.minimum_version, '^([0-9]+)[.]([0-9]+)[.]([0-9]+)$');
  if installed is not null
     and installed::int[] < minimum::int[] then
    return jsonb_build_object('state', 'update_required', 'notice', null);
  end if;
  return jsonb_build_object('state', 'open', 'notice', null);
end;
$function$;

revoke all on function public.soolgyul_get_app_gate(text, text) from public;
grant execute on function public.soolgyul_get_app_gate(text, text) to anon, authenticated, service_role;

-- The address of a post's photo, relative to the server; null for a photo
-- shipped inside the app, which is named by its asset path instead.
create function public.soolgyul_post_photo_url(p_bucket text, p_path text)
returns text
language sql
immutable
set search_path to ''
as $function$
  select case when p_bucket = 'flutter-assets' then null
    else '/storage/v1/object/public/' || p_bucket || '/' || p_path end
$function$;

revoke all on function public.soolgyul_post_photo_url(text, text) from public, anon, authenticated;

-- The published posts, newest first, each with its photos in the order
-- they are swiped and the 주종 it is about.
create function public.soolgyul_get_published_posts()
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
            then media.storage_object_path end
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

revoke all on function public.soolgyul_get_published_posts() from public;
grant execute on function public.soolgyul_get_published_posts() to anon, authenticated, service_role;

drop policy editorial_articles_anon_select on public.editorial_articles;
drop policy editorial_article_media_anon_select on public.editorial_article_media_assets;
drop policy editorial_article_interests_anon_select on public.editorial_article_interests;
revoke all on table public.editorial_articles from anon;
revoke all on table public.editorial_article_media_assets from anon;
revoke all on table public.editorial_article_interests from anon;
