-- 간바레 오또상 팩 is 간바레 오또상 (same sake, 14%) sold in a pack: one
-- product, as a size or package never makes another. The pack row's
-- references move to the bottle and the row goes; the 사케 3만원 미만 popular
-- list takes, at its end, 하쿠쯔루 준마이 다이긴죠, which a Korean
-- shop page (kihya) calls a steady seller.
set local lock_timeout = '5s';

create temporary table ganbare_move (dropped uuid, keep uuid) on commit drop;
insert into ganbare_move
select pack.id, bottle.id
from public.alcohol_items pack, public.alcohol_items bottle
where pack.id = '3f942347-20f5-573f-87d8-52a2d693d0ca'
  and bottle.id = 'f019ae5e-aa09-5797-9843-4a89f90570f1';

update public.drink_records x set alcohol_item_id = m.keep from ganbare_move m where x.alcohol_item_id = m.dropped;
update public.drink_discovery_events x set alcohol_item_id = m.keep from ganbare_move m where x.alcohol_item_id = m.dropped;
update public.label_reads x set alcohol_item_id = m.keep from ganbare_move m where x.alcohol_item_id = m.dropped;
update public.bottle_shares x set alcohol_item_id = m.keep from ganbare_move m where x.alcohol_item_id = m.dropped;
update public.user_saved_drinks x set alcohol_item_id = m.keep from ganbare_move m
  where x.alcohol_item_id = m.dropped
    and not exists (select 1 from public.user_saved_drinks k where k.user_id = x.user_id and k.alcohol_item_id = m.keep);
update public.user_fit_judgments f
  set drink_ids = (select array_agg(distinct coalesce(m.keep, d)) from unnest(f.drink_ids) d left join ganbare_move m on m.dropped = d)
  where f.drink_ids && (select array_agg(dropped) from ganbare_move);

insert into public.price_band_drinks (alcohol_item_id, band_key, sort_order)
select item.id, listed.band_key,
       (select max(d.sort_order) from public.price_band_drinks d
        join public.alcohol_items di on di.id = d.alcohol_item_id
        where di.alcohol_category_id = item.alcohol_category_id and d.band_key = listed.band_key) + 1
from public.price_band_drinks listed
join ganbare_move m on m.dropped = listed.alcohol_item_id
join public.alcohol_items item on item.id = 'd31332a1-6e4a-5972-ae3e-0ea1b5a17606' and item.publish_status = 'published'
on conflict (alcohol_item_id) do nothing;

delete from public.price_band_drinks x using ganbare_move m where x.alcohol_item_id = m.dropped;
delete from public.home_lineup_drinks x using ganbare_move m where x.alcohol_item_id = m.dropped;
delete from public.user_saved_drinks x using ganbare_move m where x.alcohol_item_id = m.dropped;
delete from public.catalog_search_signals x using ganbare_move m where x.alcohol_item_id = m.dropped;
delete from public.catalog_photo_vectors x using ganbare_move m where x.alcohol_item_id = m.dropped;
delete from public.catalog_media_assets x using ganbare_move m where x.alcohol_item_id = m.dropped;
delete from public.alcohol_tasting_profiles x using ganbare_move m where x.alcohol_item_id = m.dropped;
delete from public.alcohol_items x using ganbare_move m where x.id = m.dropped;
