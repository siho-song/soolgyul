-- A producer's house style (what its bottles tend to taste and smell like,
-- and what it is) moves out of the dictionary files into the database. The
-- files went with every function deploy and could not grow to every producer;
-- here a row is written like any catalog row and goes with the producer it
-- describes. One row per producer and drink: a store label can make wine and
-- whisky alike.
create table public.producer_styles (
  producer_id uuid not null references public.producers(id) on delete restrict,
  category_key text not null,
  -- The names a card says (a brewery is named by its brand: 카제노모리).
  name_ko text not null check (btrim(name_ko) <> ''),
  name_en text check (name_en is null or btrim(name_en) <> ''),
  -- What the dictionary row holds beyond its key and names: kind, country,
  -- region, summary, why, peat, bottler, house_casks, taste, aroma_strength,
  -- aromas, aromas_how.
  style jsonb not null default '{}'::jsonb check (jsonb_typeof(style) = 'object'),
  -- When the producer was looked into: an empty style with a date says
  -- nothing could be found, an empty one without says nobody has looked.
  researched_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (producer_id, category_key),
  check (category_key in ('wine', 'whisky', 'sake', 'korean_traditional'))
);

comment on table public.producer_styles is
  'A producer''s house style per drink, read by the card and the fit check with the bottle.';

alter table public.producer_styles enable row level security;
revoke all on table public.producer_styles from public, anon, authenticated;
grant all on table public.producer_styles to service_role;

-- Of the producers of a drink that state a level on an axis, how many stand
-- high (4–5), low (1–2) and in all: whether a house style is one few share.
create view public.producer_style_spreads
with (security_invoker = true) as
select s.category_key,
       t.axis,
       count(*) filter (where t.step >= 4) as high,
       count(*) filter (where t.step <= 2) as low,
       count(*) as all_count
from public.producer_styles s
cross join lateral (
  select key as axis, value::int as step
  from jsonb_each(coalesce(s.style -> 'taste', '{}'::jsonb))
  where jsonb_typeof(value) = 'number'
  union all
  select 'aroma_intensity', (s.style ->> 'aroma_strength')::int
  where jsonb_typeof(s.style -> 'aroma_strength') = 'number'
) t
group by s.category_key, t.axis;

revoke all on table public.producer_style_spreads from public, anon, authenticated;
grant select on table public.producer_style_spreads to service_role;
