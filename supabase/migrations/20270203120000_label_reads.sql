-- A bottle the label camera did not find in the catalog. The function then
-- has the model read the label. When the model is sure which product it is
-- and it is one of the four kinds, a temporary drink is published at once
-- from what it read, so this member and every other one is judged and gets a
-- card on it; it still waits here for staff to check it and fill what the
-- label does not say. When the model is not sure, the photo, the lines the
-- phone read and the model's reading wait here for research ("준비 중").
-- No account is kept with a reading. Its photo is removed when staff settle
-- it, and after 90 days at the latest (account-retention-purge).
set local lock_timeout = '5s';

create table public.label_reads (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  -- temporary: a drink was made from the reading, or one made earlier was
  --   named again; matched: the catalog already had a drink of that exact
  --   name (the label search missed it); preparing: the reading named no
  --   drink surely; done, dismissed: settled by staff.
  state text not null
    check (state in ('temporary', 'matched', 'preparing', 'done', 'dismissed')),
  alcohol_item_id uuid references public.alcohol_items(id) on delete set null,
  -- What the phone read off the label, in its order.
  lines text[] not null default '{}'
    check (array_position(lines, null) is null),
  -- The model's answer as it gave it.
  reading jsonb not null check (jsonb_typeof(reading) = 'object'),
  photo_path text
    check (photo_path is null or photo_path ~ '^label-reads/[0-9a-f-]{36}\.jpg$'),
  settled_at timestamptz,
  check (state <> 'preparing' or alcohol_item_id is null),
  check ((settled_at is not null) = (state in ('done', 'dismissed')))
);

comment on table public.label_reads is
  'A bottle photo the label search did not find, read by the model: a temporary drink made from it, or a drink to research. No account; the photo is removed when settled or after 90 days.';

create index label_reads_item_idx on public.label_reads (alcohol_item_id)
  where alcohol_item_id is not null;
create index label_reads_open_idx on public.label_reads (created_at)
  where state in ('temporary', 'matched', 'preparing');

alter table public.label_reads enable row level security;
revoke all on table public.label_reads from public, anon, authenticated;
grant all on table public.label_reads to service_role;

-- A name as the catalog compares names: lower case, no spaces, marks or accents.
create function public.soolgyul_label_read_name(p_name text)
 returns text
 language sql
 immutable
 set search_path to ''
as $function$
  select nullif(public.soolgyul_catalog_compact_text(p_name), '')
$function$;

-- Keeps one reading of a bottle the label search did not find, and answers
-- the drink to show for it as the contract's Drink, or null.
-- [p_drink] is the drink the reading settles, or null when it settles none:
--   category_key, style_key, name, maker, abv, vintage, age, country_code,
--   region_key, grape_variety_keys, ingredient_keys, production_process_keys.
-- A drink of the same kind and name already published is answered as it is.
-- Otherwise a temporary drink is published: the maker is the producer of
-- exactly that name when there is one, a place not printed is the
-- producer's when all its drinks share one, and keys the catalog does not
-- hold are left out.
create function public.soolgyul_keep_label_read(
  p_lines text[],
  p_reading jsonb,
  p_photo_path text,
  p_drink jsonb
)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  v_category uuid;
  v_name text := btrim(coalesce(p_drink->>'name', ''));
  v_item uuid;
  v_state text;
  v_producer uuid;
  v_region text;
  v_style text;
  v_kind text := p_drink->>'category_key';
  v_ingredients text[];
  v_processes text[];
begin
  if p_drink is null or v_name = '' then
    insert into public.label_reads (state, lines, reading, photo_path)
      values ('preparing', coalesce(p_lines, '{}'), p_reading, p_photo_path);
    return null;
  end if;

  select category.id into v_category
  from public.alcohol_categories category
  where category.category_key = v_kind and category.is_active;
  if v_category is null then
    insert into public.label_reads (state, lines, reading, photo_path)
      values ('preparing', coalesce(p_lines, '{}'), p_reading, p_photo_path);
    return null;
  end if;

  -- The same drink again: one the catalog holds under the name, or a
  -- temporary one made from an earlier reading.
  select item.id into v_item
  from public.alcohol_items item
  where item.alcohol_category_id = v_category
    and item.publish_status = 'published'
    and public.soolgyul_label_read_name(v_name) in (
      public.soolgyul_label_read_name(item.name_ko),
      public.soolgyul_label_read_name(item.name_en)
    )
  order by item.created_at
  limit 1;
  if v_item is not null then
    v_state := case when exists (
      select 1 from public.label_reads r
      where r.alcohol_item_id = v_item and r.state = 'temporary'
    ) then 'temporary' else 'matched' end;
    insert into public.label_reads (state, alcohol_item_id, lines, reading, photo_path)
      values (v_state, v_item, coalesce(p_lines, '{}'), p_reading, p_photo_path);
    return public.soolgyul_drink_view(v_item);
  end if;

  -- The maker: one producer of exactly that name, else none.
  select min(producer.id::text)::uuid into v_producer
  from public.producers producer
  where public.soolgyul_label_read_name(p_drink->>'maker') in (
      public.soolgyul_label_read_name(producer.name_en),
      public.soolgyul_label_read_name(producer.name_ko),
      public.soolgyul_label_read_name(producer.name_native)
    )
    or public.soolgyul_label_read_name(p_drink->>'maker') = any (
      array(select public.soolgyul_label_read_name(other) from unnest(producer.other_names) other)
    )
  having count(*) = 1;

  select term.term_key into v_region
  from public.catalog_taxonomy term
  where term.term_type = 'region' and term.is_active
    and term.term_key = p_drink->>'region_key';
  if v_region is null and v_producer is not null then
    select min(item.region_key) into v_region
    from public.alcohol_items item
    where item.producer_id = v_producer and item.publish_status = 'published'
    having count(*) > 0 and count(distinct item.region_key) = 1
      and count(item.region_key) = count(*);
  end if;

  select term.term_key into v_style
  from public.catalog_taxonomy term
  where term.term_type = 'style' and term.is_active
    and term.term_key = p_drink->>'style_key';
  select coalesce(array_agg(key order by ord), '{}') into v_ingredients
  from jsonb_array_elements_text(coalesce(p_drink->'ingredient_keys', '[]')) with ordinality given(key, ord)
  where exists (
    select 1 from public.catalog_taxonomy term
    where term.term_type = 'ingredient' and term.is_active and term.term_key = given.key
  );
  select coalesce(array_agg(key order by ord), '{}') into v_processes
  from jsonb_array_elements_text(coalesce(p_drink->'production_process_keys', '[]')) with ordinality given(key, ord)
  where exists (
    select 1 from public.catalog_taxonomy term
    where term.term_type in ('process', 'maturation') and term.is_active and term.term_key = given.key
  );

  -- The catalog's rules on which making goes with which kind are checked
  -- here and not at commit, so a breach drops the making keys, not the drink.
  set constraints public.alcohol_items_assignment_validate immediate;
  begin
    v_item := public.soolgyul_insert_label_read_item(
      p_drink, v_name, v_category, v_style, v_region, v_producer, v_ingredients, v_processes);
  exception when check_violation then
    v_item := public.soolgyul_insert_label_read_item(
      p_drink, v_name, v_category, v_style, v_region, v_producer, '{}', '{}');
  end;

  insert into public.label_reads (state, alcohol_item_id, lines, reading, photo_path)
    values ('temporary', v_item, coalesce(p_lines, '{}'), p_reading, p_photo_path);
  return public.soolgyul_drink_view(v_item);
end
$function$;

-- The temporary drink's row, published. A wine's vintage is not its row's
-- (vintages are rows under it), so it stays in the reading only.
create function public.soolgyul_insert_label_read_item(
  p_drink jsonb,
  p_name text,
  p_category_id uuid,
  p_style text,
  p_region text,
  p_producer_id uuid,
  p_ingredients text[],
  p_processes text[]
)
 returns uuid
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  v_item uuid;
  abv numeric := nullif(p_drink->>'abv', '')::numeric;
  age numeric := nullif(p_drink->>'age', '')::numeric;
  vintage integer := nullif(p_drink->>'vintage', '')::integer;
  country text := p_drink->>'country_code';
begin
  insert into public.alcohol_items (
    name_ko, alcohol_category_id, country_code, abv_percent, style_key,
    publish_status, published_at, ingredient_keys, production_process_keys,
    vintage_year, age_statement_years, grape_variety_keys, producer_id, region_key
  ) values (
    p_name, p_category_id,
    case when country ~ '^[A-Z]{2}$' then country end,
    case when abv > 0 and abv <= 100 then abv end,
    p_style, 'published', now(), p_ingredients, p_processes,
    case when p_drink->>'category_key' <> 'wine' and vintage between 1000 and 2200 then vintage end,
    case when age > 0 then age end,
    coalesce(array(
      select key from jsonb_array_elements_text(coalesce(p_drink->'grape_variety_keys', '[]')) key
      where key ~ '^[a-z][a-z0-9_]*$'
    ), '{}'),
    p_producer_id, p_region
  ) returning id into v_item;
  return v_item;
end
$function$;

-- The readings whose photo is due to go: settled, or 90 days old.
create function public.soolgyul_due_label_read_photos()
 returns table (id uuid, photo_path text)
 language sql
 stable
 security definer
 set search_path to ''
as $function$
  select r.id, r.photo_path
  from public.label_reads r
  where r.photo_path is not null
    and (r.state in ('done', 'dismissed') or r.created_at < now() - interval '90 days')
$function$;

-- After its file is removed through Storage, the reading forgets the path.
create function public.soolgyul_forget_label_read_photo(p_id uuid)
 returns void
 language sql
 security definer
 set search_path to ''
as $function$
  update public.label_reads set photo_path = null where id = p_id
$function$;

revoke all on function public.soolgyul_label_read_name(text) from public, anon, authenticated;
revoke all on function public.soolgyul_keep_label_read(text[], jsonb, text, jsonb) from public, anon, authenticated;
revoke all on function public.soolgyul_insert_label_read_item(jsonb, text, uuid, text, text, uuid, text[], text[]) from public, anon, authenticated;
revoke all on function public.soolgyul_due_label_read_photos() from public, anon, authenticated;
revoke all on function public.soolgyul_forget_label_read_photo(uuid) from public, anon, authenticated;
grant execute on function public.soolgyul_keep_label_read(text[], jsonb, text, jsonb) to service_role;
grant execute on function public.soolgyul_due_label_read_photos() to service_role;
grant execute on function public.soolgyul_forget_label_read_photo(uuid) to service_role;
