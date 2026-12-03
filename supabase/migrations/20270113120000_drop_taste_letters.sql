-- The app no longer has 나의 취향 조각, and the card functions no longer
-- compute it, so nothing writes or reads these: the service's save function
-- and the two tables go, and the rows the tables held with them. No other
-- function, policy, trigger or view reads them, and no table points at them.
set local lock_timeout = '5s';

drop function if exists public.soolgyul_save_taste_letters(uuid, jsonb, jsonb, uuid[]);

drop table if exists public.taste_letter_changes;
drop table if exists public.taste_letters;
