-- Keep referenced item IDs and PostgREST relationships intact. Derive the
-- collection relations from the same committed row, never a second writable copy.
create schema catalog_data;
revoke all on schema catalog_data from public, anon, authenticated, service_role;

create view catalog_data.products as
select i.id, i.publish_status, i.name_ko, i.name_en, i.other_names,
       c.category_key, i.style_key, i.producer_id, i.country_code, i.region_key,
       i.vintage_year as stated_year, i.updated_at
from public.alcohol_items i
join public.alcohol_categories c on c.id=i.alcohol_category_id
where i.publish_status <> 'vintage';

-- A stated year alone is not a release or proof that another product is its parent.
create view catalog_data.releases as
select v.id, v.wine_item_id as product_id, v.vintage_year, v.producer_id,
       v.style_key, v.name_ko, v.name_en, l.identity_pair, v.updated_at,
       coalesce(
         p.publish_status='published' and p.vintage_year is null and
         v.alcohol_category_id=p.alcohol_category_id and c.category_key='wine' and
         v.style_key=p.style_key and v.producer_id is not null and p.producer_id is not null and
         not ((v.fit_review_fields || p.fit_review_fields) && array['producer_key','style_key']) and
         (v.producer_id=p.producer_id or l.identity_pair=jsonb_build_array(
           jsonb_build_array(v.id,v.producer_id,v.style_key,v.vintage_year,v.name_ko,v.name_en),
           jsonb_build_array(p.id,p.producer_id,p.style_key,p.vintage_year,p.name_ko,p.name_en)
         )),false
       ) as comparable
from public.alcohol_items v
left join public.alcohol_items p on p.id=v.wine_item_id
left join public.alcohol_categories c on c.id=p.alcohol_category_id
left join public.wine_vintage_links l on l.vintage_id=v.id
where v.publish_status='vintage';

-- Keep missing proportions NULL. The source lists and unmatched share keys remain
-- recoverable even when the entire blend must be held out of calculations.
create view catalog_data.components as
select i.id as item_id, x.kind, x.position, x.source_key, x.term_key, x.amount,
       case when i.publish_status='staging' then 'staging'
            when x.kind='grape' then coalesce(b.issue,
              case when i.fit_review_fields && array['grape_variety_keys','grape_shares'] then 'review' end)
            when x.kind='ingredient' and 'ingredient_keys'=any(i.fit_review_fields) then 'review'
            when x.kind='process' and i.fit_review_fields && array['production_process_keys','cask_details',
              'peat_details','cask_finishing','distillation_pressure','pasteurisation','nigori','undiluted']
              then 'review' end as hold
from public.alcohol_items i
cross join lateral (
  select public.soolgyul_blend_issue(i.grape_variety_keys,i.grape_shares) as issue offset 0
) b
cross join lateral (
  select 'grape'::text as kind, g.n as position, g.k as source_key,
         public.soolgyul_grape_key(g.k) as term_key, i.grape_shares->g.k as amount
  from unnest(i.grape_variety_keys) with ordinality g(k,n)
  union all
  select 'grape',null,k,public.soolgyul_grape_key(k),v
  from jsonb_each(case when jsonb_typeof(i.grape_shares)='object' then i.grape_shares else '{}'::jsonb end) s(k,v)
  where not exists (select from unnest(i.grape_variety_keys) names(name) where name=s.k)
  union all
  select 'ingredient',n,k,k,null from unnest(i.ingredient_keys) with ordinality a(k,n)
  union all
  select 'process',n,k,k,i.making_amounts->k from unnest(i.production_process_keys) with ordinality a(k,n)
) x;

create view catalog_data.observed_levels as
select i.id as item_id, l.axis, l.level
from public.alcohol_items i
join public.alcohol_tasting_profiles t on t.alcohol_item_id=i.id
cross join lateral (values
 ('sweetness',t.sweetness), ('acidity',t.acidity), ('bitterness',t.bitterness),
 ('astringency',t.astringency), ('body',t.body), ('carbonation',t.carbonation),
 ('aroma_intensity',t.aroma_intensity), ('finish_length',t.finish_length),
 ('finish_character',t.finish_character)
) l(axis,level)
where i.publish_status <> 'staging' and t.level_sources->l.axis='1'::jsonb
  and l.level between 1 and 5 and not l.axis=any(i.fit_review_fields);

-- One immutable receipt per input and item. The source digest points to the
-- private local job. No source material or member links are copied to the DB.
create table catalog_data.receipts (
  batch text not null check (batch ~ '^[a-f0-9]{64}$'),
  item_id uuid not null,
  version_item timestamptz not null,
  version_profile timestamptz,
  stored jsonb not null check (jsonb_typeof(stored)='object' and stored <> '{}'::jsonb),
  applied_at timestamptz not null default clock_timestamp(),
  primary key(batch,item_id)
);
alter table catalog_data.receipts enable row level security;
revoke all on all tables in schema catalog_data from public, anon, authenticated, service_role;
