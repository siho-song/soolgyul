-- How a producer makes every bottle of a drink (Krug ferments all its base
-- wines in old oak casks), as the same making keys a bottle states. A wine
-- producer is known in the trade by how it makes its wines, not by a taste of
-- its own: the taste comes from its place and grape, pushed one way by its
-- making. A bottle that states nothing of a kind of making takes its
-- producer's; one row per fact, each with the page that says it. A house
-- often makes its reds in oak and its whites in steel: a fact may hold for
-- one kind (style_key) only.
create table public.producer_making (
  id bigint generated always as identity primary key,
  producer_id uuid not null references public.producers(id) on delete restrict,
  category_key text not null,
  -- The kind of the drink it holds for (red_wine); null for every kind.
  style_key text check (style_key is null or btrim(style_key) <> ''),
  -- A making key of the drink's dictionary file (wooden_cask, american_oak).
  process_key text not null check (btrim(process_key) <> ''),
  source_url text not null check (source_url ~ '^https?://'),
  created_at timestamptz not null default now(),
  check (category_key in ('wine', 'whisky', 'sake', 'korean_traditional'))
);

comment on table public.producer_making is
  'How a producer makes every bottle of a drink, as making keys; a bottle that states nothing of that kind takes them.';

alter table public.producer_making enable row level security;
revoke all on table public.producer_making from public, anon, authenticated;
grant all on table public.producer_making to service_role;

create unique index producer_making_one_fact
  on public.producer_making (producer_id, category_key, coalesce(style_key, ''), process_key);
