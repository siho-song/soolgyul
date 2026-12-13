-- 베르무트와 키나토 열 병이 주정강화 와인으로 분류돼 있었다. 베르무트는 EU 251/2014에서 가향 와인의
-- 한 판매 명칭이고, 바롤로 키나토는 바롤로 원산지 규정 7조가 "바롤로를 바탕으로 만든 가향 와인
-- (vini aromatizzati)"이라고 정한다. 이름에 Vermouth·Vermut가 든 다섯 병은 베르무트로,
-- Chinato가 든 다섯 병은 가향 와인으로 옮긴다. 와인 줄과 그 빈티지 줄을 같이 옮긴다.
-- 코키 아메리카노 로사와 릴레 블랑도 가향 와인으로 보이지만 근거 페이지를 열지 못해 그대로 둔다.
set local lock_timeout = '5s';

with moved(name_en, kind) as (
  values
    ('Lustau Vermut Rojo', 'vermouth'),
    ('Rovero Vermouth di Torino Rosso', 'vermouth'),
    ('Salvano Vermouth di Torino', 'vermouth'),
    ('Scarpa Vermouth Bianco', 'vermouth'),
    ('Scarpa Vermouth di Torino Rosso', 'vermouth'),
    ('Bartolo Mascarello Chinato', 'flavored_wine'),
    ('Cappellano Barolo Chinato', 'flavored_wine'),
    ('Cocchi Barolo Chinato', 'flavored_wine'),
    ('Ferrero F.lli Barolo Chinato', 'flavored_wine'),
    ('Margherita Otto Chinato', 'flavored_wine')
),
wines as (
  select i.id, moved.kind
  from public.alcohol_items i
  join public.alcohol_categories c on c.id = i.alcohol_category_id and c.category_key = 'wine'
  join moved on moved.name_en = i.name_en
  where i.style_key = 'fortified_wine' and i.wine_item_id is null
)
update public.alcohol_items i
set style_key = wines.kind
from wines
where (i.id = wines.id or i.wine_item_id = wines.id) and i.style_key = 'fortified_wine';
