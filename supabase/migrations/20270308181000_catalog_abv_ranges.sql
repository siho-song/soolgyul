-- Preserve a stated interval without manufacturing a point value. A legacy
-- number can stay visible during review without influencing fit statistics.
-- Other conflicts apply to one field on the actual bottle or vintage.
alter table public.alcohol_items
  add column abv_min_percent numeric,
  add column abv_max_percent numeric,
  add column abv_needs_review boolean not null default false,
  add column fit_review_fields text[] not null default '{}',
  add constraint alcohol_items_fit_review_fields_check check (
    (cardinality(fit_review_fields) = 0 or array_ndims(fit_review_fields) = 1)
    and public.soolgyul_catalog_text_array_is_valid(fit_review_fields, 64)
    and fit_review_fields <@ array[
      'style_key', 'country_code', 'region_key', 'producer_key',
      'production_process_keys', 'aroma_tags', 'palate_tags', 'finish_tags',
      'sweetness', 'acidity', 'bitterness', 'astringency', 'body',
      'carbonation', 'aroma_intensity', 'finish_length', 'finish_character',
      'grape_variety_keys', 'grape_shares', 'age_statement_or_nas',
      'cask_details', 'cask_finishing', 'peat_details', 'rice_varieties',
      'rice_polishing_percent', 'ingredient_keys', 'pasteurisation',
      'distillation_pressure', 'undiluted', 'nigori'
    ]::text[]
  ),
  add constraint alcohol_items_abv_range_check check (
    (abv_min_percent is null and abv_max_percent is null)
    or (
      abv_percent is null
      and abv_min_percent is not null and abv_max_percent is not null
      and 0 <= abv_min_percent and abv_min_percent < abv_max_percent
      and abv_max_percent <= 100
    )
  ),
  add constraint alcohol_items_abv_review_check check (
    not abv_needs_review or abv_percent is not null or abv_min_percent is not null
  );

create or replace function public.soolgyul_kind_spreads_bottles(
  job_secret text,
  after_id uuid default null,
  page_size integer default 2000
)
returns jsonb
language plpgsql stable security definer
set search_path to ''
as $$
begin
  perform public.soolgyul_require_kind_spreads_job(job_secret);
  if page_size is null or page_size < 1 or page_size > 5000 then
    raise exception using errcode = '22023', message = 'page_size_invalid';
  end if;
  return coalesce((
    select jsonb_agg(to_jsonb(page) order by page.id)
    from (
      select
        item.id, item.style_key, category.category_key,
        item.abv_percent, item.abv_min_percent, item.abv_max_percent, item.abv_needs_review,
        item.name_ko, item.region_key, item.rice_polishing_percent,
        item.grape_variety_keys as grapes, item.grape_shares, item.fit_review_fields,
        item.production_process_keys as processes,
        item.ingredient_keys as ingredients,
        profile.sweetness, profile.acidity, profile.bitterness,
        profile.astringency, profile.body, profile.carbonation,
        profile.finish_length, profile.finish_character,
        profile.aroma_intensity, profile.aroma_tags, profile.level_sources
      from public.alcohol_items item
      join public.alcohol_categories category
        on category.id = item.alcohol_category_id
      left join public.alcohol_tasting_profiles profile
        on profile.alcohol_item_id = item.id
      where item.publish_status = 'published'
        and (after_id is null or item.id > after_id)
      order by item.id
      limit page_size
    ) page
  ), '[]'::jsonb);
end;
$$;
