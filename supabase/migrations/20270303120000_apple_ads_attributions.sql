-- Apple Ads: which Apple Ads campaign, if any, brought a member's iPhone
-- install. The app sends the token Apple's AdServices made on the phone once
-- the member is in; the apple-ads-attribution function asks Apple and keeps
-- the answer once per member, an install no ad brought as well (attributed
-- false), so the share of ad installs is known. Only Apple's ids of the
-- campaign, ad group, keyword and ad are kept, never the token. The function
-- writes with the service role; no client reads or writes the table. Gone
-- with the account.
set local lock_timeout = '5s';

create table public.apple_ads_attributions (
  user_id uuid not null references public.users (id) on delete cascade,
  attributed boolean not null,
  campaign_id bigint,
  ad_group_id bigint,
  keyword_id bigint,
  ad_id bigint,
  claim_type text check (length(claim_type) <= 40),
  conversion_type text check (length(conversion_type) <= 40),
  country_or_region text check (length(country_or_region) <= 8),
  supply_placement text check (length(supply_placement) <= 60),
  created_at timestamp with time zone not null default now(),
  constraint apple_ads_attributions_pkey primary key (user_id)
);

comment on table public.apple_ads_attributions is
  'Apple''s attribution answer for a member''s iPhone install, once per member; service-only.';

alter table public.apple_ads_attributions enable row level security;

revoke all on table public.apple_ads_attributions from public, anon, authenticated;
grant all on table public.apple_ads_attributions to service_role;
