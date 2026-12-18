-- 공개 범위: a record is shown to the member's friends unless the member
-- chooses 나만 보기 for it. New records start shown, and every record kept so
-- far is shown too, as the owner decided.
set local lock_timeout = '5s';

alter table public.drink_records alter column is_public set default true;

update public.drink_records set is_public = true where not is_public;

comment on column public.drink_records.is_public is
  'Shown to the member''s friends: the bottle, the one-line note and whether they would drink it again. New records start shown; the member may choose 나만 보기 after each save.';
