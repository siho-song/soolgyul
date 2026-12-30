-- Keep named components separate through validation and storage. A group is for lookup only.
create or replace function public.soolgyul_grape_key(raw_key text)
returns text language sql immutable strict parallel safe set search_path = ''
as $$
  select case when k = any(array['abouriou', 'agiorgitiko', 'aglianico', 'aidani', 'airen', 'aladasturi', 'albana', 'albarino', 'albarola', 'albillo', 'aleatico', 'aleksandrouli', 'alfrocheiro_preto', 'alicante_bouschet', 'aligote', 'altesse', 'alvarelhao', 'ancellotta', 'antao_vaz', 'aramon', 'arbanne', 'areni', 'arinto', 'arneis', 'assyrtiko', 'aubun', 'auxerrois', 'avesso', 'azal_blanco', 'azal_tinto', 'bacchus', 'baga', 'barbera', 'bellone_bianco', 'bianco_d_alessano', 'biancolella', 'bical', 'black_muscat', 'blauburger', 'blauer_wildbacher', 'blaufrankisch', 'boal', 'bobal', 'bombino_bianco', 'bonarda', 'borracal', 'bosco', 'bourboulenc', 'bouvier', 'bouysselet', 'bovale', 'brachetto', 'cabernet_franc', 'cabernet_sauvignon', 'caladoc', 'callet', 'campbell_early', 'canaiolo', 'canaiolo_bianco', 'carcajolu', 'carignan', 'carignan_blanc', 'carmenere', 'carricante', 'castelao', 'catarratto', 'cesanese', 'charbono', 'chardonnay', 'chasselas', 'chenin_blanc', 'chinuri', 'chungsu', 'ciliegiolo', 'cinsault', 'clairette', 'cococciola', 'coda_di_volpe', 'codega_do_larinho', 'colombard', 'colorino', 'concord', 'cortese', 'corvina', 'corvinone', 'counoise', 'courbu', 'croatina', 'debina', 'dolcetto', 'donzelinho_branco', 'dornfelder', 'encruzado', 'erbaluce', 'espadeiro', 'falanghina', 'fer_servadou', 'fernao_pires', 'feteasca_alba', 'feteasca_neagra', 'feteasca_regala', 'fiano', 'floreal', 'foglia_tonda', 'folgasao', 'folle_blanche', 'fortana', 'frappato', 'freisa', 'friulano', 'frontenac', 'frontenac_blanc', 'frontenac_gris', 'fruhburgunder', 'fruhroter_veltliner', 'fumin', 'furmint', 'gaglioppo', 'gamay', 'garganega', 'garnatxa_peluda', 'gewurztraminer', 'glera', 'godello', 'goruli_mtsvane', 'graciano', 'grechetto_bianco', 'greco_bianco', 'grenache', 'grenache_blanc', 'grenache_gris', 'grignolino', 'grillo', 'gringet', 'grolleau', 'grolleau_gris', 'grolleau_noir', 'gros_manseng', 'gruner_veltliner', 'harslevelu', 'hondarrabi_beltza', 'hondarrabi_zuri', 'humagne_blanche', 'huxelrebe', 'incrocio_manzoni', 'inzolia', 'jacquere', 'kadarka', 'kerner', 'khikhvi', 'kisi', 'klarnica', 'koshu', 'kotsifali', 'koverszolo', 'krakhuna', 'kydonitsa', 'lacrima', 'lagrein', 'lambrusco', 'lambrusco_di_sorbara', 'lambrusco_grasparossa', 'lambrusco_marani', 'lambrusco_salamino', 'len_de_l_el', 'limnio', 'listan_negro', 'listan_prieto', 'loureiro', 'macabeo', 'magliocco_canino', 'malagousia', 'malbec', 'malbo_gentile', 'malvasia', 'malvasia_bianca', 'malvasia_bianca_luga', 'malvasia_del_lazio', 'malvasia_di_candia', 'malvasia_di_candia_aromatica', 'malvasia_fina', 'malvasia_istriana', 'malvasia_nera', 'mammolo', 'manto_negro', 'manzoni_moscato', 'marechal_foch', 'marquette', 'marsanne', 'marselan', 'marzemino', 'maturana_blanca', 'maturana_tinta', 'mauzac', 'mavrotragano', 'melon_de_bourgogne', 'mencia', 'menu_pineau', 'merlot', 'merseguera', 'minutolo', 'molette', 'molinara', 'mondeuse_blanche', 'mondeuse_noire', 'monica', 'montepulciano', 'morava', 'moscato', 'moscato_bianco', 'moscato_giallo', 'moscato_rosa', 'moschofilero', 'mourvedre', 'mtsvane', 'mtsvane_kakhuri', 'mtsvivani_kakhuri', 'mujuretuli', 'muller_thurgau', 'muscadelle', 'muscardin', 'muscat_bailey_a', 'muscat_blanc', 'nascetta', 'nebbiolo', 'negrette', 'negroamaro', 'nerello_cappuccio', 'nerello_mascalese', 'nero_d_avola', 'nero_di_troia', 'neuburger', 'niagara', 'nocera', 'nosiola', 'ojaleshi', 'orange_muscat', 'ortega', 'ortrugo', 'oseleta', 'otskhanuri_sapere', 'padeiro', 'palomino', 'pardina', 'parellada', 'passerina', 'pecorino', 'pedro_ximenez', 'pelaverga_piccolo', 'perricone', 'petit_courbu', 'petit_manseng', 'petit_meslier', 'petit_rouge', 'petit_verdot', 'petite_arvine', 'petite_pearl', 'petite_sirah', 'picolit', 'picpoul', 'piedirosso', 'pignoletto', 'pignolo', 'pineau_d_aunis', 'pinella', 'pinot_blanc', 'pinot_grigio', 'pinot_meunier', 'pinot_noir', 'pinotage', 'plavac_mali', 'portugieser', 'posip', 'poulsard', 'prieto_picudo', 'primitivo', 'rabigato', 'rabo_de_ovelha', 'raboso', 'radisson', 'refosco', 'refosco_dal_peduncolo', 'ribolla_gialla', 'rieslaner', 'riesling', 'riveyrenc_gris', 'rkatsiteli', 'roditis', 'romorantin', 'rondinella', 'rotgipfler', 'roussanne', 'ruby_cabernet', 'ruche', 'rufete', 'sabrevois', 'sagrantino', 'san_meo_ruh', 'sangiovese', 'saperavi', 'sargamuskotaly', 'sauvignon_blanc', 'sauvignon_gris', 'savagnin', 'savatiano', 'scheurebe', 'schiava', 'schioppettino', 'sciaccarellu', 'semillon', 'sercial', 'seyval_blanc', 'shavkapito', 'silvaner', 'siria', 'slarina', 'souvignier_gris', 'st_laurent', 'st_pepin', 'sumoll', 'susumaniello', 'symphony', 'syrah', 'tabiji', 'tannat', 'tavkveri', 'tempranillo', 'tempranillo_blanco', 'teroldego', 'terret_blanc', 'terret_noir', 'tibouren', 'timorasso', 'tinta_barroca', 'tinta_francisca', 'tinta_negra_mole', 'tintilia', 'tinto_cao', 'torbato', 'torrontes', 'touriga_franca', 'touriga_nacional', 'trebbiano', 'trebbiano_dabruzzo', 'trebbiano_spoletino', 'trebbiano_toscano', 'treixadura', 'trepat', 'trincadeira', 'trousseau', 'tsitska', 'tsolikouri', 'ugni_blanc', 'uva_rara', 'vaccarese', 'valdiguie', 'verdeca', 'verdejo', 'verdelho', 'verdello', 'verdicchio_bianco', 'verdiso', 'verduzzo_friulano', 'vermentino', 'vernaccia', 'vespaiolo', 'vidal', 'vigiriega', 'vinhao', 'viognier', 'viorica', 'viosinho', 'vitovska', 'welschriesling', 'xarel_lo', 'xinomavro', 'zelen', 'zeta', 'zibibbo', 'zinfandel', 'zweigelt']::text[]) then k
    else '{"alfrocheiro": "alfrocheiro_preto", "azal": "azal_blanco", "carinena": "carignan", "grechetto": "grechetto_bianco", "shiraz": "syrah", "tinta_negra": "tinta_negra_mole"}'::jsonb ->> k end
  from (select lower(btrim(raw_key)) as k) input
$$;

create or replace function public.soolgyul_grape_group(raw_key text)
returns text language sql immutable strict parallel safe set search_path = ''
as $$
  select '{"lambrusco_di_sorbara": "lambrusco", "lambrusco_grasparossa": "lambrusco", "lambrusco_marani": "lambrusco", "lambrusco_salamino": "lambrusco", "malvasia_bianca": "malvasia", "malvasia_bianca_luga": "malvasia", "malvasia_del_lazio": "malvasia", "malvasia_di_candia": "malvasia", "malvasia_di_candia_aromatica": "malvasia", "malvasia_fina": "malvasia", "moscato_bianco": "moscato", "muscat_blanc": "moscato", "orange_muscat": "moscato", "refosco_dal_peduncolo": "refosco", "sargamuskotaly": "moscato", "trebbiano_toscano": "trebbiano", "ugni_blanc": "trebbiano"}'::jsonb ->> lower(btrim(raw_key))
$$;
revoke all on function public.soolgyul_grape_group(text) from public, anon, authenticated;
grant execute on function public.soolgyul_grape_group(text) to service_role;

create or replace function public.soolgyul_blend_issue(grapes text[], shares jsonb)
returns text language plpgsql immutable set search_path = '' as $$
declare
  listed text[] := '{}'; seen text[] := '{}'; k text; canonical text;
  v jsonb; lo numeric := 0; hi numeric := 0; unknown_key boolean := false;
begin
  if grapes is null or array_ndims(grapes) > 1 or cardinality(grapes) > 64 then return 'invalid_grape_list'; end if;
  if array_position(grapes, null) is not null then return 'invalid_grape_list'; end if;
  if jsonb_typeof(shares) is distinct from 'object' then return 'invalid_shares'; end if;
  foreach k in array grapes loop
    canonical := public.soolgyul_grape_key(k);
    if canonical is null then unknown_key := true; canonical := k; end if;
    if canonical = any(listed) then return 'duplicate_grape'; end if;
    listed := array_append(listed,canonical);
  end loop;
  if exists (select from unnest(listed) as names(member)
             where public.soolgyul_grape_group(member) = any(listed)) then
    return 'overlapping_grape';
  end if;
  for k, v in select * from jsonb_each(shares) loop
    canonical := coalesce(public.soolgyul_grape_key(k),k);
    if not canonical = any(listed) then return 'unlisted_grape'; end if;
    if canonical = any(seen) then return 'duplicate_share'; end if;
    seen := array_append(seen,canonical);
    if jsonb_typeof(v) = 'number' then v := jsonb_build_array(v,v); end if;
    if not public.soolgyul_catalog_range_ok(v,100) then return 'invalid_share'; end if;
    lo := lo + (v->>0)::numeric;
    hi := hi + (v->>1)::numeric;
  end loop;
  if lo > 100.000000001 then return 'over_total'; end if;
  if lo >= 99.999999999 and not listed <@ seen then return 'no_room_for_grape'; end if;
  if hi < 99.999999999 and cardinality(seen)>0 and listed <@ seen then
    return case when unknown_key then 'unknown_grape_incomplete_total' else 'incomplete_total' end;
  end if;
  if unknown_key then return 'unknown_grape'; end if;
  return null;
end $$;
