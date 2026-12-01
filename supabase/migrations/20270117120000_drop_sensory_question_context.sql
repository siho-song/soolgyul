-- The app is given a drink's questionnaire by the questionnaires Edge
-- Function (contract getQuestionnaire), which places the drink by its
-- category and kind on the server. The product context the app read to make
-- that choice itself is no longer asked for.
set local lock_timeout = '5s';

drop function public.soolgyul_get_sensory_question_context(uuid);
