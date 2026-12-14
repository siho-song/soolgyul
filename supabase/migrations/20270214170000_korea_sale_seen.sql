-- 국내에서 살 수 있는 병인지: 국내 판매처나 수입사, 식약처 수입 표시 기록에서 본 병만 true다.
-- false는 "국내에 없다"가 아니라 "아직 국내 판매를 확인하지 못했다"이다.
-- 가격 칸은 수입사 권장가만이 아니라 판매처에 올라온 가격(해외는 원화 환산)도 담게 되어 설명을 고친다.
set local lock_timeout = '5s';

alter table public.alcohol_items
  add column korea_sale_seen boolean not null default false;

comment on column public.alcohol_items.korea_sale_seen is
  'Seen on sale or imported in Korea (a Korean shop, importer or MFDS import label); false means not confirmed, not absent.';
comment on column public.alcohol_items.suggested_price_won is
  'A posted price in won as of suggested_price_year: importer or Korean shop price, or a foreign shop price at a rough rate; for price bands.';
