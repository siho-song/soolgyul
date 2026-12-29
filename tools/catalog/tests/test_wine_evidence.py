import pytest

from tools.catalog.wine_evidence import (
    PROCESS,
    ageing_conflicts,
    ageing_keys,
    inspect_note,
    missing_ageing_months,
    reading_routes,
    screen_batch,
    shared_process_sentences,
)


@pytest.mark.parametrize(
    "text",
    [
        "세 품종을 블렌딩했다.",
        "두 지역의 포도를 블랜딩했다.",
        "Lots were vinified separately.",
        "Blending ended in December.",
        "The wine was blended in May.",
    ],
)
def test_omitted_blending_and_vinification_trigger_a_reread(text):
    assert "missing_cue" in inspect_note(text, PROCESS, [])
    assert not inspect_note("Varietal mix 70% Merlot 30% Malbec", PROCESS, [])


def test_summary_can_add_or_contradict_ageing_months():
    body = "The wine is aged for 10 months on lees."
    summary = "Ages 8 months on lees in French oak barrels."
    assert missing_ageing_months([body, summary], "10개월 숙성") == [(8, 8)]
    assert missing_ageing_months([summary, summary], "") == [(8, 8)]
    assert missing_ageing_months([body, "Matured 10 months"], "10개월간 숙성") == []


def test_ageing_range_is_not_equivalent_to_either_endpoint():
    sections = ["Aged in oak.", "Matured for 12 to 18 months in French oak"]
    assert missing_ageing_months(sections, "오크에서 18개월 숙성") == [(12, 18)]
    assert missing_ageing_months(sections, "오크에서 12~18개월 숙성") == []
    assert missing_ageing_months(["10–12개월 숙성"], "10개월, 12개월") == [(10, 12)]


def test_month_scan_does_not_join_sections_or_convert_other_units():
    sections = [
        "Fermented for 2 months",
        "Aged in oak",
        "20 years old vines",
        "Aged for 3.5 months.",
        "Matured 2,5 months",
        "병에서 2년 숙성",
    ]
    assert missing_ageing_months(sections, "") == []


def test_repeated_practice_does_not_hide_the_product_duration():
    practice = "Our practices include natural fermentation"
    rows = [
        ("a", f"{practice}. This wine is aged 8 months in barrels."),
        ("b", f"{practice}. This wine is aged 18 months in barrels."),
        ("c", "This wine is aged 18 months in barrels."),
    ]
    assert shared_process_sentences(rows) == {
        "a": [practice],
        "b": [practice, "This wine is aged 18 months in barrels"],
        "c": ["This wine is aged 18 months in barrels"],
    }


def test_process_scope_uses_distinct_products_and_keeps_decimals():
    note = "잘 익은 자두 향. 12.5개월 숙성."
    assert shared_process_sentences([("a", note), ("a", note), ("b", None)]) == {}
    assert (
        shared_process_sentences([("a", note), ("b", "잘 익은 자두 향. 12개월 숙성.")])
        == {}
    )
    assert shared_process_sentences([("a", note), ("b", "12.5개월숙성")]) == {
        "a": ["12.5개월 숙성"],
        "b": ["12.5개월숙성"],
    }


@pytest.mark.parametrize(
    "note,answer,flag",
    [
        ("최소 12개월간 숙성", "12개월간 숙성", "condition"),
        ("오크통에서 14~16개월간 숙성", "16개월간 숙성", "condition"),
        ("새 오크통에서 10개월 숙성", "오크통에서 10개월 숙성", "condition"),
        ("30%는 오크통에서 숙성", "오크통에서 숙성", "condition"),
        ("오크통에서 발효 후 스테인리스 탱크 숙성", "스테인리스 탱크 숙성", "stage"),
        ("숙성을 하지 않았다", "숙성", "context"),
        ("20년 이상 숙성이 가능하다", "20년 이상 숙성", "context"),
        ("2020년 빈티지 8개월 숙성", "8개월 숙성", "year"),
        ("12개월 숙성", "12년 숙성", "unsupported"),
    ],
)
def test_keep_stage_unit_and_context(note, answer, flag):
    assert flag in inspect_note(note, PROCESS, [answer])


def test_preserve_range_decimal_and_both_stages():
    text = "35.5%는 오크통에서 10~12개월 숙성 후 병입"
    assert inspect_note(text, PROCESS, [text]) == []


def test_phase_anchors_and_omissions():
    assert inspect_note("정향과 후추", "aroma_tags", ["정향"]) == ["unsupported"]
    assert inspect_note("끝에는 헤이즐넛 향", "finish_tags", []) == ["missing_cue"]
    assert inspect_note(
        "입안의 검은 과일이 긴 여운으로 이어진다", "finish_tags", ["검은 과일"]
    ) == ["mixed_section"]
    assert inspect_note(
        "입안에서 자두, 가죽, 후추", "palate_tags", ["가죽", "후추"]
    ) == ["partial_list"]
    assert inspect_note(
        "산도와 함께 입안을 채우는 풍미", "palate_tags", ["입안을 채우는 풍미"]
    ) == ["partial_list"]
    assert inspect_note("입안에 사과. 긴 여운.", "finish_tags", ["긴 여운"]) == []
    assert inspect_note("끝맛은 길다", "palate_tags", []) == []


def packet(n):
    t = {
        "case": n,
        "id": str(n),
        "ref": f"R-{n}",
        "fields": ["finish_tags"],
        "year": None,
        "scope": "published",
        "parent": None,
        "abv": 13,
    }
    note = "강하고 매끄럽게 지속되는 긴 피니시"
    return (
        t,
        dict(t, identity_checked=True, note=note),
        dict(t, answers={"finish_tags": [note]}),
    )


def test_strength_screen_keeps_only_listing_review_separate_from_bottling():
    t, s, _ = packet(1)
    t.update(category="wine", fields=[PROCESS, "palate_tags", "korea_sale_seen"])
    s.update(domestic_listing=True, abv_percent=13.5)
    assert reading_routes([t], [s]) == {
        (1, PROCESS): "strength",
        (1, "palate_tags"): "strength",
        (1, "korea_sale_seen"): "listing_review",
    }
    assert reading_routes([t], [dict(s, abv_percent=13)])[1, PROCESS] == "read"
    assert reading_routes([t], [dict(s, abv_percent=None)])[1, PROCESS] == "read"
    assert (
        reading_routes([t], [dict(s, domestic_listing=False)])[1, "korea_sale_seen"]
        == "identity"
    )
    for change in [
        {"year": 2020},
        {"identity_checked": False},
        {"conflicts": ["label"]},
    ]:
        assert set(reading_routes([t], [dict(s, **change)]).values()) == {"identity"}
    t.update(scope="vintage", parent="a", year=2020)
    s.update(scope="vintage", parent="a", year=2020)
    assert reading_routes([t], [s])[1, "korea_sale_seen"] == "identity"


def test_prescreen_never_discards_another_source_for_the_same_wine():
    t, s, _ = packet(1)
    t.update(category="wine")
    t2, s2 = dict(t, case=2, ref="next"), dict(s, case=2, ref="next")
    s["label_abv_percent"] = 14
    assert reading_routes([t, t2], [s2, s]) == {
        (1, "finish_tags"): "strength",
        (2, "finish_tags"): "read",
    }
    for tasks, sources in [
        ([t], []),
        ([t], [dict(s, ref="other")]),
        ([t], [dict(s, id="other")]),
        ([t, dict(t, case=2)], [s, dict(s, case=2)]),
        ([dict(t, fields=["aroma_tags", "aroma_tags"])], [s]),
        ([dict(t, fields=["abv_percent"])], [s]),
    ]:
        with pytest.raises(ValueError):
            reading_routes(tasks, sources)


def test_cases_bind_identity_and_source_and_flag_repetition():
    t, s, p = packet(1)
    assert screen_batch([t], [s], [p]) == {(1, "finish_tags"): []}
    for extra in [
        {"year": 2021},
        {"parent": "x"},
        {"scope": "vintage"},
        {"identity_checked": False},
        {"abv_percent": 13.5},
        {"abv_percent": 13, "label_abv_percent": 13.5},
        {"conflicts": ["release"]},
    ]:
        assert screen_batch([t], [dict(s, **extra)], [p])[1, "finish_tags"] == [
            "identity"
        ]
    packets = list(zip(packet(1), packet(2)))
    assert all("repeated_span" in v for v in screen_batch(*packets).values())
    for invalid in [
        [],
        [p, p],
        [dict(p, id="x")],
        [dict(p, ref="x")],
        [dict(p, answers={"aroma_tags": []})],
        [dict(p, answers={})],
    ]:
        with pytest.raises(ValueError):
            screen_batch([t], [s], invalid)


def test_explicit_material_only():
    assert ageing_keys("스테인리스 배럴 숙성.") == ["stainless_steel_vessel"]
    assert ageing_keys("프렌치 배럴 숙성") == []
    assert ageing_keys("프렌치 오크에서 발효 후 병 숙성") == []
    assert ageing_keys("12개월 오크 숙성 (뉴 오크 X)") == []
    assert ageing_keys("스틸 탱크") == []
    assert ageing_keys("12 months in stainless steel") == ["stainless_steel_vessel"]
    assert ageing_keys("6개월 프렌치 오크통 숙성") == [
        "european_oak",
        "oak_wood",
        "wooden_cask",
    ]
    assert ageing_keys("새 오크 0%") == []
    assert ageing_keys("새 오크 30%") == ["new_oak_cask", "oak_wood"]
    assert ageing_keys("30% 프렌치 오크") == ["european_oak", "oak_wood"]


def test_only_like_for_like_age_claims():
    claim = {
        "id": "a",
        "release": "2022",
        "stage": "ageing",
        "vessel": "oak",
        "portion": "all",
        "exact": True,
        "months": 20,
    }
    different = dict(claim, months=22)
    assert list(ageing_conflicts([claim, different]).values()) == [[20, 22]]
    for change in [
        {"id": "b"},
        {"release": "2023"},
        {"stage": "total"},
        {"stage": "fermentation"},
        {"portion": "base"},
        {"vessel": "bottle"},
        {"portion": None},
        {"exact": False},
    ]:
        assert not ageing_conflicts([claim, dict(different, **change)])


def test_check_other_listings_even_if_they_have_no_open_fields():
    from tools.catalog.wine_evidence import shared_notes

    t, s, p = packet(1)
    shared = shared_notes(
        [(t["ref"], s["note"]), ("another", s["note"].replace(" ", "")), ("blank", "")]
    )
    assert shared == {t["ref"], "another"}
    assert screen_batch([t], [s], [p], shared=shared)[1, "finish_tags"] == [
        "shared_note"
    ]


def test_triage_is_not_a_fact_check():
    from tools.catalog.wine_evidence import review_signals

    assert review_signals(PROCESS, "오크 숙성", risks=["scope"]) == ["scope"]
    assert review_signals(PROCESS, "오크 12개월, 병 3개월") == ["multiple_durations"]
    assert review_signals("finish_tags", "즐거운 여운") == ["unspecific"]
    assert review_signals("finish_tags", "짙은 자두의 긴 여운") == []


def test_plan_samples_positive_and_blank_products_separately_without_promoting():
    from tools.catalog.wine_evidence import review_plan

    tasks, _, answers = zip(*(packet(i) for i in range(1, 8)))
    for proposal in answers[:3]:
        proposal["answers"]["finish_tags"] = []
    flags = {(i, "finish_tags"): [] for i in range(1, 8)}
    flags[2, "finish_tags"] = ["missing_cue"]
    flags[4, "finish_tags"] = ["identity"]
    flags[5, "finish_tags"] = ["shared_note"]
    plan = review_plan(tasks, answers, flags, seed="stable")
    assert plan == review_plan(tasks[::-1], answers[::-1], flags, seed="stable")
    assert plan[2, "finish_tags"] == "reread"
    assert plan[4, "finish_tags"] == plan[5, "finish_tags"] == "evidence"
    assert sorted(plan[n, "finish_tags"] for n in (1, 3)) == ["blank", "sample"]
    assert sorted(plan[n, "finish_tags"] for n in (6, 7)) == ["proposed", "sample"]
    flags.pop((3, "finish_tags"))
    with pytest.raises(ValueError):
        review_plan(tasks, answers, flags, seed="stable")


def test_english_phases_and_conditions():
    assert inspect_note("On the nose, pear.", "aroma_tags", []) == ["missing_cue"]
    assert inspect_note("A long silky finish.", "finish_tags", ["silky"]) == []
    assert inspect_note("Unfinished.", "finish_tags", []) == []
    assert inspect_note("A rounded mouthfeel.", "palate_tags", ["rounded"]) == []
    assert "mixed_section" in inspect_note(
        "Soft on the palate with a dry finish.", "finish_tags", ["dry"]
    )
    assert "condition" in inspect_note(
        "At least 14 months aged in new French oak.",
        PROCESS,
        ["aged in new French oak"],
    )
    assert "context" in inspect_note("Can be aged for 10 years.", PROCESS, ["aged"])
    text = "Aged in new French oak barrels for 7 months"
    assert inspect_note(text, PROCESS, [text]) == []


def detail():
    return {
        "target": {
            "id": "a",
            "country": "IT",
            "producer": "ABC",
            "name": "ABC Red",
            "scope": "published",
            "year": None,
            "parent": None,
        },
        "listing": {
            "listed_name": "ABC Red",
            "producer_en": "ABC",
            "ref": "r",
            "country": "IT",
            "issues": [],
            "vintage_year": None,
        },
        "match": {
            "target_id": "a",
            "route": "existing",
            "refs": ["r"],
            "issues": [],
            "vintage_year": None,
        },
        "profile": {
            "id": "a",
            "ref": "r",
            "country": "IT",
            "region_match": True,
            "grapes_match": True,
        },
        "note": "오크 배럴에서 24개월, 병입 후 6개월 더 숙성",
        "shared": set(),
    }


def test_producer_check_requires_unambiguous_ref_and_full_identity():
    from tools.catalog.wine_evidence import detail_signals

    def signals(d):
        return detail_signals(PROCESS, d["note"], ["producer"], **d)

    assert signals(detail()) == []
    for k, change in [
        ("target", {"producer": None}),
        ("listing", {"producer_en": ""}),
        ("target", {"prior_conflicts": ["country"]}),
        ("listing", {"country": "ES"}),
        ("target", {"name": "ABC White"}),
        ("match", {"refs": ["r", "s"]}),
        ("match", {"target_id": "b"}),
        ("profile", {"id": "b"}),
        ("profile", {"ref": "other"}),
        ("profile", {"region_match": False}),
        ("profile", {"flags": ["abv"]}),
        ("listing", {"abv": 14.5}),
        ("profile", {"grapes_match": None}),
        ("match", {"issues": ["style"]}),
        ("listing", {"vintage_year": 2020}),
    ]:
        d = detail()
        d[k].update(change)
        assert signals(d) == ["producer"]
    for v in (None, {"r"}):
        assert signals(dict(detail(), shared=v)) == ["producer"]


def test_two_exact_stages_in_one_passage_only():
    from tools.catalog.wine_evidence import detail_signals

    d = detail()

    def check(value, text, *extra):
        return detail_signals(
            PROCESS, value, ["multiple_durations", *extra], **dict(d, note=text)
        )

    value = d["note"]
    assert check(value, value) == []
    assert check(value, value, "conflict") == ["conflict", "multiple_durations"]
    d["profile"]["grapes_match"] = False
    assert check(value, value) == ["multiple_durations"]
    d["profile"]["grapes_match"] = True
    for other in (
        "최소 " + value,
        "일부 " + value,
        value + "하지 않는다",
        value + ". 12개월 오크 숙성",
        value.replace("6개월", "4~6개월"),
    ):
        assert check(value, other) == ["multiple_durations"]
    for s in (
        "오크 20개월, 오크 22개월 숙성",
        "오크 12개월, 탱크에서 3개월 숙성",
        "오크 12개월, 병입 전 3개월 숙성",
        "오크 약 12개월, 병에서 3개월 숙성",
    ):
        assert check(s, s) == ["multiple_durations"]


def test_producer_check_is_local_to_one_task_and_evidence():
    from tools.catalog.wine_evidence import producer_checks

    row = {"case": 1, "id": "a", "ref": "r", "field": PROCESS, "signals": ["producer"]}
    rows = [
        row,
        dict(row, field="aroma_tags"),
        dict(row, case=2, id="b"),
        dict(row, field="finish_tags", ref=None),
        dict(row, case=3, signals=["conflict", "producer"]),
        dict(row, case=4, signals=[]),
    ]
    groups, individual = producer_checks(rows)
    assert groups == {(1, "a", "r"): {PROCESS, "aroma_tags"}, (2, "b", "r"): {PROCESS}}
    assert individual == {(1, "finish_tags"), (3, PROCESS)}
    with pytest.raises(ValueError):
        producer_checks([row, row])


def test_ambiguous_english_phrases_need_reading_even_for_blank_answers():
    assert "unclear_section" in inspect_note("Long persistence.", "finish_tags", [])
    assert "unsupported" in inspect_note("Long persistence.", "finish_tags", ["long"])
    assert "mixed_section" in inspect_note(
        "Rich aromas and flavors of plum.", "aroma_tags", ["plum"]
    )
    assert "unspecific" in inspect_note(
        "A pleasant finish.", "finish_tags", ["pleasant finish"]
    )
    assert inspect_note("Macerated at cool temperatures.", PROCESS, []) == [
        "missing_cue"
    ]


def wine_abv_case():
    target = {
        "category": "wine",
        "id": "wine-id",
        "ref": "detail",
        "scope": "published",
        "parent": None,
        "year": None,
        "abv": 13,
        "name": "Grove Merlot",
        "producer": "Grove",
        "country": "AU",
    }
    listing = {
        "category": "wine",
        "ref": "detail",
        "vintage_year": None,
        "abv": 13.5,
        "name_en": target["name"],
        "listed_name": target["name"],
        "producer_en": "Grove",
        "country": "AU",
        "issues": [],
    }
    match = {
        "category": "wine",
        "refs": ["detail"],
        "catalog_ids": ["wine-id"],
        "vintage_year": None,
        "route": "review",
        "issues": ["abv"],
        "related": [],
        "change": "new",
    }
    return {
        "target": target,
        "listing": listing,
        "match": match,
        "product_refs": {"detail"},
        "bottling_checked": True,
        "other_checks": [],
        "new_evidence": False,
    }


def test_strength_wait_preserves_both_values_and_never_links():
    from tools.catalog.wine_evidence import strength_wait

    args = wine_abv_case()
    held = strength_wait(**args)
    assert held["reason_key"] == "source_conflict" and held["next_evidence"]
    assert (held["id"], held["ref"]) == ("wine-id", "detail")
    assert (held["catalog_abv"], held["observed_abv"]) == (13, 13.5)
    assert not (held.keys() & {"value", "target_id", "result"})
    assert args == wine_abv_case()
    for extra in (
        {"product_refs": None},
        {"product_refs": {"detail", "other"}},
        {"bottling_checked": False},
        {"other_checks": ["region"]},
        {"other_checks": None},
        {"new_evidence": True},
        {"new_evidence": None},
    ):
        assert strength_wait(**(args | extra)) is None


def test_strength_wait_only_if_unambiguous_and_undated():
    from tools.catalog.wine_evidence import strength_wait

    for source, variants in {
        "target": [
            {"scope": "vintage"},
            {"scope": "staging"},
            {"parent": "p"},
            {"year": 2019},
            {"category": "whisky"},
            {"abv": None},
            {"abv": True},
            {"producer": None},
            {"country": None},
            {"name": "Grove Merlot 2022"},
            {"prior_conflicts": ["release"]},
            {"new_evidence": {"label": "new"}},
        ],
        "listing": [
            {"ref": "other"},
            {"abv": 13},
            {"abv": None},
            {"abv": float("nan")},
            {"abv": "13.5"},
            {"abv": 0},
            {"abv": 101},
            {"abv_min_percent": 12},
            {"strength_role": "cask"},
            {"flags": ["variable_bottling"]},
            {"vintage_year": 2023},
            {"market": "KR"},
            {"volume_ml": 750},
            {"release": "limited"},
            {"producer_en": "Other"},
            {"country": "FR"},
            {"issues": ["unscoped"]},
            {"listed_name": "Grove Merlot 700ml"},
            {"name_en": "Grove Merlot Reserve"},
        ],
        "match": [
            {"refs": ["detail", "other"]},
            {"catalog_ids": []},
            {"catalog_ids": ["wine-id", "b"]},
            {"route": "existing"},
            {"issues": []},
            {"issues": ["abv", "producer"]},
            {"related": ["peer"]},
            {"previous_result": "deferred"},
            {"change": "changed"},
            {"vintage_year": 2018},
            {"unavailable_refs": ["detail"]},
            {"parent_id": "p"},
            {"target_id": "wine-id"},
        ],
    }.items():
        for updates in variants:
            args = wine_abv_case()
            args[source].update(updates)
            assert strength_wait(**args) is None, (source, updates)


def test_explicit_sensory_heading_takes_priority_over_words_in_another_section():
    note = "Nose: floral with a sweet mouthfeel.\nPalate: bright, rounded, with a long finish."
    assert "outside_section" in inspect_note(
        note, "palate_tags", ["sweet mouthfeel", "rounded"]
    )
    assert "outside_section" not in inspect_note(note, "palate_tags", ["rounded"])
    assert "outside_section" not in inspect_note(note, "finish_tags", ["long finish"])
    assert "outside_section" not in inspect_note(
        "In the mouth, soft.", "palate_tags", ["soft"]
    )
    assert "outside_section" in inspect_note(
        "코향：레몬\n입안: 자두 향", "aroma_tags", ["자두"]
    )
    assert "outside_section" not in inspect_note(
        "Aroma: lime\nFlavour: lime", "palate_tags", ["lime"]
    )


def test_link_proposal_cannot_bypass_no_match_or_competing_ids():
    from tools.catalog.wine_evidence import needs_identity_recheck

    args = wine_abv_case()
    t, m = args["target"], args["match"]
    assert not needs_identity_recheck(t, m)
    for update in (
        {"catalog_ids": []},
        {"catalog_ids": ["other", "wine-id"]},
        {"refs": ["different"]},
        {"vintage_year": 2023},
        {"target_id": "other"},
        {"unavailable_refs": ["detail"]},
    ):
        assert needs_identity_recheck(t, m | update)
    vintage = dict(t, scope="vintage", parent="series", year=2022)
    assert needs_identity_recheck(vintage, m)
    assert not needs_identity_recheck(
        vintage, dict(m, catalog_ids=["series"], vintage_year=2022)
    )
    assert needs_identity_recheck(
        vintage, dict(m, catalog_ids=["series"], vintage_year=2021)
    )
