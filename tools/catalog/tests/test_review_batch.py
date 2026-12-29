import pytest

from tools.catalog.review_batch import checked, pool, process_differences, reconcile


def test_process_comparison_checks_qualifiers_units_and_order_even_if_steps_agree():
    a = {
        "facts": ["skin", "ferment"],
        "value": "12~14°C에서 24시간 침용하고 5.5%까지 발효한다. 최소 2개월 숙성한다.",
    }
    b = {
        "facts": ["ferment", "skin"],
        "value": "12–14℃에서 24시간 침용 후 5,5%까지 발효한다. 최소 2개월 숙성한다.",
    }
    assert process_differences(a, b) == []
    for value in (
        "12~14℃에서 24시간 침용하고 5.5%까지 발효한다.",
        b["value"].replace("최소", "약"),
        b["value"].replace("24시간", "24일"),
        "24시간 동안 12~14°C로 침용하고 5.5%까지 발효한다. 최소 2개월 숙성한다.",
    ):
        assert process_differences(a, dict(b, value=value)) == ["quantities"]
    assert process_differences(a, dict(b, facts=["ferment"])) == ["steps"]


def task(n, route="terra", checks=()):
    return {
        "case": n,
        "kind": "K",
        "route": route,
        "prompt": f"판정할 근거 {n}",
        "answer": "Y",
        "review": "previous",
        "id": "target",
        "required_checks": checks,
    }


def decision(n, flag=False):
    return {"case": n, "decision": "N", "flag": flag, "reason": "출시 미확인"}


def test_pool_is_blind_and_persistent_conflicts_survive_a_second_pass():
    tasks = [task(1), task(2, "sol", ["competing_ids"]), task(3), task(4, "sol")]
    first = [decision(3, True), decision(1)]
    pending = pool(tasks, first)
    assert [p["case"] for p in pending] == [2, 3, 4]
    assert all(set(t) == {"case", "kind", "prompt"} for t in pending)
    second = [decision(4, True), dict(decision(3), decision="Y"), decision(2)]
    batch = reconcile(iter(tasks), iter(first), iter(second))
    assert [t["needs_review"] for t in batch] == [False, True, False, True]
    assert batch[1]["required_checks"] == ["competing_ids"]
    assert [t["decision"] for t in batch] == ["N", "N", "Y", "N"]
    assert first[0]["decision"] == "N"


@pytest.mark.parametrize(
    "rows",
    [
        [],
        [decision(1), decision(1)],
        [decision(2)],
        [decision(True)],
        [dict(decision(1), flag="N")],
        [dict(decision(1), reason=" ")],
        [dict(decision(1), decision="Y?")],
    ],
)
def test_no_partial_or_invalid_answers(rows):
    with pytest.raises(ValueError):
        checked(rows, [1])


def test_bad_routing_or_missing_second_pass_fails_before_use():
    with pytest.raises(ValueError):
        checked([dict(decision(1), decision="CL")], [1], "CLSX")
    with pytest.raises(ValueError):
        pool([task(1, checks=["conflicting_years"])], [decision(1)])
    with pytest.raises(ValueError):
        pool([task(1), task(1, "sol")], [decision(1)])
    with pytest.raises(ValueError):
        reconcile([task(1)], [decision(1, True)], [])
    assert pool([task(1)], [decision(1)]) == []
    assert reconcile([task(1, "sol")], [], [decision(1)])[0]["case"] == 1


def test_detail_checks_separate_missing_evidence_from_catalog_matches():
    from tools.catalog.review_batch import detail_checks

    target = {"abv": 45.2}
    assert detail_checks({}, {"abv": None}, target=target) == []
    assert detail_checks({}, {"abv": 45.2}, target=target) == ["strength_reading"]
    assert detail_checks({"abv_percent": 43.2}, {"abv": 43.2}, target=target) == [
        "catalog_strength"
    ]
    assert detail_checks({"flags": ["abv_conflict"]}, {}) == ["abv_conflict"]
    assert detail_checks({}, {}, conflicts=["prior_metric"]) == ["prior_metric"]


def test_detail_comparison_preserves_component_assignment():
    from tools.catalog.review_batch import detail_checks

    s = {
        "rice_polishing_percent": {"koji": 50, "kake": 33},
        "barrel_counts": {"rye": 4, "bourbon": 3},
    }
    r = {
        "polishing": {"koji": 33, "kake": 50},
        "barrel_counts": {"bourbon": 4, "rye": 3},
    }
    assert detail_checks(s, r) == ["barrel_counts", "polishing_scope"]
    v = {"abv_min_percent": 14, "abv_max_percent": 15, "upper_exclusive": True}
    assert detail_checks(v, {"range": [14, 15]}, target={"abv": 15}) == [
        "catalog_strength"
    ]
    assert detail_checks(v, {"range": [14, 15]}, target={"abv": 14}) == []
    assert detail_checks(v, {"abv": 14.5}) == ["strength_range", "strength_reading"]
    with pytest.raises(ValueError):
        detail_checks(dict(v, abv_percent=14.5), {})


def test_sample_is_stratified_reproducible_and_input_order_independent():
    from tools.catalog.review_batch import sample_cases

    cases = [
        {"case": i, "category": "wine" if i < 22 else "sake"} for i in range(1, 25)
    ]
    picked = sample_cases(cases, seed="job")
    assert picked == sample_cases(reversed(cases), seed="job")
    assert len(picked) == 4 and sum(n >= 22 for n in picked) == 1
    assert sample_cases(cases[:21], seed="job") == {n for n in picked if n < 22}
    assert sample_cases(cases, percent=0) == set()
    assert len(sample_cases(cases, percent=100)) == 24
    for percent in (-1, 101, True, 0.1):
        with pytest.raises(ValueError):
            sample_cases(cases, percent=percent)
    with pytest.raises(ValueError):
        sample_cases(cases + cases[:1])


def test_unresolved_release_metrics_cannot_be_cleared_by_an_identity_vote():
    from tools.catalog.review_batch import detail_checks, identity_holds

    s = {
        "abv_min_percent": 14,
        "abv_max_percent": 15,
        "upper_exclusive": True,
        "sake_meter_value": 1,
    }
    t = {"abv": 14.7, "prior": [{"sake_meter_value": -3}]}
    assert identity_holds(s, t) == ["sake_meter_value"]
    assert detail_checks(s, {"range": [14, 15]}, target=t) == ["sake_meter_value"]
    assert identity_holds(s, {"abv": 15}) == ["catalog_strength"]
    assert identity_holds({"abv_percent": 14}, {"abv": 15}) == ["catalog_strength"]
    assert identity_holds(
        {"flags": ["variable_bottling"], "release_average": 49}, {"abv": 49}
    ) == ["missing_bottling"]
    for key in ("abv_min_percent", "abv_max_percent"):
        with pytest.raises(ValueError, match="strength range"):
            detail_checks({key: 15}, {})


def test_compare_prior_metrics_only_with_the_same_scope():
    from tools.catalog.review_batch import prior_checks

    src = {"rice_polishing_percent": {"koji": 50, "kake": 55}, "acidity": 1.5}
    assert (
        prior_checks(
            src, [{"rice_polishing_percent": 50}, {"rice_by_use": {"koji": 50}}]
        )
        == []
    )
    assert prior_checks(
        src, [{"rice_polishing_by_role": {"koji": 55, "kake": 50}, "acidity": 1.3}]
    ) == ["acidity", "prior_polishing"]


@pytest.mark.parametrize(
    "left, right",
    [
        (("침용", "포도", "약 24ºC"), ("발효", "포도", "약 24℃")),
        (("침용", "포도", "23~25℃"), ("발효", "포도", "23–25°C")),
        (("말로락틱 발효", "원액", "약 5~10일"), ("발효 후 침용", "원액", "5-10일")),
        (("오크 숙성", "샤르도네", "3개월"), ("오크 숙성", "전체 블렌드", "3개월")),
    ],
)
def test_same_quantity_applied_to_another_step_or_subject(left, right):
    common = {"facts": ["maceration", "fermentation"], "value": "발효와 침용"}
    a = dict(common, bindings=[left], value=left[2])
    b = dict(common, bindings=[right], value=right[2])
    assert "quantity_scope" in process_differences(a, b)


def test_bindings_preserve_multiple_stages_and_do_not_infer_missing_scopes():
    shared = {"facts": ["숙성"], "value": "통 18개월, 병 18개월"}
    cask = ("숙성", "통", "18개월")
    bottle = ("숙성", "병", "18개월")
    a = dict(shared, bindings=[cask, bottle])
    assert process_differences(a, dict(shared, bindings=[bottle, cask])) == []
    assert process_differences(a, shared) == []
    assert process_differences(a, dict(shared, bindings=[cask])) == ["quantity_scope"]
    before = {
        "facts": ["침용"],
        "value": "2~3일",
        "bindings": [("발효 전", "포도즙", "2~3일")],
    }
    after = {
        "facts": ["침용"],
        "value": "10일",
        "bindings": [("발효 후", "와인", "10일")],
    }
    assert process_differences(before, after) == ["quantities"]
    with pytest.raises(ValueError):
        process_differences(a, dict(shared, bindings=[("숙성", "병", "18")]))
