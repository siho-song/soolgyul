-- Sake bottles name their rice variety (山田錦, 五百万石, 愛山 …) and how much of
-- each grain is left after polishing (精米歩合), and the shop pages we read
-- state both. Only Omachi had a key, and the polishing ratio had nowhere to go.
-- This adds the 27 varieties stated for two or more of our bottles as
-- ingredient terms under rice, and one column for the ratio.

-- An empty database (a fresh test run) has no sake category yet; the term check
-- would refuse rows for it, so it is off for this insert there, as in sweet_wine.
do $$
begin
  if not exists (
    select 1 from public.alcohol_categories where category_key = 'sake' and is_active
  ) then
    alter table public.catalog_taxonomy disable trigger catalog_taxonomy_assignment_validate;
  end if;
end $$;

insert into public.catalog_taxonomy (
  term_type, term_key, label_ko, label_en, synonyms, parent_term_key,
  applicable_sections, metadata, taxonomy_version, sort_order, is_active
)
values
  ('ingredient', 'rice_yamada_nishiki', '야마다니시키 쌀', 'Yamada Nishiki rice', array['Yamada Nishiki', 'Yamadanishiki', 'Yamadanisiki', '山田錦', '야마다니시키', '요카와야마다니시키']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Yamada Nishiki variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 60, true),
  ('ingredient', 'rice_gohyakumangoku', '고햐쿠만고쿠 쌀', 'Gohyakumangoku rice', array['Gohyakumangoku', '五百万石', '고하쿠만고쿠', '고햐쿠만고쿠', '고햐쿠망고쿠']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Gohyakumangoku variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 70, true),
  ('ingredient', 'rice_aiyama', '아이야마 쌀', 'Aiyama rice', array['Aiyama', '愛山', '아이야마']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Aiyama variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 80, true),
  ('ingredient', 'rice_miyama_nishiki', '미야마니시키 쌀', 'Miyama Nishiki rice', array['Miyama Nishiki', 'Miyamanishiki', '美山錦', '미야마니시키']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Miyama Nishiki variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 90, true),
  ('ingredient', 'rice_hida_homare', '히다호마레 쌀', 'Hida Homare rice', array['Hida Homare', 'Hidahomare', 'ひだほまれ', '히다호마레']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Hida Homare variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 100, true),
  ('ingredient', 'rice_sake_mirai', '사케미라이 쌀', 'Sake Mirai rice', array['Sake Mirai', 'Sakemirai', '酒未来', '사케미라이']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Sake Mirai variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 110, true),
  ('ingredient', 'rice_sake_komachi', '사케코마치 쌀', 'Sake Komachi rice', array['Sake Komachi', 'Sakekomachi', '秋田酒こまち', '사케코마치']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Sake Komachi variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 120, true),
  ('ingredient', 'rice_kame_no_o', '카메노오 쌀', 'Kame no O rice', array['Kame no O', 'Kamenoo', '亀の尾', '카메노오']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Kame no O variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 130, true),
  ('ingredient', 'rice_ginpu', '긴푸 쌀', 'Ginpu rice', array['Ginpu', '吟風', '긴푸']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Ginpu variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 140, true),
  ('ingredient', 'rice_gin_ginga', '긴긴가 쌀', 'Gin Ginga rice', array['Gin Ginga', 'Gin-ginga', '吟ぎんが', '긴긴가']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Gin Ginga variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 150, true),
  ('ingredient', 'rice_sankei_nishiki', '산케이니시키 쌀', 'Sankei Nishiki rice', array['Sankei Nishiki', 'Sankeinishiki', '山恵錦', '산케이니시키']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Sankei Nishiki variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 160, true),
  ('ingredient', 'rice_yamadabo', '야마다보 쌀', 'Yamadabo rice', array['Yamadabo', 'Yamadaho', '山田穂', '야마다보', '야마다호']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Yamadabo variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 170, true),
  ('ingredient', 'rice_dewa_no_sato', '데와노사토 쌀', 'Dewa no Sato rice', array['Dewa no Sato', '出羽の里', '데와노사토']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Dewa no Sato variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 180, true),
  ('ingredient', 'rice_gin_no_yume', '긴노유메 쌀', 'Gin no Yume rice', array['Gin no Yume', 'Ginnoyume', '吟の夢', '긴노유메']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Gin no Yume variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 190, true),
  ('ingredient', 'rice_hitogokochi', '히토고코치 쌀', 'Hitogokochi rice', array['Hitogokochi', 'ひとごこち', '히토고코치']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Hitogokochi variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 200, true),
  ('ingredient', 'rice_kinmon_nishiki', '킨몬니시키 쌀', 'Kinmon Nishiki rice', array['Kinmon Nishiki', 'Kinmonnishiki', '金紋錦', '킨몬니시키']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Kinmon Nishiki variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 210, true),
  ('ingredient', 'rice_koshihikari', '고시히카리 쌀', 'Koshihikari rice', array['Koshihikari', 'コシヒカリ', '고시히카리', '코시히카리']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Koshihikari variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 220, true),
  ('ingredient', 'rice_yuki_megami', '유키메가미 쌀', 'Yuki Megami rice', array['Yuki Megami', '雪女神', '유키메가미']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Yuki Megami variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 230, true),
  ('ingredient', 'rice_yume_no_kaori', '유메노카오리 쌀', 'Yume no Kaori rice', array['Yume no Kaori', '夢の香', '유메노카오리']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Yume no Kaori variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 240, true),
  ('ingredient', 'rice_fusanomai', '후사노마이 쌀', 'Fusanomai rice', array['Fusanomai', 'ふさの舞', '후사노마이']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Fusanomai variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 250, true),
  ('ingredient', 'rice_suisei', '스이세이 쌀', 'Suisei rice', array['Suisei', '彗星', '스이세이']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Suisei variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 260, true),
  ('ingredient', 'rice_hattan_nishiki', '핫탄니시키 쌀', 'Hattan Nishiki rice', array['Hattan Nishiki', 'Hattannishiki', '八反錦', '핫탄니시키']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Hattan Nishiki variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 270, true),
  ('ingredient', 'rice_watarifune', '와타리부네 쌀', 'Watarifune rice', array['Watarifune', '渡船', '와타리부네', '와타리부네 2호']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Watarifune variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 280, true),
  ('ingredient', 'rice_dewa_sansan', '데와산산 쌀', 'Dewa Sansan rice', array['Dewa Sansan', 'Dewasansan', '出羽燦々', '데와산산']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Dewa Sansan variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 290, true),
  ('ingredient', 'rice_saito_no_shizuku', '사이토노시즈쿠 쌀', 'Saito no Shizuku rice', array['Saito no Shizuku', '西都の雫', '사이토노시즈쿠']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Saito no Shizuku variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 300, true),
  ('ingredient', 'rice_takane_nishiki', '타카네니시키 쌀', 'Takane Nishiki rice', array['Takane Nishiki', 'Takanenishiki', 'Takanenisiki', 'たかね錦', '타카네니시키']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Takane Nishiki variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 310, true),
  ('ingredient', 'rice_hyakumangoku_no_shiro', '햐쿠만고쿠노시로 쌀', 'Hyakumangoku no Shiro rice', array['Hyakumangoku no Shiro', 'Hyakumangokunoshiro', '百万石乃白', '햐쿠만고쿠노시로']::text[], 'rice', array['ingredient']::text[], '{"applies_to_categories":["sake"],"definition":"Rice explicitly identified as the Hyakumangoku no Shiro variety.","ingredient_type_key":"grain"}'::jsonb, '2.0.0', 320, true)
on conflict (term_type, term_key) do nothing;

set constraints all immediate;
alter table public.catalog_taxonomy enable trigger catalog_taxonomy_assignment_validate;

alter table public.alcohol_items
  add column rice_polishing_percent numeric(4,1)
    check (rice_polishing_percent > 0 and rice_polishing_percent <= 100);

comment on column public.alcohol_items.rice_polishing_percent is
  'Sake: percent of each rice grain left after polishing (精米歩合), as the bottle or its seller states it.';
