-- A reviewed cultivar name need not have a tasting profile. Only a separate
-- bottle-level confirmation permits showing the name as an ingredient.
create table catalog_data.grape_names (
  key text primary key check (key ~ '^[a-z][a-z0-9_]*$'),
  label text not null check (btrim(label) <> ''),
  spellings text[] not null check (cardinality(spellings)>0),
  search_forms text[] not null
);

create table catalog_data.grape_uses (
  item_id uuid references public.alcohol_items(id) on delete cascade,
  key text references catalog_data.grape_names(key),
  raw_key text not null,
  identity jsonb not null,
  primary key (item_id, key),
  unique (item_id, raw_key)
);

-- Recheck at read time as well. An edition, a held field or an identity
-- change invalidates the link even between dictionary refreshes.
create view catalog_data.visible_grapes as
select u.item_id, u.raw_key, n.key, n.label
from catalog_data.grape_uses u
join catalog_data.grape_names n on n.key=u.key and u.raw_key=any(n.spellings)
join public.alcohol_items i on i.id=u.item_id
join public.alcohol_categories c on c.id=i.alcohol_category_id
where c.category_key='wine' and i.publish_status='published' and i.published_at is not null
  and i.wine_item_id is null and i.vintage_year is null and i.producer_id is not null
  and not (i.fit_review_fields && array['grape_variety_keys','style_key','producer_key'])
  and u.raw_key=any(i.grape_variety_keys)
  and public.soolgyul_grape_key(u.raw_key) is null
  and public.soolgyul_grape_key(n.key) is null
  and u.identity=jsonb_build_array(i.producer_id,i.style_key,i.name_ko,i.name_en,i.grape_variety_keys);

revoke all on catalog_data.grape_names, catalog_data.grape_uses, catalog_data.visible_grapes
  from public, anon, authenticated, service_role;

-- The local review database owns the complete projection, including withdrawals.
-- Reject the whole replacement if any supplied link fails to resolve.
create function catalog_data.replace_grape_names(snapshot jsonb)
returns jsonb language plpgsql set search_path='' as $$
declare
  links integer;
begin
  if jsonb_typeof(snapshot->'names') is distinct from 'array'
     or jsonb_typeof(snapshot->'uses') is distinct from 'array'
     or jsonb_array_length(snapshot->'names')=0 then
    raise exception 'invalid grape name snapshot';
  end if;
  lock table catalog_data.grape_names, catalog_data.grape_uses in share row exclusive mode;
  delete from catalog_data.grape_uses;
  delete from catalog_data.grape_names;
  insert into catalog_data.grape_names(key,label,spellings,search_forms)
  select n.key, n.label, n.spellings, array(
    select distinct public.soolgyul_catalog_compact_text(word)
    from unnest(n.spellings || array[n.key,n.label]) word)
  from jsonb_to_recordset(snapshot->'names') n(key text,label text,spellings text[]);

  if exists (select 1 from catalog_data.grape_names n, unnest(n.search_forms) f
             group by f having count(*)>1 or f='')
     or exists (select 1 from catalog_data.grape_names n, unnest(n.spellings || n.key) k
                where k is null or k !~ '^[a-z][a-z0-9_]*$' or public.soolgyul_grape_key(k) is not null)
  then raise exception 'ambiguous grape name'; end if;

  insert into catalog_data.grape_uses(item_id,key,raw_key,identity)
  select * from jsonb_to_recordset(snapshot->'uses')
    u(item_id uuid,key text,raw_key text,identity jsonb);
  select count(*) into links from catalog_data.visible_grapes;
  if links <> jsonb_array_length(snapshot->'uses') then
    raise exception 'grape bottle identity or scope changed';
  end if;
  return jsonb_build_object('cultivars',jsonb_array_length(snapshot->'names'),'links',links);
end $$;
revoke all on function catalog_data.replace_grape_names(jsonb) from public, anon, authenticated, service_role;

-- A name can be resolved by the service even before a single bottle is verified.
create function public.soolgyul_grape_name(spelling text)
returns table(key text, label text) language sql stable security definer set search_path='' as $$
  select n.key,n.label from catalog_data.grape_names n
  where public.soolgyul_catalog_compact_text(spelling)=any(n.search_forms)
    and public.soolgyul_grape_key(n.key) is null
    and public.soolgyul_grape_key(spelling) is null
$$;
revoke all on function public.soolgyul_grape_name(text) from public, anon, authenticated;
grant execute on function public.soolgyul_grape_name(text) to service_role;

-- Computed field for the server's existing bottle read. No additional round trip.
create function public.soolgyul_grape_labels(bottle public.alcohol_items)
returns jsonb language sql stable security definer set search_path='' as $$
  select jsonb_object_agg(g.raw_key,g.label)
  from catalog_data.visible_grapes g where g.item_id=bottle.id
$$;
revoke all on function public.soolgyul_grape_labels(public.alcohol_items) from public, anon, authenticated;
grant execute on function public.soolgyul_grape_labels(public.alcohol_items) to service_role;

-- Preserve ordinary name search and chip filters. Only an exact grape query
-- can append confirmed bottles after direct name matches, ahead of guesses.
alter function public.soolgyul_search_catalog(text,integer,text) set schema catalog_data;
revoke all on function catalog_data.soolgyul_search_catalog(text,integer,text) from public, anon, authenticated, service_role;

create function public.soolgyul_search_catalog(p_query text,p_offset integer default 0,p_kind text default null)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare
  answer jsonb;
  ids uuid[];
  seen uuid[] := '{}';
  page_start integer := 0;
  start_at integer := greatest(0,least(coalesce(p_offset,0),1000));
begin
  if p_kind is null or p_kind='wine' then
    select array_agg(g.item_id order by g.item_id) into ids
    from public.soolgyul_grape_name(p_query) n join catalog_data.visible_grapes g on g.key=n.key;
  end if;
  if ids is null then
    return catalog_data.soolgyul_search_catalog(p_query,p_offset,p_kind);
  end if;

  -- Full pages of name matches keep their order. On a later page, omit
  -- confirmed bottles that already appeared under their own names.
  loop
    answer := catalog_data.soolgyul_search_catalog(p_query,page_start,p_kind);
    exit when (answer->>'guesses')::boolean;
    seen := seen || array(select (d->>'id')::uuid from jsonb_array_elements(answer->'drinks') d);
    exit when not (answer->>'has_more')::boolean or cardinality(seen)>start_at+20;
    page_start := page_start+20;
    exit when page_start>1000;
  end loop;
  ids := seen || array(select id from unnest(ids) id where not id=any(seen));
  return jsonb_build_object('drinks',(
    select coalesce(jsonb_agg(public.soolgyul_drink_view(t.id) order by t.place),'[]'::jsonb)
    from unnest(ids[start_at+1:start_at+20]) with ordinality t(id,place)),
    'note',null,'guesses',false,'has_more',start_at<=980 and cardinality(ids)>start_at+20);
end $$;
revoke all on function public.soolgyul_search_catalog(text,integer,text) from public;
grant execute on function public.soolgyul_search_catalog(text,integer,text) to anon, authenticated, service_role;
