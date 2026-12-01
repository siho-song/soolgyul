-- The label camera asks the label-find function, which searches the catalog,
-- weighs and decides on the server; the app no longer calls the label line
-- and word searches, so they are closed to it and open to the function's
-- service role only. The batch name search nothing calls any more goes.
set local lock_timeout = '5s';

revoke all on function public.soolgyul_find_label_line_drinks(text[]) from anon, authenticated;
revoke all on function public.soolgyul_find_label_word_drinks(text[], uuid[], integer) from anon, authenticated;

drop function public.soolgyul_search_alcohol_catalog_batch(text[], integer);
