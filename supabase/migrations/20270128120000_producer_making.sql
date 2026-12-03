-- What the trade reads a wine by and the catalog did not hold: how much of a
-- bottle a making holds for and how long (18 months in French oak, 30% new),
-- the grape shares of a blend, the serving temperature, the importer's
-- suggested price, and how a producer makes all its wines of a drink or of a
-- kind (La Rioja Alta ages its reds in American oak).
--
-- An amount is {"share": [low, high]} in percent, {"partial": true} when a
-- share is stated without a number, and/or {"months": [low, high]}; sources
-- give ranges ("18-24 months"), so a single value sets both ends.
--
-- producer_styles.making: {"all" | <kind>: {<making key>: <amount or {}>}}.
-- A bottle that states nothing of a kind of making (its cask, its oak) takes
-- its producer's for its kind. A making that holds for only some of a
-- producer's wines is not kept here; it goes on those bottles.
alter table public.producer_styles
  add column making jsonb not null default '{}'::jsonb
    check (jsonb_typeof(making) = 'object');

comment on column public.producer_styles.making is
  'How the producer makes all its wines of the drink ("all") or of one kind: {scope: {making key: amount}}.';

-- alcohol_items: making_amounts keys are among production_process_keys and
-- grape_shares keys among grape_variety_keys (checked by the catalog tools).
alter table public.alcohol_items
  add column making_amounts jsonb not null default '{}'::jsonb
    check (jsonb_typeof(making_amounts) = 'object'),
  add column grape_shares jsonb not null default '{}'::jsonb
    check (jsonb_typeof(grape_shares) = 'object'),
  add column serving_temp_low_c numeric check (serving_temp_low_c between -5 and 30),
  add column serving_temp_high_c numeric check (serving_temp_high_c between -5 and 30),
  add column suggested_price_won integer check (suggested_price_won > 0),
  add column suggested_price_year smallint check (suggested_price_year between 2000 and 2100),
  add constraint alcohol_items_serving_temp_range
    check ((serving_temp_low_c is null) = (serving_temp_high_c is null)
      and serving_temp_low_c <= serving_temp_high_c),
  add constraint alcohol_items_suggested_price_dated
    check ((suggested_price_won is null) = (suggested_price_year is null));

comment on column public.alcohol_items.making_amounts is
  'How much of the bottle a making key holds for and how long: {making key: {share, partial, months}}.';
comment on column public.alcohol_items.grape_shares is
  'Percent of each grape in the blend: {grape key: [low, high]}.';
comment on column public.alcohol_items.suggested_price_won is
  'The importer''s suggested retail price in won, as of suggested_price_year.';
