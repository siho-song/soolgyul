import pytest

from tools.catalog.discovery import read
from tools.catalog.domestic import (apply_review, assess, connect, detail_identity, duplicate_index, evidence_rows, excluded_market_refs,
                                    importer_year_review, label_strength,
                                    lookup_keys, reviewed_title, run, scope, scope_hold, token, vintage_title_match)
from tools.catalog.inventory import save
from tools.catalog.wine_scope import VintageIndex, importer_note, importer_process, importer_vintages


def test_process_is_scoped_to_the_matching_product_detail():
    start = ('<link rel="canonical" href="https://example.org/wine_view.html?Idx=45" />'
             '<div id="detail"><dt>생산자</dt><dd>A</dd><dt>국가/생산지역</dt><dd>NZ</dd>')
    end = '<div id="store"><dt>숙성</dt><dd>오크통</dd><div id="dictionary"><dt>양조</dt><dd>침용</dd>'
    making = '<dt>양조</dt><dd>스틸 &amp; <a>콘크리트</a></dd>'
    ageing = '<dt>숙성</dt><dd>병에서<br>3년</dd>'
    assert importer_process(start + end, 45) == {"process_status": "not_listed"}
    assert importer_process(start + making + ageing + end, 45) == {
        "process_status": "read", "making": "스틸 & 콘크리트", "ageing": "병에서 3년"}
    assert importer_process(start + ageing + end, 54) == {"process_status": "wrong_page"}
    assert importer_process(start + ageing, 45) == {"process_status": "invalid_detail"}
    assert importer_process(start + ageing * 2 + end, 45) == {"process_status": "invalid_field"}
    assert importer_process(start + ageing.replace("병에서", "1,000원 ") + end, 45) == {
        "process_status": "manual_review"}
    with pytest.raises(ValueError):
        importer_process(start + end, "45a")


def test_note_requires_same_item_response_and_independently_dated_heading():
    reply = "makernote_count = '1'; WineIdx:'45', Year:'2023';"
    note = ("goStoreViewDirect(12)<p class='makers-item-tit'>2023 빈티지 / 123원</p>"
            "<div class='makers-item-txt'>레몬 &amp; 자두</div>")
    body = reply + note
    assert importer_note(body, 45, 2023) == {"status": "read", "text": "레몬 & 자두"}
    assert importer_note(body, 44, 2023)["status"] == "unexpected"
    assert importer_note(body, 45, 2022)["status"] == "unexpected"
    assert importer_note(body + "WineIdx:'46', Year:'2023'", 45, 2023)["status"] == "unexpected"
    assert importer_note(reply + note.replace("2023", "2021"), 45, 2023)["status"] == "other_vintage"
    assert importer_note(reply + note * 2, 45, 2023)["status"] == "partial"
    assert importer_note(body.replace("goStoreViewDirect", "unknown"), 45, 2023)["status"] == "attribution_review"
    assert importer_note(reply.replace("'1'", "'0'"), 45, 2023)["status"] == "empty"
    assert importer_note(reply.replace("makernote", "tastingnote"), 45, 2023)["status"] == "unexpected"
    assert importer_note(body.replace("레몬 &amp; 자두", "<br />"), 45, 2023)["status"] == "no_text"


def test_note_body_years_require_context_even_when_the_requested_heading_matches():
    reply = "makernote_count = '1'; WineIdx:'45', Year:'2016';"
    note = ("goStoreViewDirect(12)<p class='makers-item-tit'>2016 빈티지</p>"
            "<div class='makers-item-txt'>2016년 수확. 2014년산 자두향과 2014년의 여운.</div>")
    assert importer_note(reply + note, 45, 2016)["other_years"] == [2014]
    assert "other_years" not in importer_note(reply + note.replace("2014", "2016"), 45, 2016)
    nv = reply.replace("2016", "") + note.replace("2016 빈티지", "NV 빈티지")
    assert importer_note(nv, 45, None)["other_years"] == [2014, 2016]


def test_unfiltered_importer_notes_need_an_explicit_single_non_vintage_heading():
    reply = "makernote_count = '1'; WineIdx:'45', Year:'';"
    note = ("goStoreViewDirect(12)<p class='makers-item-tit'>NV 빈티지</p>"
            "<div class='makers-item-txt'>자두</div>")
    assert importer_note(reply + note, 45, None) == {"status": "read", "text": "자두"}
    for title in ("2023", "", "2021 / NV"):
        assert importer_note(reply + note.replace("NV", title), 45, None)["status"] == "other_vintage"
    assert importer_note(reply + note, 45, 2023)["status"] == "unexpected"
    assert importer_note(reply + note + note, 45, None)["status"] == "multiple_notes"
    assert importer_note(reply.replace("'1'", "'7'") + note, 45, None)["status"] == "multiple_notes"
    assert importer_note(reply + note.replace("goStoreViewDirect", "unknown"), 45, None)["status"] == "attribution_review"


WINE = dict(ref="P-x", category="wine", name_en="Estate Red", producer_en="Estate",
            country="FR", vintage_year=2023)
TASK = dict(candidate_id="c", basis="identity", route="new_vintage", category="wine",
            catalog_ids=["p"], refs=["P-x"], parent_id="p", target_id=None, vintage_year=2023,
            previous_result="confirmed", identity_evidence="inputs#P-x")
MARKET = dict(ref="A-1", name_en="Estate Red", name_ko="에스테이트 레드 750ml 2023",
              category="wine", channel="market")


@pytest.mark.parametrize("code", ["(LOT:PL2022)", "(LET2023)", "[L-V1919F52]", "LM2017"])
def test_filing_code_is_not_a_vintage(code):
    filing = dict(category="wine", filing_type="과실주", name_ko="에스테이트 " + code)
    assert scope(filing) == (None, True)
    assert scope(dict(filing, vintage_year=2023)) == (None, True)
    assert scope(dict(filing, name_ko="에스테이트 2023빈티지 (LS205077)")) == (2023, False)
    assert scope(dict(filing, name_ko="에스테이트2022")) == (2022, False)


@pytest.mark.parametrize("body,expected", [
    ("정미율 50%\n알코올도수 : 15 도\n일본주도 : +5", 15),
    ("알콜도수 : 현품별도표기 (15.5도)", 15.5),
    ("용량 : : 435ml   에탄올함량 34%", 34),
    ("내용량 및 에탄올 함량 : ７００ ｍＬ, ４３％", 43),
    ("주도 : : 13.5%\n주도 : 13.5°", 13.5),
    ("용량 및 주도 : 1L, 16도", 16),
    ("용량및주정 : 720ml, 14도", 14),
    ("용량 : 300ml\n및 알코올도수 : 15.5도", 15.5),
    ("내용량 및 알코올 : 900mL\n현품별도표기 : 13%", 13),
    ("내용량 및 알코올 : 2L\n13.5%", 13.5),
    ("내용량 및 에탄올 : 750ml, 현품에 별도 표기 (12.8%)", 12.8),
    ("알콜도수 : 현품 별도표기-14%", 14),
    ("에탄올 함량 및 내용량 : 현품별도표기, 750mL (13%)", 13),
    ("내용량 및 알코올 : 750mL(625kcal), 별도표기 (14%)", 14),
    ("내용량 및 알코올 : 750mL (605KCAL)\n현품별도표기 12%", 12),
    ("알코올 및 내용량 : 현품표기참조(7%), 750ml (420 kcal)", 7),
    ("용량 및 알코올 : 750ml, 라벨참조(12.5%)", 12.5),
    ("내용량 및 알코올 : 750 mL, 현품 별도 표기 >>> 13%", 13),
])
def test_strength_on_import_label(body, expected):
    assert label_strength(body) == expected


@pytest.mark.parametrize("body", [
    None, "일본주도 : 4도\n정미율 55%\n보관 온도 : 10도",
    "제품명 : 배럴 (57.12%)\n내용량 및 알코올 : 현품 별도표시(750ml / 57.12%, 57.5%)",
    "알코올 및 내용량 : 현품별도표기, 700ML\n원재료명 : 정제수,위스키(46%)",
    "원재료명 : 720ML (알코올 도수 8%)", "주정 : 95%", "내용량 : 700ml\n(66%)",
    "용량 및 주도 : 720ml\n정미율 : 50%", "알코올 : 40%\n에탄올함량 : 42%",
    "용량 및 주도 : 720ml 15도\n1800ml 16도", "알콜도수 : 14%\n/ 15%",
    "알코올 : 14~15도", "알코올 : 14% 이상 15% 미만", "주도 : -5도", "주도 : +5",
    "알콜도수 : 1 5도", "알코올 : 0%", "에탄올 : 100%", "도수 : 15℃",
    "내용량 및 에탄올 : 750ml, 현품에 별도 표기 (12.8%~14%)",
    "내용량 및 에탄올 : 750ml (640kcal), 별도표기",
    "내용량 및 에탄올 : 750ml, 별도표기 (13%)\n알코올도수 : 14%",
    "알콜분 및 용량 : 현품별도표기(12%), 750ml,1.5L",
    "알콜도수 : 현품별도표기 (14%)\n750ml (15%)",
    "알콜분 및 용량 : 현품별도표기(12%), 750ml\n현품별도표기(12%), 1500ml",
])
def test_no_single_strength_in_ambiguous_or_unrelated_fields(body):
    assert label_strength(body) is None


@pytest.mark.parametrize("name,year,ambiguous", [
    ("에스테이트 레드 750ml 2023", 2023, False),
    ("레드 (2023) (14%) (L2330)", 2023, False),
    ("레드 2023/2024", None, True),
    ("레드 (20231204)", None, False),
    ("레드 [ L.11/2024 ]", None, True),
    ("레드 (L2023)", None, True),
    ("레드 (L6300)", None, False),
    ("레드 (03/21/2023)", None, True),
    ("[19빈,20빈] 레드 2017", None, True),
    ("[22&23빈티지] 레드 2021", None, True),
    ("[21 빈티지] 레드 2018", None, True),
    ("[일반 레드23빈티지입니다] 레드 2022", None, True),
    ("레드 18빈", None, False),
    ("레드 2018빈티지", 2018, False),
    ("레드 21병 2018", 2018, False),
])
def test_year_in_names_only(name, year, ambiguous):
    assert scope(dict(MARKET, name_ko=name, observed="20251218")) == (year, ambiguous)


def test_short_vintage_cannot_be_overridden_by_the_other_title_or_metadata():
    assert scope(dict(MARKET, name_ko="레드 18빈", vintage_year=2018)) == (None, True)
    listing = dict(MARKET, name_en="Estate Red 2023", name_ko="[22빈] 에스테이트 레드", vintage_year=2023)
    assert assess(WINE, listing, TASK, {})[0] == "review"
    assert not vintage_title_match(WINE, listing)
    assert scope(dict(listing, category="whisky", vintage_year=None)) == (None, False)


def test_scope_not_inferred_from_metadata_disagreement_or_import_date():
    assert assess(WINE, MARKET, TASK, {}) == ("same_scope", [])
    assert assess(WINE, dict(MARKET, name_ko=None, observed="20231204"), TASK, {})[0] == "parent_only"
    assert assess(WINE, dict(MARKET, name_ko="레드 2018"), TASK, {})[0] == "other_vintage"
    assert assess(WINE, dict(MARKET, name_en="Estate Red 2022"), TASK, {})[0] == "review"
    assert scope(dict(MARKET, channel="importer_named")) == (None, False)
    assert scope(dict(MARKET, channel="domestic_list", name_ko="레드", vintage_year=2023))[1]


@pytest.mark.parametrize("en,ko,expected", [
    ("Estate 020 Red", "에스테이트 020 레드 1.5L 2023", ["ko"]),
    ("2023 Estate 020 Red", "에스테이트 020 레드 2023", ["en", "ko"]),
    ("Estate 020 Red 2023", "에스테이트 020 레드", ["en"]),
    ("Estate 020 Red", "에스테이트 020 레드", []),
    ("Estate 020 Red 2023", "에스테이트 020 레드 2022", []),
    ("Estate 020 Red 2023", "에스테이트 레드 2023", []),
    ("Estate 020 Red 2023", "에스테이트 020 레드 기념판", []),
    ("Estate 020 Red 2023", None, []),
    ("Estate 020 Red 2023 2023", "에스테이트 020 레드", []),
    ("Estate 020 Red 2023", "에스테이트 020 2023 레드", []),
    ("Estate 020 Red 2023", "에스테이트 020 레드 375ml 375ml", []),
    ("Estate 020 Red 2023", "에스테이트 020 레드 1.5L 세트", []),
    ("Estate 020 Red L.11/2023", "에스테이트 020 레드", []),
])
def test_bilingual_title_preserves_numbers_and_requires_an_explicit_year(en, ko, expected):
    wine = dict(WINE, name_en="Estate 020 Red", name_ko="에스테이트 020 레드")
    listing = dict(MARKET, name_en=en, name_ko=ko, vintage_year=2023)
    assert vintage_title_match(wine, listing) == expected
    assert not vintage_title_match(wine, dict(listing, channel="importer_named"))
    assert not vintage_title_match(wine, dict(listing, issues=["ambiguous"]))


def test_title_match_does_not_erase_percent_sign():
    wine = dict(WINE, name_en="Estate 100% Red", name_ko="에스테이트 레드")
    assert not vintage_title_match(wine, dict(MARKET, name_en="Estate 100 Red 2023"))


def test_cross_border_offer_does_not_prove_domestic_sale(tmp_path):
    wine = dict(WINE, name_ko="에스테이트 레드")
    offer = dict(MARKET, ref="M-4", fields=["korea_sale_seen"])
    foreign = dict(offer, is_cross_border_shopping=True)
    assert vintage_title_match(wine, offer) == ["ko"]
    assert not vintage_title_match(wine, foreign)
    assert list(evidence_rows({"M-4": foreign}, [dict(foreign, ref="A-2")])) == []
    checks = tmp_path / "market_checks.jsonl"
    save(checks, [dict(ref="M-4", identity=detail_identity(offer), is_cross_border_shopping=True)])
    sources = {"M-4": offer}
    excluded = excluded_market_refs(tmp_path, sources)
    assert list(evidence_rows(sources, [MARKET], excluded)) == [MARKET]
    with pytest.raises(ValueError, match="offer changed"):
        excluded_market_refs(tmp_path, {"M-4": dict(offer, name_en="Other")})


def test_import_label_and_declaration_do_not_corroborate_each_other():
    listing = dict(WINE, ref="F-1", name_en="Estate Red 2023", observed="2025-05-01", fields=["korea_sale_seen"])
    sources = {"F-1": listing, "L-2": dict(listing, ref="L-2")}
    evidence = {r["ref"]: r for r in evidence_rows(sources, [])}
    assert evidence["F-1"]["channel"] == "import_declaration"
    assert scope(dict(evidence["F-1"], name_en="Estate Red", vintage_year=None)) == (None, False)
    names = {k: set(sources) for k in lookup_keys(listing)}
    task = dict(TASK, refs=["L-2"])
    result = connect(task, sources, evidence, names, {}, {})
    assert result["state"] == "source_only"
    assert {link["origin"] for link in result["links"]} == {"same_feed", "self"}


def test_archived_copy_of_importer_list_is_not_independent(tmp_path):
    original = dict(WINE, feed_id="catalog-1")
    copy = dict(MARKET, ref="S-archived", feed_id="catalog-1")
    other = dict(MARKET, feed_id="catalog-2")
    sources = {original["ref"]: original}
    evidence = {copy["ref"]: copy}
    names = {k: set(evidence) for k in lookup_keys(original)}
    row = connect(TASK, sources, evidence, names, {}, {})
    assert row["state"] == "source_only" and row["links"][0]["origin"] == "same_feed"
    evidence[other["ref"]] = other
    row = connect(TASK, sources, evidence, {k: set(evidence) for k in names}, {}, {})
    assert row["state"] == "independent"
    assert {x["ref"] for x in row["links"] if x["origin"] == "other"} == {"A-1"}
    source = tmp_path / "source"
    source.mkdir()
    save(source / "inputs.jsonl", [original])
    save(source / "discovery.jsonl", [TASK])
    save(tmp_path / "snapshot_1.jsonl",
         [["p", "wine", "published", None, None, None, "Estate Red", "FR", None, [], True, "Estate", None]])
    save(tmp_path / "inputs.jsonl", evidence.values())
    run(tmp_path, source, tmp_path)
    [pending] = read([tmp_path / "queue.jsonl"])
    assert pending["action"] == "independent" and pending["evidence"] == ["A-1"]


def test_short_vintage_names_select_exact_year_candidates_only():
    pytest.importorskip("rapidfuzz")
    titles = VintageIndex([(2021, "L-1", ["세냐 2021"]), (2021, "L-2", ["Sena"]),
                           (2022, "L-3", ["세냐 2022"]), (-1, "L-4", ["세냐"]),
                           (2021, "L-5", ["세니"]), (2021, "L-6", ["에"])])
    assert titles.find(2021, ["세냐", "Seña"]) == {"L-1", "L-2"}
    assert not titles.find(-1, ["세냐"])
    assert not titles.find(2021, ["에"])


def test_market_exclusion_survives_partial_recheck(tmp_path):
    before, now = tmp_path / "old", tmp_path / "now"
    before.mkdir()
    now.mkdir()
    offer = dict(MARKET, ref="M-4", fields=["korea_sale_seen"])
    check = dict(ref="M-4", identity=detail_identity(offer), is_cross_border_shopping=True)
    save(before / "market_checks.jsonl", [check, dict(check, ref="M-removed")])
    sources = {"M-4": offer}
    assert excluded_market_refs(now, sources, [before]) == {"M-4"}
    with pytest.raises(ValueError, match="offer changed"):
        excluded_market_refs(now, {"M-4": dict(offer, name_en="Other")}, [before])
    save(now / "market_checks.jsonl", [dict(check, is_cross_border_shopping=False)])
    assert excluded_market_refs(now, sources, [before]) == set()


def test_numeric_and_expression_qualifiers_survive():
    whisky = lambda s: token(s, "whisky")
    assert whisky("House 10 Year Old Cask Strength Batch 13") == whisky("House 10yo CS Batch 13")
    assert whisky("House 10yo CS Batch 13") != whisky("House 10yo CS Batch 10")
    assert whisky("House 1990 35-year-old Cask Strength") != whisky("House 35yo")
    sake = dict(name_en="Sake 23", category="sake")
    grade = dict(sake, name_en="Sake Junmaidaiginjo 23")
    assert set(lookup_keys(sake)) & set(lookup_keys(grade))
    assert "grade_or_release" in assess(sake, grade, dict(TASK, vintage_year=None), {})[1]
    assert not set(lookup_keys(sake)) & set(lookup_keys(dict(grade, name_en="Sake 23 Hayata")))


@pytest.mark.parametrize("patch,issue", [
    (dict(category="whisky"), "category"),
    (dict(country="US"), "country"),
    (dict(name_ko="에스테이트 2023 세트"), "packaging"),
    (dict(prior_ids=["other"]), "prior_link"),
    (dict(producer_en="Company"), "producer"),
    (dict(issues=["generic_name"]), "generic_name"),
])
def test_conflicting_domestic_rows_are_held(patch, issue):
    status, issues = assess(WINE, dict(MARKET, **patch), TASK, {})
    assert status == "review" and issue in issues


def test_numeric_release_cannot_disappear_in_translation():
    name = dict(name_en="House 5 Years Malt", name_ko="하우스 몰트", category="whisky")
    assert "release_numbers" in assess(name, dict(name, name_en=None), dict(TASK, vintage_year=None), {})[1]


def test_weak_catalog_duplicates_do_not_create_new_ids():
    candidate = dict(WINE, name_en="Estate Hill Red")
    entry = ["p", "wine", "published", None, None, None, "Estate Hill Vineyard Red", "FR", None, []]
    assert duplicate_index([entry], [candidate]) == {"P-x": {"p"}}
    assert not duplicate_index([entry], [dict(candidate, country="IT")])
    assert not duplicate_index([entry], [dict(candidate, name_en="Estate Hill Red 17")])


def test_stale_reviews_and_missing_evidence_cannot_enable_additions():
    row = dict(candidate_id="c", basis="b", state="independent", target_id=None, parent_id="p",
               vintage_year=2023, links=[dict(ref="A-1", scope="same_scope", channel="market")])
    ok = dict(input_ref="P-x", evidence_ref="A-1", result="confirmed", parent_id="p", vintage_year=2023)
    for patch in (dict(parent_id="other"), dict(vintage_year=2018), dict(evidence_ref="A-2"),
                  dict(input_ref="P-y")):
        with pytest.raises(ValueError):
            apply_review(row, TASK, {("c", "b"): dict(ok, **patch)})
    apply_review(row, dict(TASK, identity_evidence=None), {("c", "b"): ok})
    assert not row["addition_review"]
    apply_review(row, TASK, {("c", "b"): ok})
    assert row["addition_review"]
    apply_review(row, TASK, {("c", "stale"): ok})
    assert not row["addition_review"]


def test_reviewer_can_resolve_legal_entity_but_not_lot_year():
    link = dict(ref="L-1", scope="review", channel="import_label", issues=["producer"], evidence_year=2023)
    row = dict(candidate_id="c", basis="b", state="review", target_id=None, parent_id="p",
               vintage_year=2023, links=[link])
    decision = dict(input_ref="P-x", evidence_ref="L-1", result="confirmed", parent_id="p", vintage_year=2023)
    with pytest.raises(ValueError):
        apply_review(row, TASK, {("c", "b"): decision})
    decision["resolved_issues"] = ["producer"]
    apply_review(row, TASK, {("c", "b"): decision})
    assert row["addition_review"]
    for patch in (dict(evidence_year=None), dict(evidence_year=2019), dict(issues=["ambiguous_year"])):
        with pytest.raises(ValueError):
            apply_review(dict(row, links=[dict(link, **patch)]), TASK, {("c", "b"): decision})


def test_replay_previous_review_and_parent_scope(tmp_path):
    first, second, source = [tmp_path / f for f in ("a", "b", "d")]
    for directory in (first, second, source):
        directory.mkdir()
    save(tmp_path / "snapshot_1.jsonl",
         [["p", "wine", "published", None, None, None, "Estate Red", "FR", None, [], True, "Estate", None]])
    save(source / "inputs.jsonl", [WINE])
    save(source / "discovery.jsonl", [TASK])
    save(first / "inputs.jsonl", [MARKET])
    run(first, source, tmp_path)
    [row] = read([first / "domestic.jsonl"])
    assert row["state"] == "independent" and row["parent_seen"] and not row["addition_review"]
    decision = dict(input_ref="P-x", candidate_id="c", basis=row["basis"], result="confirmed",
                    field="korea_sale_seen", reason="release", evidence_ref="A-1", parent_id="p", vintage_year=2023)
    save(first / "out_1.jsonl", [decision])
    save(second / "inputs.jsonl", [MARKET])
    run(second, source, tmp_path, [first])
    [item] = read([second / "queue.jsonl"])
    assert item["action"] == "addition_review"
    save(second / "inputs.jsonl", [dict(MARKET, name_ko="에스테이트 레드")])
    run(second, source, tmp_path, [first])
    [changed] = read([second / "domestic.jsonl"])
    assert changed["state"] == "other_scope" and not changed["result"]
    assert not list(read([second / "queue.jsonl"]))
    with (tmp_path / "snapshot_1.jsonl").open("a") as stream:
        stream.write('["child","wine","vintage","p",2023,null,"Estate Red","FR",null,[],false,"Estate",null]\n')
    with pytest.raises(ValueError, match="Rebuild"):
        run(second, source, tmp_path, [first])
    save(tmp_path / "snapshot_1.jsonl",
         [["p", "wine", "published", None, None, None, "Estate Red", "FR", None, [], True, "Estate", None]])
    save(source / "discovery.jsonl", [TASK, TASK])
    with pytest.raises(ValueError, match="Duplicate"):
        run(second, source, tmp_path, [first])
    assert [changed] == list(read([second / "domestic.jsonl"]))


def test_import_label_alone_is_not_independent(tmp_path):
    source = tmp_path / "source"
    source.mkdir()
    label = dict(ref="L-1", category="sake", country="JP", producer_en="Brewery",
                 fields=["korea_sale_seen"], name_en="Brewery 23")
    save(source / "inputs.jsonl", [label])
    save(source / "discovery.jsonl", [dict(TASK, refs=["L-1"], parent_id=None, catalog_ids=[],
                                          category="sake", route="new_product", vintage_year=None)])
    save(tmp_path / "snapshot_1.jsonl",
         [["p", "wine", "published", None, None, None, "Estate Red", "FR", None, [], True, "Estate", None]])
    save(tmp_path / "inputs.jsonl", [])
    run(tmp_path, source, tmp_path)
    [item] = read([tmp_path / "domestic.jsonl"])
    assert item["state"] == "source_only" and item["links"][0]["origin"] == "self"
    assert not list(evidence_rows({"P-x": dict(WINE, fields=["korea_sale_seen"])}, []))
    with pytest.raises(ValueError):
        list(evidence_rows({"P-x": WINE}, [dict(MARKET, ref="P-x")]))


def test_automatic_title_review_still_requires_identity_and_independent_titles(tmp_path):
    source = tmp_path / "source"
    source.mkdir()
    save(tmp_path / "snapshot_1.jsonl",
         [["p", "wine", "published", None, None, None, "Estate Red", "FR", None, [], True, "Estate", None]])
    save(source / "inputs.jsonl", [dict(WINE, name_ko="에스테이트 레드")])
    save(source / "discovery.jsonl", [dict(TASK, previous_result=None, identity_evidence=None)])
    save(tmp_path / "inputs.jsonl", [MARKET])
    run(tmp_path, source, tmp_path)
    [row] = read([tmp_path / "domestic.jsonl"])
    decision = dict(input_ref="P-x", candidate_id="c", basis=row["basis"], result="confirmed",
                    field="korea_sale_seen", reason="release", evidence_ref="A-1",
                    parent_id="p", vintage_year=2023, method="vintage_title_match")
    save(tmp_path / "out_1.jsonl", [decision])
    run(tmp_path, source, tmp_path)
    [pending] = read([tmp_path / "queue.jsonl"])
    assert pending["action"] == "identity_review"
    save(source / "discovery.jsonl", [dict(TASK, previous_result="deferred", identity_evidence=None)])
    run(tmp_path, source, tmp_path)
    assert not list(read([tmp_path / "queue.jsonl"]))
    save(source / "discovery.jsonl", [TASK])
    run(tmp_path, source, tmp_path)
    [ready] = read([tmp_path / "queue.jsonl"])
    assert ready["action"] == "addition_review"
    save(tmp_path / "inputs.jsonl", [dict(MARKET, name_en=None)])
    run(tmp_path, source, tmp_path)
    [changed] = read([tmp_path / "domestic.jsonl"])
    assert not changed["result"]
    save(tmp_path / "out_1.jsonl", [dict(decision, basis=changed["basis"])])
    with pytest.raises(ValueError, match="automatic vintage"):
        run(tmp_path, source, tmp_path)


def test_new_title_reopens_hold_and_distinct_review_is_required(tmp_path):
    pytest.importorskip("rapidfuzz")
    job, source = tmp_path / "dom", tmp_path / "src"
    job.mkdir()
    source.mkdir()
    save(tmp_path / "snapshot_1.jsonl", [
        ["p", "wine", "published", None, None, None, "Estate Red", "FR", None,
         ["Domaine Hill Reserve"], True, "Estate", None]])
    save(source / "inputs.jsonl", [WINE])
    save(source / "discovery.jsonl", [TASK])
    undated = dict(MARKET, name_ko="에스테이트 레드")
    save(job / "inputs.jsonl", [undated])
    run(job, source, tmp_path, scope_holds="out_1.jsonl")
    [hold] = read([job / "out_1.jsonl"])
    assert hold["reason_key"] == "undated_listing" and hold["result"] == "deferred"
    assert not list(read([job / "queue.jsonl"]))
    with pytest.raises(ValueError, match="unused"):
        run(job, source, tmp_path, scope_holds="out_1.jsonl")
    listing = dict(MARKET, ref="M-2", name_en="Domaine Reserve Hill 2023", name_ko=None)
    save(job / "inputs.jsonl", [undated, listing])
    run(job, source, tmp_path)
    [candidate] = read([job / "queue.jsonl"])
    assert candidate["action"] == "vintage_review" and candidate["evidence"] == ["M-2"]
    [row] = read([job / "domestic.jsonl"])
    assert row["basis"] != hold["basis"] and not row["result"] and not scope_hold(row, TASK)
    review = dict(hold, basis=row["basis"], result="confirmed", method="vintage_review",
                  reason="reviewed full alias", evidence_ref="M-2", resolved_issues=row["links"][-1]["issues"])
    save(job / "out_2.jsonl", [review])
    run(job, source, tmp_path)
    [ready] = read([job / "queue.jsonl"])
    assert ready["action"] == "addition_review" and ready["vintage_year"] == 2023
    save(job / "inputs.jsonl", [undated, dict(listing, name_en="Domaine Reserve Hill 2022")])
    run(job, source, tmp_path)
    [row] = read([job / "domestic.jsonl"])
    assert row["result"] == "deferred" and not row["addition_review"]


@pytest.mark.parametrize("title,issues,allowed", [
    ("Hill 2023", ["name_conflict"], True),
    ("Hill 2023", ["prior_link"], False),
    ("Hill 2023", ["country"], False),
    ("Hill 2023", ["producer"], False),
    ("Hill 2022", ["name_conflict"], False),
    ("Hill Lot 2023", ["name_conflict"], False),
    ("Hill Magnum 2023", ["packaging"], True),
    ("Hill Magnum Gift Set 2023", ["packaging"], False),
    ("Hill Magnum 2023 세트", ["packaging"], False),
    ("Hill 2023 (Deluxe box)", ["packaging"], True),
    ("Hill 2023 (Deluxe box) + glass", ["packaging"], False),
])
def test_reviewed_alias_does_not_resolve_other_conflicts(title, issues, allowed):
    listing = dict(MARKET, name_en=title, name_ko=None)
    row = dict(state="other_scope", vintage_year=2023)
    link = dict(issues=issues, evidence_year=2023, origin="other", channel="market")
    check = dict(method="vintage_review", resolved_issues=issues)
    assert reviewed_title(row, check, link, listing) is allowed
    assert not reviewed_title(row, check, dict(link, origin="same_feed"), listing)
    assert not reviewed_title(row, dict(check, resolved_issues=[]), link, listing)


def test_product_review_does_not_confirm_a_vintage(tmp_path):
    pytest.importorskip("rapidfuzz")
    job, src = tmp_path / "dom", tmp_path / "src"
    job.mkdir()
    src.mkdir()
    wine = dict(WINE, ref="I-1")
    save(tmp_path / "snapshot_1.jsonl", [
        ["p", "wine", "published", None, None, None, "Other", "FR", None, [], False, "Other", None]])
    save(src / "inputs.jsonl", [wine])
    task = dict(TASK, previous_result="deferred", identity_evidence=None, catalog_ids=[], parent_id=None,
                product_identity="inputs.jsonl#I-1", refs=["I-1"], route="new_product")
    save(src / "discovery.jsonl", [task])
    save(job / "inputs.jsonl", [dict(wine, channel="importer_named", vintage_year=None)])
    run(job, src, tmp_path, wine_scope=True)
    [pending] = read([job / "queue.jsonl"])
    assert pending["action"] == "product_review" and pending["evidence"] == ["I-1"]
    [current] = read([job / "domestic.jsonl"])
    product = dict(result="confirmed", reason="named importer", evidence_ref="I-1", vintage_year=None)
    review = dict(candidate_id="c", basis=current["basis"], input_ref="I-1", vintage_year=2023,
                  field="korea_sale_seen", result="deferred", reason_key="missing_year", reason="no vintage",
                  next_evidence="dated label", product_review=product)
    save(job / "out_1.jsonl", [review])
    run(job, src, tmp_path)
    [queued] = read([job / "queue.jsonl"])
    assert queued["scope"] == "product" and queued["vintage_year"] is None
    [checked] = read([job / "domestic.jsonl"])
    assert checked["result"] == "deferred" and not checked["addition_review"]
    save(src / "discovery.jsonl", [dict(task, product_identity=None)])
    run(job, src, tmp_path)
    assert not list(read([job / "queue.jsonl"]))
    save(job / "out_1.jsonl", [dict(review, product_review=dict(product, vintage_year=2023))])
    with pytest.raises(ValueError, match="undated"):
        run(job, src, tmp_path)


def test_vintage_rows_exclude_ratings_selectors_blank_entries_and_duplicates():
    ratings = '<table class="ratings"><tr><th>2021</th><td>98</td></tr></table>'
    selector = '<option>2020년</option>'
    table = """<table class="vintage-price-table"><tbody>
        <tr><th>2017</th><td><p><strong>12,000 원</strong> (750ml)</p></td></tr>
        <tr><th>2017</th><td>20,000원</td></tr>
        <tr><th>2018</th><td>0원</td></tr>
        <tr><th>2019</th><td>문의</td></tr>
        <tr><th>NV</th><td>30,000원</td></tr></tbody></table>"""
    assert importer_vintages(ratings + selector) == []
    assert importer_vintages(ratings + selector + table) == [2017]
    assert importer_vintages(table + table) == []


def test_importer_year_reopens_domestic_scope_only(tmp_path):
    job, src = tmp_path / "dom", tmp_path / "src"
    job.mkdir()
    src.mkdir()
    wine = dict(WINE, ref="I-1", name_ko="에스테이트 레드")
    page = dict(ref="I-1", status="read", identity=detail_identity(wine),
                importer_named=True, listed_vintages=[2022, 2023])
    task = dict(TASK, refs=["I-1"])
    row = dict(task)
    for change in [dict(importer_named=False), dict(status="identity_conflict"),
                   dict(listed_vintages=[2022]), dict(identity="outdated")]:
        assert not importer_year_review(row, task, {"I-1": wine}, {"I-1": dict(page, **change)})
    assert not importer_year_review(row, dict(task, unavailable_refs=["I-1"]),
                                    {"I-1": wine}, {"I-1": page})
    save(tmp_path / "snapshot_1.jsonl", [
        ["p", "wine", "published", None, None, "에스테이트 레드", "Estate Red",
         "FR", 13, [], True, "Estate", None]])
    save(src / "inputs.jsonl", [wine])
    save(src / "discovery.jsonl", [task])
    save(job / "inputs.jsonl", [])
    run(job, src, tmp_path, scope_holds="out_1.jsonl")
    [prior] = read([job / "domestic.jsonl"])
    assert prior["result"] == "deferred"
    save(job / "vintage_rows.jsonl", [page])
    run(job, src, tmp_path)
    [result] = read([job / "domestic.jsonl"])
    assert result["result"] == "confirmed" and result["previous_basis"] == prior["basis"]
    assert not result["addition_review"] and not result["importer_review"]["registration_approved"]
    [pending] = read([job / "queue.jsonl"])
    assert pending["action"] == "identity_review"
    hold = dict(result["importer_review"], result="deferred", reason="wrong bottle",
                reason_key="photo_conflict", next_evidence="dated label")
    save(job / "out_2.jsonl", [hold])
    run(job, src, tmp_path)
    [held] = read([job / "domestic.jsonl"])
    assert held["result"] == "deferred" and not held.get("domestic_evidence")
    assert not list(read([job / "queue.jsonl"]))
    save(job / "vintage_rows.jsonl", [dict(page, listed_vintages=[2023])])
    run(job, src, tmp_path)
    [new] = read([job / "queue.jsonl"])
    assert new["basis"] != hold["basis"] and new["action"] == "identity_review"
    save(job / "registration.jsonl", [dict(hold, basis=new["basis"])])
    run(job, src, tmp_path)
    assert not list(read([job / "queue.jsonl"]))
    save(job / "vintage_rows.jsonl", [dict(page, listed_vintages=[])])
    run(job, src, tmp_path)
    assert list(read([job / "domestic.jsonl"])) == [prior]


def test_importer_followup_rechecks_detail_and_registration_status(tmp_path):
    pytest.importorskip("rapidfuzz")
    job, src = tmp_path / "dom", tmp_path / "src"
    job.mkdir()
    src.mkdir()
    wine = dict(WINE, ref="I-1", vintage_year=None)
    save(tmp_path / "snapshot_1.jsonl", [
        ["p", "wine", "published", None, None, None, "Other", "FR", None, [], False, "Other", None]])
    save(src / "inputs.jsonl", [wine])
    task = dict(TASK, route="new_product", parent_id=None, catalog_ids=[], vintage_year=None, refs=["I-1"])
    save(src / "discovery.jsonl", [task])
    save(job / "inputs.jsonl", [])
    save(job / "followup.jsonl", [dict(candidate_id="c")])
    detail = dict(ref="I-1", status="read", importer_named=True, identity=detail_identity(wine))
    save(job / "details.jsonl", [detail])
    run(job, src, tmp_path)
    [row] = read([job / "domestic.jsonl"])
    record = dict(candidate_id="c", basis=row["basis"], input_ref="I-1", evidence_ref="I-1",
                  field="korea_sale_seen", result="confirmed", reason="named importer", method="product_review")
    save(job / "out_1.jsonl", [record])
    run(job, src, tmp_path)
    [item] = read([job / "queue.jsonl"])
    assert item["action"] == "addition_review"
    save(job / "registration.jsonl", [dict(record, result="deferred", reason_key="existing_name",
                                           next_evidence="label", reason="another category")])
    run(job, src, tmp_path)
    assert not list(read([job / "queue.jsonl"]))
    [blocked] = read([job / "domestic.jsonl"])
    assert blocked["result"] == "confirmed" and not blocked["addition_review"]
    save(src / "inputs.jsonl", [dict(wine, producer_en="Different producer")])
    run(job, src, tmp_path)
    [stale] = read([job / "domestic.jsonl"])
    assert not stale["links"] and not stale["result"]
    save(src / "inputs.jsonl", [wine])
    save(job / "details.jsonl", [dict(detail, status="identity_conflict")])
    run(job, src, tmp_path)
    [changed] = read([job / "domestic.jsonl"])
    assert not changed["result"] and not changed["links"]
    assert changed["basis"] != row["basis"]


def test_matching_filing_does_not_clear_duplicate_by_itself():
    link = dict(ref="L-1", channel="import_label", origin="self", scope="same_scope", issues=[])
    row = dict(candidate_id="c", basis="b", parent_id=None, target_id=None, vintage_year=None,
               route="new_product", category="sake", possible_ids=["old"], links=[link], state="identity_review")
    task = dict(TASK, refs=["L-1"], route="new_product", category="sake", parent_id=None, vintage_year=None)
    decision = dict(input_ref="L-1", evidence_ref="L-1", result="confirmed", checked_ids=["old"])
    apply_review(row, task, {("c", "b"): decision})
    assert row["result"] == "confirmed" and not row["addition_review"]
    apply_review(row, dict(task, distinct_from=["old"]), {("c", "b"): decision})
    assert row["addition_review"]
    with pytest.raises(ValueError, match="matching release"):
        apply_review(row, task, {("c", "b"): dict(decision, checked_ids=[])})


def test_duplicate_after_cleaning_holds_only_registration_and_reuses_market_evidence(tmp_path):
    job, src = tmp_path / "dom", tmp_path / "src"
    job.mkdir()
    src.mkdir()
    snapshot = tmp_path / "snapshot_1.jsonl"
    other = ["other", "sake", "staging", None, None, "기존 상품", None, "JP", None, ["샘플 까베르네"], False, None, None]
    save(snapshot, [other])
    source = dict(WINE, ref="I-1", vintage_year=None)
    save(src / "inputs.jsonl", [source])
    save(src / "discovery.jsonl", [dict(TASK, route="new_product", parent_id=None, catalog_ids=[],
                                         vintage_year=None, refs=["I-1"])])
    save(job / "inputs.jsonl", [])
    save(job / "followup.jsonl", [dict(candidate_id="c")])
    save(job / "details.jsonl", [dict(ref="I-1", status="read", importer_named=True,
                                      identity=detail_identity(source))])
    run(job, src, tmp_path)
    [initial] = read([job / "domestic.jsonl"])
    review = dict(candidate_id="c", basis=initial["basis"], input_ref="I-1", evidence_ref="I-1",
                  field="korea_sale_seen", result="confirmed", reason="named importer", method="product_review")
    save(job / "out_1.jsonl", [review])
    save(job / "registration.jsonl", [dict(review, name_ko="샘플 카베르네")])
    run(job, src, tmp_path)
    [proposal] = read([job / "queue.jsonl"])
    [result] = read([job / "domestic.jsonl"])
    assert proposal["action"] == "identity_review"
    assert proposal["name_conflicts"]["catalog_ids"] == ["other"]
    assert result["result"] == "confirmed" and result["domestic_evidence"] == "I-1"
    assert not result["addition_review"] and result["registration_hold"] == "name_conflict"
    save(job / "registration.jsonl", [dict(review, name_ko="샘플 카베르네 리저브")])
    run(job, src, tmp_path)
    [resolved] = read([job / "queue.jsonl"])
    assert resolved["action"] == "addition_review"
    assert resolved["product_names"]["name_ko"] == "샘플 카베르네 리저브"


def test_previous_identity_queue_survives_new_maker_conflict_without_approval(tmp_path):
    first, second, source = [tmp_path / f for f in ("first", "second", "source")]
    for directory in (first, second, source):
        directory.mkdir()
    save(tmp_path / "snapshot_1.jsonl",
         [["p", "wine", "published", None, None, None, "Estate Red", "FR", None, [], True, "Estate", None]])
    save(source / "inputs.jsonl", [WINE])
    save(source / "discovery.jsonl", [dict(TASK, route="review", parent_id=None, issues=["producer"])])
    save(first / "queue.jsonl", [dict(candidate_id="c", category="wine", parent_id="p", vintage_year=2023,
                                     action="identity_review", refs=["P-x"], basis="old", evidence=["A-1"])])
    save(second / "inputs.jsonl", [MARKET])
    run(second, source, tmp_path, [first])
    [item] = read([second / "queue.jsonl"])
    assert item["action"] == "identity_review" and item["issues"] == ["producer"]
    assert not item["evidence"] and item["previous_basis"] == "old" and item["basis"] != "old"
    [result] = read([second / "domestic.jsonl"])
    assert not result["addition_review"] and result["result"] is None
