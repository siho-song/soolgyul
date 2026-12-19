-- 새 산지 로쏘 디 발텔리나를 누르면 뜨는 도움말. 생산 규정(disciplinare): 네비올로(키아벤나스카) 90% 이상,
-- 최소 6개월 숙성 뒤 출시. 발텔리나 수페리오레 규정은 24개월(나무통 12개월 이상).
set local lock_timeout = '5s';

insert into public.dictionary_help (drink, term_type, term_key, body)
values ('wine', 'region', 'it_rosso_di_valtellina', '롬바르디아 발텔리나 계곡의 DOC 레드 산지예요. 현지에서 키아벤나스카라 부르는 네비올로를 90% 이상 써서 빚고, 6개월 이상 숙성한 뒤 내놓아요. 같은 계곡의 발텔리나 수페리오레(24개월 이상 숙성)보다 일찍 마시는 와인이에요.')
on conflict (drink, term_type, term_key) do nothing;
