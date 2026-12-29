-- An old kind estimate may keep a detail gauge visible, but the actual
-- bottle column must be empty for collection, analysis and training.
set local lock_timeout = '5s';

alter table public.alcohol_tasting_profiles
  add column display_level_estimates jsonb not null default '{}',
  drop constraint alcohol_tasting_profiles_direct_content_check,
  add constraint alcohol_tasting_profiles_direct_content_check check (
    num_nonnulls(sweetness, acidity, bitterness, astringency, body, carbonation,
      aroma_intensity, finish_length, finish_character) > 0
    or cardinality(aroma_tags || palate_tags || finish_tags) > 0
    or display_level_estimates <> '{}'::jsonb
  );

-- Keep each profile's identity, tags and bottle readings. The existing domain
-- checks the score, and the level_sources constraint checks the axis names.
-- An orphan origin has no value to display and must be investigated first.
do $$
begin
  if exists (
    select 1 from public.alcohol_tasting_profiles p
    cross join lateral jsonb_each(p.level_sources) s(axis, grade)
    where s.grade = '4'::jsonb and (to_jsonb(p)->>s.axis) is null
  ) then raise exception 'estimated_level_missing_value'; end if;
end $$;

with legacy as (
  select p.id, array_agg(s.axis) as axes,
         jsonb_object_agg(s.axis, to_jsonb(p)->s.axis) as estimates
  from public.alcohol_tasting_profiles p
  cross join lateral jsonb_each(p.level_sources) s(axis, grade)
  where s.grade = '4'::jsonb
  group by p.id
)
update public.alcohol_tasting_profiles p
set updated_at = clock_timestamp(), display_level_estimates = legacy.estimates,
    level_sources = p.level_sources - legacy.axes,
    sweetness = case when not legacy.estimates ? 'sweetness' then p.sweetness end,
    acidity = case when not legacy.estimates ? 'acidity' then p.acidity end,
    bitterness = case when not legacy.estimates ? 'bitterness' then p.bitterness end,
    astringency = case when not legacy.estimates ? 'astringency' then p.astringency end,
    body = case when not legacy.estimates ? 'body' then p.body end,
    carbonation = case when not legacy.estimates ? 'carbonation' then p.carbonation end,
    aroma_intensity = case when not legacy.estimates ? 'aroma_intensity' then p.aroma_intensity end,
    finish_length = case when not legacy.estimates ? 'finish_length' then p.finish_length end,
    finish_character = case when not legacy.estimates ? 'finish_character' then p.finish_character end
from legacy where p.id = legacy.id;

-- Existing source validation checks the allowed axes and numeric grades.
-- A display fallback can only disappear, never be supplied with a write.
create function public.soolgyul_guard_catalog_levels()
returns trigger language plpgsql set search_path = '' as $$
declare
  before_row jsonb := case when tg_op='UPDATE' then to_jsonb(old) else '{}'::jsonb end;
  after_row jsonb := to_jsonb(new);
  axis text;
begin
  if new.display_level_estimates is distinct from coalesce(before_row->'display_level_estimates', '{}'::jsonb) then
    raise exception 'display_estimates_read_only' using errcode='23514';
  end if;
  if tg_op='UPDATE' and old.alcohol_item_id <> new.alcohol_item_id and old.display_level_estimates <> '{}'::jsonb then
    raise exception 'display_estimates_cannot_move' using errcode='23514';
  end if;
  foreach axis in array array['sweetness', 'acidity', 'bitterness', 'astringency', 'body', 'carbonation', 'aroma_intensity', 'finish_length', 'finish_character'] loop
    if tg_op='UPDATE' and before_row->axis is not distinct from after_row->axis
       and before_row->'level_sources'->axis is not distinct from new.level_sources->axis then
      continue;
    end if;
    if (after_row->>axis is not null) <> (new.level_sources ? axis) then
      raise exception 'level_source_mismatch: %', axis using errcode='23514';
    end if;
    if new.level_sources->axis = '4'::jsonb then
      raise exception 'kind_estimate_not_collectible: %', axis using errcode='23514';
    end if;
    if after_row->>axis is not null then
      new.display_level_estimates := new.display_level_estimates - axis;
    end if;
  end loop;
  return new;
end $$;
revoke all on function public.soolgyul_guard_catalog_levels() from public,anon,authenticated;
create trigger alcohol_tasting_profiles_fact_guard before insert or update
on public.alcohol_tasting_profiles for each row execute function public.soolgyul_guard_catalog_levels();
