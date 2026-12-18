-- 와인·사케의 셰리 캐스크 도움말이 무엇인지 말하지 않고 풍미부터 시작해서, 주종에 맞는 첫 문장을 붙인다.
-- 지금 문장이 그대로일 때만 바꾼다.
set local lock_timeout = '5s';

update public.dictionary_help as help
set body = v.new_body, updated_at = now()
from (values
  ('wine', 'maturation', 'ex_sherry_cask', '통 나무에 깊이 스며 있던 셰리의 진한 풍미가 숙성하는 동안 술로 옮겨 와서, 건포도 같은 말린 과일 향과 달큰한 깊이가 더해져요.', '셰리 와인을 담아 두었던 오크통에 와인을 넣어 숙성하는 방식이에요. 통 나무에 깊이 스며 있던 셰리의 진한 풍미가 숙성하는 동안 술로 옮겨 와서, 건포도 같은 말린 과일 향과 달큰한 깊이가 더해져요.'),
  ('sake', 'maturation', 'ex_sherry_cask', '통 나무에 깊이 스며 있던 셰리의 진한 풍미가 숙성하는 동안 술로 옮겨 와서, 건포도 같은 말린 과일 향과 달큰한 깊이가 더해져요.', '셰리 와인을 담아 두었던 오크통에 사케를 넣어 숙성하는 방식이에요. 통 나무에 깊이 스며 있던 셰리의 진한 풍미가 숙성하는 동안 술로 옮겨 와서, 건포도 같은 말린 과일 향과 달큰한 깊이가 더해져요.')
) as v(drink, term_type, term_key, old_body, new_body)
where help.drink = v.drink and help.term_type = v.term_type and help.term_key = v.term_key
  and help.body = v.old_body;
