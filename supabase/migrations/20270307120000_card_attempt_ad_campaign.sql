-- The ad campaign a web visitor came with (utm_campaign), kept on the card's
-- attempt so cards, and the claims of those cards, can be counted by ad.
-- Members' attempts leave it empty.
set local lock_timeout = '5s';

alter table public.taste_card_generation_attempts
  add column ad_campaign text
    check (ad_campaign is null or char_length(ad_campaign) between 1 and 100);
