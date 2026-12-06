-- The label camera also finds a bottle by how it looks. The phone turns the
-- bottle's photo into 768 numbers with a picture model, and the catalog
-- photos whose numbers lie nearest are put to the model's check beside the
-- label match's candidates: a label whose name the phone cannot read
-- (script, no letters, kanji) is still found. Here the catalog's side is
-- kept, a row per drink with a photo, written by the catalog tool that runs
-- the same picture model over the catalog's photos.
set local lock_timeout = '5s';

create extension if not exists vector with schema extensions;

create table public.catalog_photo_vectors (
  alcohol_item_id uuid primary key references public.alcohol_items(id) on delete cascade,
  -- The photo the numbers were made from: another path on the drink since
  -- then says they are of an older photo.
  media_path text not null check (btrim(media_path) <> ''),
  -- The picture model that made them; numbers of two models do not compare.
  model_key text not null check (btrim(model_key) <> ''),
  -- Unit length, two bytes a number. No index: every row is compared in one
  -- pass (tens of milliseconds for the whole catalog), and an approximate
  -- index left out right drinks when measured.
  photo_vector extensions.halfvec(768) not null,
  created_at timestamptz not null default now()
);

comment on table public.catalog_photo_vectors is
  'A drink''s catalog photo as the picture model reads it, for finding the drinks that look like a bottle''s photo.';

alter table public.catalog_photo_vectors enable row level security;
revoke all on table public.catalog_photo_vectors from public, anon, authenticated;
grant all on table public.catalog_photo_vectors to service_role;

-- The published drinks whose catalog photo looks most like the photo read
-- as [p_photo] by the picture model [p_model_key], nearest first, as the
-- contract's Drinks.
create function public.soolgyul_find_alike_photo_drinks(
  p_model_key text,
  p_photo extensions.halfvec,
  p_limit integer
)
 returns jsonb
 language sql
 stable
 security definer
 set search_path to ''
as $function$
  select coalesce(jsonb_agg(alike.drink order by alike.distance), '[]'::jsonb)
  from (
    select nearest.distance, public.soolgyul_drink_view(nearest.alcohol_item_id) as drink
    from (
      select vec.alcohol_item_id,
             vec.photo_vector operator(extensions.<#>) p_photo as distance
      from public.catalog_photo_vectors vec
      where vec.model_key = p_model_key
      order by distance
      limit least(greatest(coalesce(p_limit, 20), 1), 50)
    ) nearest
  ) alike
  where alike.drink is not null
$function$;

revoke all on function public.soolgyul_find_alike_photo_drinks(text, extensions.halfvec, integer) from public, anon, authenticated;
grant execute on function public.soolgyul_find_alike_photo_drinks(text, extensions.halfvec, integer) to service_role;
