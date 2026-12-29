import csv
import json
import sqlite3
from pathlib import Path

from tools.catalog.field_rules.check import RULES, Vocab, check, main

ROOT = Path(__file__).resolve().parents[3]


def _row(**item):
    base = {
        "id": item.get("id", "p1"), "name_ko": "글렌파클라스 12년", "name_en": "Glenfarclas 12",
        "category": {"category_key": "whisky"},
        "style_key": "single_malt_whisky", "country_code": "GB", "producer_key": "glenfarclas",
        "abv_percent": 43.0, "abv_source": "producer",
        "age_statement_years": 12, "publish_status": "published", "published_at": "2026-01-01",
    }
    base.update(item)
    return {
        "item": base, "level_sources": {"body": 1}, "body": 4, "aroma_tags": ["vanilla"],
    }


def test_clean_row_breaks_no_rule():
    report = check([_row()], Vocab.load())
    assert {rule for rule in report.hits if report.hits[rule]} == set()


def test_a_known_key_still_needs_product_scope_in_this_drink():
    vocab = Vocab.load()
    for row in (_row(ingredient_keys=["rice_omachi"]),
                _row(production_process_keys=["kimoto_starter"]),
                _row(category={"category_key": "wine"}, style_key="red_wine",
                     production_process_keys=["extended_maturation"])):
        assert check([row], vocab).count("C2") == 1
    assert not check([_row(production_process_keys=["ex_sherry_cask"])], vocab).count("C2")


def test_making_amounts_check_each_process_without_summing_sequential_steps():
    processes = ["ex_bourbon_cask", "cask_finishing"]
    valid = {key: {"share": [100, 100], "months": [3, 6]} for key in processes}
    vocab = Vocab.load()
    assert check([_row(production_process_keys=processes, making_amounts=valid)], vocab).count("C7") == 0
    for amounts in (42, [], {"absent": {"months": [1, 1]}}, {"ex_bourbon_cask": {"share": [80, 120]}},
                    {"cask_finishing": {"share": [25, 25], "partial": True}},
                    {"ex_bourbon_cask": {"months": [6, 3]}}, {"ex_bourbon_cask": {"months": [True, 12]}}):
        row = _row(production_process_keys=processes, making_amounts=amounts)
        assert check([row], vocab).count("C7") == 1


def test_range_is_not_a_gap_and_a_held_point_is_not_a_replacement():
    complete = _row(id="range", abv_percent=None, abv_min_percent=40, abv_max_percent=45)
    report = check([complete], Vocab.load())
    assert not report.gaps["abv_percent"] and not report.review_items()
    held = _row(id="held", abv_needs_review=True)
    assert check([held], Vocab.load()).count("N7") == 1
    assert held["item"]["abv_percent"] == 43
    for low, high, point in [(None, 13, None), (12, None, None), (14, 13, None), (13, 13, None),
                             (12, 13, 12.5), (False, 13, None), (12, 81, None)]:
        broken = _row(abv_percent=point, abv_min_percent=low, abv_max_percent=high)
        assert check([broken], Vocab.load()).count("N1") == 1


def test_each_rule_catches_its_own_violation():
    vocab = Vocab.load()
    cases = {
        "I1": _row(name_ko=" 글렌파클라스  12년"),
        "I2": _row(name_ko="글렌파클라스, 12년"),
        "I3": _row(name_ko="글렌파클라스 12년 700ml"),
        "I4": _row(name_ko="프레이 브라더스 카베르네 소비뇽", age_statement_years=None),
        "I5": _row(name_en="글렌파클라스 12"),
        "I9": _row(age_statement_years=15),
        "I10": _row(name_ko="제임스 E.페퍼 버번"),
        "I13": _row(name_en="GLENFARCLAS 12 YEARS OLD"),
        "I12": _row(name_ko="글렌파클라스 12년 에디션", name_en="Glenfarclas 12"),
        "C1": _row(style_key="red_wine"),
        "C2": _row(ingredient_keys=["cherry"]),
        "C3": _row(ingredient_keys=["barley", "barley"]),
        "N1": _row(abv_percent=95.0),
        "N2": _row(abv_source=None),
        "N3": _row(name_ko="글렌파클라스 150년", age_statement_years=150),
        "N4": _row(country_code="gb"),
        "N5": _row(producer_key=None),
        "N6": _row(region_key="fr_nowhere"),
        "S3": _row(category={"category_key": "wine"}, style_key="white_wine", abv_percent=12.0, age_statement_years=None),
    }
    cases["S3"]["carbonation"] = 3
    for rule, row in cases.items():
        report = check([row], vocab)
        assert report.count(rule) == 1, (rule, dict(report.hits))


def test_identity_duplicates_and_sensory_rules():
    vocab = Vocab.load()
    twins = [_row(id="a"), _row(id="b")]
    assert check(twins, vocab).count("I8") == 2
    assert check([_row(id="a", name_ko=None), _row(id="b", name_ko=None)], vocab).count("I8") == 0
    bad = _row()
    bad["level_sources"] = {}
    bad["aroma_tags"] = ["과일", None]
    report = check([bad], vocab)
    assert report.count("S1") == 1 and len(report.hits["S2"]) == 2


def test_shared_name_requires_review_even_when_strengths_differ():
    vocab = Vocab.load()
    rows = [_row(id=uid, name_ko="맥캘란 12년 셰리 오크", producer_key="macallan", abv_percent=abv)
            for uid, abv in (("b", 43), ("a", 40))]
    report = check(rows, vocab)
    assert next(rule for rule in RULES if rule.id == "I8").kind == "재검수"
    assert report.count("I8") == 2
    assert report.review_items() == check(reversed(rows), vocab).review_items()
    for uid in ("a", "b"):
        assert any("I8" in reason and "40%" in reason and "43%" in reason
                   for reason in report.review_items()[uid])


def test_matching_names_keep_categories_producers_and_years_apart():
    vocab = Vocab.load()
    rows = [_row(id="base"), _row(id="other", category={"category_key": "sake"}),
            _row(id="producer", producer_key="another"), _row(id="year", vintage_year=2019)]
    assert check(rows, vocab).count("I8") == 0
    assert check([_row(id=str(i), producer_key=None, producer_id=str(i)) for i in range(2)],
                 vocab).count("I8") == 0
    missing = check([_row(id=str(i), producer_key=None) for i in range(2)], vocab)
    assert missing.count("I8") == 0 and missing.count("N5") == 2


def test_shared_name_review_keeps_the_stated_strength_range_and_distinguishing_details():
    rows = [
        _row(id="a", name_ko="한정판", age_statement_years=12),
        _row(id="b", name_ko="한정 판", age_statement_years=18, style_key="blended_whisky",
             abv_percent=None, abv_min_percent=40, abv_max_percent=42),
    ]
    report = check(rows, Vocab.load())
    assert report.count("I8") == 2
    for _, _, detail in report.hits["I8"]:
        assert "40~42%" in detail and "43%" in detail and "41%" not in detail
        assert "12" in detail and "18" in detail
        assert "single_malt_whisky" in detail and "blended_whisky" in detail


def test_wine_composition_review_only_flags_conflicts():
    wine = {"category": {"category_key": "wine"}, "style_key": "red_wine",
            "grape_variety_keys": ["syrah", "merlot"]}
    report = check([
        _row(**wine, id="no-ratio"),
        _row(**wine, id="wrong", grape_shares={"syrah": 100}),
        _row(**wine, id="partial", grape_shares={"merlot": 70}),
        _row(**wine, id="bad", grape_shares={"syrah": [0, 10]}),
        _row(**wine, id="different", grape_shares={"pinot_noir": 10}),
    ], Vocab.load())
    assert [hit[0] for hit in report.hits["C4"]] == ["wrong", "bad", "different"]


def _wine(**item):
    base = {"category": {"category_key": "wine"}, "style_key": "red_wine", "name_ko": "와인",
            "grape_variety_keys": ["syrah", "merlot"], "age_statement_years": None, "abv_percent": 13}
    row = _row(**{**base, **item})
    row["level_sources"] = {"body": 1}
    return row


def test_region_uses_the_country_at_the_root_without_rewriting_either_value():
    rows = [_wine(id="conflict", country_code="ES", region_key="it_chianti"),
            _wine(id="same", country_code="IT", region_key="it_chianti"),
            _wine(id="country", country_code="FR", region_key=None),
            _row(id="whisky", country_code="IE", region_key="gb_county_antrim"),
            _row(id="sake", category={"category_key": "sake"}, country_code="US", region_key="jp_yamaguchi"),
            _row(id="korean", category={"category_key": "korean_traditional"}, country_code="KR", region_key="kr_daejeon")]
    report = check(rows, Vocab.load())
    assert {hit[0] for hit in report.hits["N6"]} == {"conflict", "whisky", "sake"}
    assert "ES" in str(report.review_items()["conflict"])
    assert rows[0]["item"]["region_key"] == "it_chianti"
    assert rows[3]["item"]["country_code"] == "IE"


def test_review_keeps_all_reasons_for_one_vintage_and_excludes_ordinary_gaps():
    parent = _wine(id="parent", grape_shares={"syrah": 60})
    vintage = _wine(id="v", publish_status="vintage", vintage_year=2018, wine_item_id="parent",
                    producer_key="other", style_key="white_wine", grape_shares={"syrah": 70, "merlot": 50})
    vintage["level_sources"] = {}
    report = check([vintage, parent, _wine(id="hidden", publish_status="archived",
                                          grape_shares={"syrah": 120})], Vocab.load())
    assert report.rows == report.vintage_rows == 1
    assert report.gap_base["grape_variety_keys"] == 1
    assert set(report.review_items()) == {"v"}
    assert report.count("C4") == report.count("C5") == report.count("S1") == 1
    details = " ".join(report.review_items()["v"])
    for value in ("120%", "2018", "parent", "생산자", "스타일", "body"):
        assert value in details
    assert vintage["item"]["grape_shares"] == {"syrah": 70, "merlot": 50}


def test_review_tells_over_total_from_feasible_ranges_and_undisclosed_shares():
    rows = [
        _wine(id="exact", grape_shares={"syrah": 70, "merlot": 50}),
        _wine(id="range", grape_shares={"syrah": [70, 90], "merlot": [50, 60]}),
        _wine(id="ok", grape_shares={"syrah": [50, 70], "merlot": [30, 50]}),
        _wine(id="partial", grape_shares={"syrah": 70}),
        _wine(id="unknown", abv_source=None),
        _wine(id="low", grape_shares={"syrah": 60, "merlot": 30}),
        _wine(id="bad", grape_shares={"syrah": 0}),
    ]
    for row in rows:
        row["item"]["name_ko"] += " " + row["item"]["id"]
    review = check(rows, Vocab.load()).review_items()
    assert set(review) == {"exact", "range", "low", "bad"}
    assert "120%" in " ".join(review["exact"])
    assert "최소 120%" in " ".join(review["range"])
    assert "90%" in " ".join(review["low"])


def test_published_dated_wine_needs_review_before_becoming_a_parent():
    report = check([_wine(id="year", vintage_year=2015), _wine(id="base")], Vocab.load())
    assert {uid for uid, _, _ in report.hits["C5"]} == {"year"}


def test_wine_region_audit_compares_dictionary_paths_not_spellings():
    wine = _wine(id="parent", region_key="fr_pauillac", country_code="FR")
    years = [_wine(id=key, region_key=key, country_code="FR", wine_item_id="parent",
                   publish_status="vintage", vintage_year=year)
             for year, key in enumerate(("fr_bordeaux", "fr_pauillac", "fr_saint_emilion"), 2017)]
    report = check([wine, *years], Vocab.load())
    assert {uid for uid, _, _ in report.hits["N6"]} == {"fr_saint_emilion"}
    assert not report.hits.get("C5")


def test_vintage_review_checks_the_link_without_requiring_identical_blends():
    def vintage(id_, year, **changes):
        return _wine(id=id_, publish_status="vintage", vintage_year=year,
                     **{"wine_item_id": "p", "producer_id": "winery", **changes})

    report = check([
        vintage("other", 2022, producer_id="different"),
        vintage("missing", 2020, wine_item_id="unknown"),
        vintage("ok", 2021, grape_variety_keys=["syrah"], grape_shares={"syrah": 100}),
        vintage("bad-level", 2019) | {"body": 8},
        _wine(id="p", producer_id="winery"),
    ], Vocab.load())
    assert {hit[0] for hit in report.hits["C5"]} == {"other", "missing"}
    assert set(report.review_items()) == {"other", "missing", "bad-level"}


def test_review_command_keeps_each_reason_and_leaves_catalog_untouched(tmp_path, capsys):
    db = tmp_path / "catalog.sqlite3"
    rows = [
        _wine(id="p"),
        _wine(id="v", publish_status="vintage", wine_item_id="p", vintage_year=2021,
              producer_key="another", grape_shares={"syrah": 70, "merlot": 50}),
    ]
    conn = sqlite3.connect(db)
    conn.execute("create table products(current text)")
    conn.executemany("insert into products values (?)", [(json.dumps(row),) for row in rows])
    conn.commit()
    conn.close()
    before = db.read_bytes()
    assert main(["--review", "--db", str(db), "--write", "--out", str(tmp_path)]) == 0
    output = capsys.readouterr().out
    assert "재검수 대상 1개" in output and "120%" in output and "생산자" in output
    with (tmp_path / "violations.csv").open(encoding="utf-8") as csv_file:
        assert {(r["id"], r["rule"], r["kind"]) for r in csv.DictReader(csv_file)} == {
            ("v", "C4", "재검수"), ("v", "C5", "재검수"),
        }
    assert db.read_bytes() == before


def test_review_keeps_unknown_grape_keys_and_rechecks_duplicate_years():
    parent = _wine(id="p", grape_variety_keys=["viura"], grape_shares={"macabeo": 100})
    vintages = [
        _wine(id=k, publish_status="vintage", wine_item_id="p", vintage_year=2020,
              grape_variety_keys=["unmapped" if k == "a" else "merlot"])
        for k in ["a", "b"]
    ]
    report = check([parent, *vintages], Vocab.load())
    assert {hit[0] for hit in report.hits["C5"]} == {"a", "b"}
    assert [hit[0] for hit in report.hits["C6"]] == ["a"]
    assert "p" not in report.review_items()
    assert vintages[0]["item"]["grape_variety_keys"] == ["unmapped"]


def test_malformed_facts_do_not_hide_other_issues_or_the_next_bottle():
    row = _wine(id="malformed", abv_percent="미상", grape_variety_keys=[{}],
                grape_shares={"syrah": True}, vintage_year="미상")
    row.update(aroma_tags=[{}], level_sources=[])
    other = _wine(id="other", name_ko="다른 와인", grape_variety_keys=["viura", "macabeo"])
    result = check([row, other], Vocab.load())
    assert set(result.review_items()) == {"malformed", "other"}
    assert {rule for rule, hits in result.hits.items() if hits} == {"C2", "C3", "C4", "N1", "N3", "S1", "S2"}


def test_grades_recognize_legacy_readings_and_preserve_unknowns():
    rows = []
    for grade in [1, 2, 3, 4, 5, True, None, "1"]:
        row = _row(id=str(len(rows)), category={"category_key": "wine"}, style_key="red_wine")
        row["level_sources"] = {"body": grade}
        rows.append(row)
    assert [hit[0] for hit in check(rows, Vocab.load()).hits["S1"]] == ["4", "5", "6", "7"]
    assert all(row["body"] == 4 for row in rows)
    whisky = _row()
    whisky["level_sources"] = {"body": "note"}
    assert check([whisky], Vocab.load()).count("S1") == 1


def test_search_fold_matches_the_db_fixture():
    from tools.catalog.field_rules.check import search_fold
    fixture = json.loads((ROOT / "supabase/functions/_tests/fixtures/korean_sound_fold.json").read_text(encoding="utf-8"))
    assert fixture, "fixture empty"
    assert {t: search_fold(t) for t in fixture} == fixture
    assert search_fold("퀴숑") == search_fold("뀌숑")
    assert search_fold("샤도네이") == search_fold("샤르도네")
    assert search_fold("피노 누아") == search_fold("피노누아")
    assert search_fold("쇼비뇽") == search_fold("소비뇽")
    assert search_fold("셰리") == search_fold("쉐리") == search_fold("세리")
    assert search_fold("쿠숑") != search_fold("퀴숑")


def test_formatting_and_identity_are_distinct_even_on_the_same_bottle():
    rows = [
        _wine(id="format", name_ko="프레이 카베르네 소비뇽"),
        _wine(id="both", name_ko="둘째 카베르네 소비뇽", grape_shares={"syrah": 70, "merlot": 50}),
        _row(id="identity", name_ko="글렌파클라스 15년 "),
        _row(id="empty", name_ko="  "),
        _row(id="bad", name_ko=["missing"], name_en=100),
    ]
    vocab = Vocab.load()
    report = check(rows, vocab)
    facts = report.review_items()
    names = report.formatting_items()
    assert set(facts) == {"both", "identity", "empty", "bad"}
    assert set(names) == {"format", "both", "identity"}
    assert [line.split()[0] for line in facts["both"]] == ["C4"]
    assert all(line.startswith("I4 ") for line in names["both"])
    assert facts["identity"][0].startswith("I9 ")
    assert names["identity"][0].startswith("I1 ")
    assert set(report.field_hits["bad"]["I6"]) == {"name_ko", "name_en"}
    assert check(rows, vocab, include_formatting=False).review_items() == facts
    assert rows[2]["item"]["name_ko"].endswith(" ")


def test_product_marks_and_numeric_commas_are_not_formatting_errors():
    rows = [
        _wine(id="mark", name_ko="베커 J² 5º", name_en="Becker J² 5º"),
        _wine(id="edition", name_ko="크룩 168 에디션", name_en="Krug 168ème Édition"),
        _wine(id="comma", name_ko="모저 51,151", name_en="Moser 51,151 Brut"),
        _wine(id="wide", name_ko="상품 Ａ", name_en="Maker, Red"),
        _wine(id="percent", name_ko="상품 33%", abv_percent=14),
    ]
    report = check(rows, Vocab.load())
    assert not report.review_items()
    assert set(report.formatting_items()) == {"wide", "percent"}
    assert report.count("I1") == report.count("I13") == 1
    assert report.hits["I3"][0][2] == "숫자·단위 표기"
    assert rows[-1]["item"]["abv_percent"] == 14


def test_formatting_cli_and_csv_keep_style_out_of_fact_reviews(tmp_path, capsys):
    db = tmp_path / "rows.sqlite3"
    rows = [_row(id="one", name_ko="첫 병, 12년"), _row(id="two", name_ko="둘째 병, 15년")]
    with sqlite3.connect(db) as conn:
        conn.execute("create table products(current text)")
        conn.executemany("insert into products values (?)", [(json.dumps(row),) for row in rows])
    before = db.read_bytes()
    args = ["--db", str(db)]
    assert main([*args, "--review"]) == 0
    result = capsys.readouterr().out
    assert "재검수 대상 1개" in result and "I9 " in result and "I2 " not in result
    assert main([*args, "--formatting", "--write", "--out", str(tmp_path)]) == 0
    result = capsys.readouterr().out
    assert "정제 후보 2개" in result and "I2 " in result and "I9 " not in result
    for filename, expected in (("violations.csv", {("two", "I9")}),
                               ("name_formatting.csv", {("one", "I2"), ("two", "I2")})):
        with (tmp_path / filename).open(encoding="utf-8") as f:
            assert {(r["id"], r["rule"]) for r in csv.DictReader(f)} == expected
    assert db.read_bytes() == before


def test_name_order_is_a_formatting_suggestion_only():
    rows = [_row(name_ko="발렌타인 골드 12년", name_en="Ballantine's Gold 12 Year Old")]
    vocab = Vocab.load()
    report = check(rows, vocab)
    assert report.hits["I14"] == [
        ("p1", "발렌타인 골드 12년", "발렌타인 12년 골드 / Ballantine's 12 Year Old Gold")]
    assert report.review_items() == {}
    assert not check(rows, vocab, include_formatting=False).formatting_items()
    assert rows[0]["item"]["name_ko"] == "발렌타인 골드 12년"


def test_age_reordered_after_brand_is_still_checked_against_product_facts():
    rows = [_row(id="mismatch", name_ko="발렌타인 12년 골드",
                 name_en="Ballantine's 12 Year Old Gold", age_statement_years=15),
            _row(id="months", name_ko="바렐 5년 6개월 라이 배치 4",
                 name_en="Barrell 5 Year 6 Month Old Rye Batch 4", age_statement_years=None)]
    report = check(rows, Vocab.load(), include_formatting=False)
    assert [uid for uid, *_ in report.hits["I9"]] == ["mismatch"]
    assert rows[0]["item"]["age_statement_years"] == 15


def test_missing_facts_are_distinct_from_bad_values_or_unavailable_columns():
    row = _row(style_key=None, producer_key=None, country_code=None)
    del row["item"]["abv_source"]
    report = check([row], Vocab.load())
    assert not report.review_items()
    assert set(report.hits) == {"G1", "G2", "N5"}
    assert not report.has_abv_source_column
    invalid = _row(country_code="", style_key="wrong_style")
    assert {"C1", "N4"} <= set(check([invalid], Vocab.load()).hits)


def test_malformed_physical_and_market_fields_are_not_silently_skipped():
    row = _row(category={"category_key": "sake"}, style_key="junmai",
               rice_polishing_percent=0, serving_temp_low_c="10", serving_temp_high_c=12,
               suggested_price_won=True, suggested_price_year=2024, korea_sale_seen=1)
    row.update(aroma_tags=["clean_finish"], finish_tags=["alcohol_aroma"],
               level_sources={"body": 1, "unused_axis": 1})
    report = check([row], Vocab.load())
    assert set(report.hits) == {"N8", "N9", "N10", "N11", "S1", "S2"}
    assert set(report.field_hits["p1"]["S2"]) == {"aroma_tags", "finish_tags"}
