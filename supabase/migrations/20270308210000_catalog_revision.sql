-- A reviewed change must expire even when a different writer omits updated_at.
create function public.soolgyul_bump_catalog_revision()
returns trigger language plpgsql set search_path = '' as $$
begin
  new.updated_at := greatest(clock_timestamp(), old.updated_at + interval '1 microsecond');
  return new;
end
$$;
revoke all on function public.soolgyul_bump_catalog_revision() from public, anon, authenticated;

create trigger catalog_item_revision before update on public.alcohol_items
for each row execute function public.soolgyul_bump_catalog_revision();
create trigger catalog_profile_revision before update on public.alcohol_tasting_profiles
for each row execute function public.soolgyul_bump_catalog_revision();
