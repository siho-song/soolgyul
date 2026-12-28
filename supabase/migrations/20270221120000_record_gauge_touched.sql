-- Omission (old clients and existing records) is unknown, even at step 3.
alter table public.drink_record_answers
  add column touched jsonb
  check (touched is null or (
    question_key in ('sensory_palate_level', 'sensory_finish_level')
    and jsonb_typeof(touched) = 'object'
    and touched <> '{}'::jsonb
    and not jsonb_path_exists(touched, '$.* ? (@.type() != "boolean")')
  ));

-- Extend only the two answer inserts. Preserve the existing locks, guards,
-- grants and unrelated card writes. Abort on a missing or ambiguous match.
do $migration$
declare
  rpc regprocedure;
  definition text;
  column_anchor constant text := 'question_key,';
  value_anchor constant text := $key$answer_row->>'question_key',$key$;
begin
  foreach rpc in array array[
    'public.soolgyul_finalize_taste_card_generation(jsonb)'::regprocedure,
    'public.soolgyul_revise_taste_card(jsonb)'::regprocedure
  ] loop
    definition := pg_get_functiondef(rpc);
    if cardinality(string_to_array(definition, column_anchor)) <> 2
       or cardinality(string_to_array(definition, value_anchor)) <> 2
       or position('insert into public.drink_record_answers (' in definition) = 0 then
      raise exception 'Unexpected answer insert in %', rpc;
    end if;
    definition := replace(definition, column_anchor, 'question_key, touched,');
    execute replace(definition, value_anchor, $value$answer_row->>'question_key', answer_row->'touched',$value$);
  end loop;
end;
$migration$;
