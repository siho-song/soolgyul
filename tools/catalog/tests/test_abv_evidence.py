from itertools import permutations

import pytest

from tools.catalog.field_rules import abv_evidence as abv
from tools.catalog.field_rules import triage
from tools.catalog.field_rules.research_history import History, add_result
from tools.catalog.normalization.abv import parse_abv


def catalog(**changes):
    product = {
        "id": "p",
        "category": "wine",
        "publish_status": "published",
        "wine_item_id": None,
        "vintage_year": None,
        "name_en": "Wine",
        "name_ko": "와인",
        "style_key": "red_wine",
        "country_code": "FR",
        "producer_key": "maker",
        "region_key": "region",
        "grape_variety_keys": ["merlot"],
        "grape_shares": {},
        "production_process_keys": [],
        "ingredient_keys": [],
        "abv_percent": None,
    }
    product.update(changes)
    return {
        "p": product,
        "v": dict(
            product, id="v", publish_status="vintage", wine_item_id="p", vintage_year=2020, abv_percent=None
        ),
    }


def reading(key, value="13%", year=None, **changes):
    row = {
        "evidence_id": key,
        "id": "p",
        "scope": "vintage" if year else "product",
        "vintage_year": year,
        "verified": True,
        **parse_abv(value),
    }
    return {**row, **changes}


def run(data, items=None, holds=(), **kwargs):
    return list(abv.decisions(items or catalog(), data, holds, **kwargs))


def test_archived_sheet_keeps_vintage_and_does_not_upgrade_verification():
    source = reading("old", year=2020, id="v", case=2, verified=False)
    parent, row = run([source])
    assert not parent["observations"] and "proposal" not in parent
    assert (row["id"], row["target_id"], row["vintage_year"]) == ("p", "v", 2020)
    assert "proposal" not in row
    assert source["id"] == "v"
    for change in ({"case": True}, {"case": 0}, {"verified": True}, {"vintage_year": 2019},
                   {"scope": "product", "vintage_year": None}, {"extra": 1}):
        with pytest.raises(ValueError):
            run([{**source, **change}])


def defer(row):
    return {
        "id": row["id"],
        "vintage_year": row["vintage_year"],
        "field": "abv_percent",
        "result": "deferred",
        "reason_key": "source_conflict",
        "next_evidence": "label",
        "basis": row["basis"],
    }


def test_new_import_label_reopens_review_but_repeated_references_do_not():
    h = History(strength_checks={"label_difference"}, label_abv={"L-2": 14, "L-1": 14})
    history = {"p": h}
    data = [reading("a")]
    (row,) = run(data, history=history)
    assert row["state"] == "review" and "proposal" not in row
    holds = [defer(row)]
    h.label_abv = {"L-1": 14, "L-2": 14}
    assert run(data, history=history, holds=holds)[0]["state"] == "held"
    h.label_abv["L-3"] = 14
    (updated,) = run(data, history=history, holds=holds)
    assert updated["state"] == "review" and "new_evidence" in updated["reasons"]


def test_permutation_preserves_each_independent_claim_and_no_majority_wins():
    claims = [reading("a", "13%"), reading("b", "14%"), reading("c", "13%")]
    expected = run(claims)
    for ordered in permutations(claims):
        assert run([*ordered, ordered[0]]) == expected
    (row,) = expected
    assert len(row["observations"]) == 3 and "proposal" not in row
    assert row["state"] == "review" and "conflicting_values" in row["reasons"]
    with pytest.raises(ValueError, match="Changed"):
        run([*claims, reading("b", "13%")])


def test_unscoped_only_verified_bottling_and_market_do_not_clear_product():
    for meta in [
        {"scope": "unscoped"},
        {"scope": "release"},
        {"verified": False},
        {"market": "GB"},
        {"release": "batch-2"},
        {"ml": 750},
    ]:
        (row,) = run([reading("one", **meta)])
        assert row["state"] == "review" and "proposal" not in row
    (stable,) = run([reading("one"), reading("two", ml=750)])
    assert stable["proposal"] == {"abv_percent": 13}
    (split,) = run([reading("one"), reading("two", "14%", ml=1500)])
    assert split["state"] == "review"


@pytest.mark.parametrize("category", ["whisky", "sake", "korean_traditional"])
def test_dated_nonwine_product_is_not_a_wine_vintage(category):
    item = catalog(category=category, vintage_year=2020, abv_percent=43)["p"]
    data = [reading("batch", "40%", scope="release", release="2020", verified=False)]
    (row,) = run(data, {"p": item})
    assert row["target_id"] == "p" and row["vintage_year"] is None
    assert row["state"] == "review" and "conflicting_values" in row["reasons"]
    assert "proposal" not in row
    (updated,) = run(data, {"p": dict(item, vintage_year=2021)}, holds=[defer(row)])
    assert "new_evidence" in updated["reasons"]
    with pytest.raises(ValueError, match="Invalid vintage"):
        run([reading("year", "40%", 2020)], {"p": item})


def test_dated_wine_cannot_stand_in_for_an_undated_parent():
    with pytest.raises(ValueError, match="Expected a product ID"):
        run([reading("wine")], catalog(vintage_year=2020))


def test_whisky_cask_number_is_preserved_without_approving_a_common_value():
    items = {"p": catalog(category="whisky", vintage_year=2013)["p"]}
    release = "W&M619 2013-26 #709"
    (row,) = run([reading("cask", "50%", scope="release", release=release)], items)
    assert row["observations"][0]["release"] == release
    assert row["state"] == "review" and "proposal" not in row


def test_only_exact_vintage_can_receive_its_own_proposal():
    product, older, newer = run([reading("v", year=2020), reading("other", "14%", 2021)])
    assert product["state"] == "review" and not product["observations"]
    assert older["target_id"] == "v" and older["proposal"] == {"abv_percent": 13}
    assert newer["target_id"] is None and "proposal" not in newer
    assert "conflicting_values" not in older["reasons"] + newer["reasons"]
    common, vintage = run([reading("product"), reading("year", "14%", 2020)])
    assert "different_vintage_value" in common["reasons"]
    assert vintage["proposal"] == {"abv_percent": 14}
    assert "proposal" not in common


def test_existing_value_is_never_a_write_and_precise_points_are_not_synthesized():
    (same,) = run([reading("one")], catalog(abv_percent=13))
    assert same["state"] == "consistent" and "proposal" not in same
    (row,) = run([reading("one", "12–14%")])
    assert row["proposal"] == {"abv_min_percent": 12, "abv_max_percent": 14}
    for readings in [
        [reading("a"), reading("b", "12–14%")],
        [reading("a", "12–14%"), reading("b", "13–15%")],
    ]:
        (mixed,) = run(readings)
        assert "different_precision" in mixed["reasons"] and "proposal" not in mixed
    for item in [
        catalog(abv_percent=14),
        catalog(abv_percent=13, abv_needs_review=True),
        catalog(abv_min_percent=12, abv_max_percent=14),
        catalog(abv_max_percent=14),
    ]:
        (result,) = run([reading("claim")], item)
        assert result["state"] == "review" and "proposal" not in result
    (zero,) = run([reading("zero", "0%")])
    assert zero["proposal"] == {"abv_percent": 0}
    assert run([reading("high", "85%")])[0]["state"] == "review"


def test_open_upper_end_preserves_precision_without_exporting_a_closed_range():
    data = [reading("range", "16~17%", upper_exclusive=True)]
    (empty,) = run(data)
    assert empty["state"] == "review" and "proposal" not in empty
    assert empty["observations"][0]["upper_exclusive"] is True
    assert "exclusive_upper_bound" in empty["reasons"]
    for point in (16, 16.5, 16.99):
        (compatible,) = run(data, catalog(abv_percent=point))
        assert "different_precision" in compatible["reasons"]
        assert "conflicting_values" not in compatible["reasons"]
    (boundary,) = run(data, catalog(abv_percent=17))
    assert "conflicting_values" in boundary["reasons"]
    (closed,) = run([reading("range", "16~17%")], catalog(abv_percent=17))
    assert "conflicting_values" not in closed["reasons"]
    assert boundary["basis"] != closed["basis"]
    for value, flag in (("16%", True), ("16~17%", 1), ("16~17%", "false")):
        with pytest.raises(ValueError, match="exclusive"):
            run([reading("bad", value, upper_exclusive=flag)])


def test_vintage_open_boundary_cannot_confirm_a_closed_product_range():
    common, year = run([reading("product", "15-16%"), reading("release", "15-16%", 2020, upper_exclusive=True)])
    assert "different_vintage_value" in common["reasons"] and "proposal" not in common
    assert "exclusive_upper_bound" in year["reasons"] and "proposal" not in year


def test_historical_open_upper_bound_is_not_reused_as_a_closed_range():
    items = catalog()
    history = History()
    prior = dict(parse_abv("15-16%"), upper_exclusive=True)
    add_result(history, items["p"], dict(field="multi_field_research", result="confirmed", findings=prior), "old")
    assert "abv_percent" not in history.checked
    for point, conflict in [("15.5%", False), ("16%", True)]:
        [row] = run([reading("new", point)], items, history={"p": history})
        assert row["state"] == "review" and "exclusive_upper_bound" in row["reasons"]
        assert ("conflicting_values" in row["reasons"]) == conflict
    add_result(history, items["p"], dict(field="abv_percent", result="confirmed", value=16), "next")
    assert "abv_percent" in history.conflicts


def test_hold_is_scoped_to_the_exact_evidence_and_target():
    data = [reading("one", year=2020), reading("two", "14%", 2020), reading("newer", "12%", 2021)]
    holds = [defer(r) for r in run(data)]
    baseline = run(data, holds=holds)
    assert {r["state"] for r in baseline} == {"held"}
    assert run([*reversed(data), data[0]], holds=reversed(holds)) == baseline
    revised = run([*data, reading("extra", year=2020)], holds=holds)
    assert revised[0] == baseline[0] and revised[2] == baseline[2]
    assert revised[1]["state"] == "review" and "new_evidence" in revised[1]["reasons"]
    items = catalog()
    items["v"]["abv_percent"] = 13
    assert run(data, items, holds)[1]["state"] == "review"
    items["w"] = dict(items["v"], id="w", vintage_year=2021)
    assert run(data, items, holds)[2]["state"] == "review"
    items["w"]["vintage_year"] = 2020
    with pytest.raises(ValueError, match="Ambiguous"):
        run(data, items, holds)


@pytest.mark.parametrize(
    "changes",
    [
        {"id": "v"},
        {"id": "unknown"},
        {"vintage_year": True},
        {"vintage_year": 2020},
        {"scope": "vintage"},
        {"scope": "invalid"},
        {"release": "https://example.invalid/#123"},
        {"release": "& #"},
        {"release": "batch\n#123"},
        {"ml": 0},
        {"market": "GBR"},
        {"evidence_id": "https://example.invalid"},
        {"source_url": "private"},
        {"verified": "true"},
        {"abv_percent": True},
        {"abv_percent": float("nan")},
        {"abv_min_percent": 12},
        {"abv_percent": -1},
    ],
)
def test_invalid_claims_never_lose_their_restrictions(changes):
    with pytest.raises(ValueError):
        run([{**reading("one"), **changes}])


def test_evidence_across_jobs_survives_restart_and_never_becomes_external_work(tmp_path):
    job = tmp_path / "first_abv_evidence"
    job.mkdir()
    items = catalog(grape_variety_keys=[])
    claims = [reading("one"), reading("two", "14%")]
    triage.write_rows(job / "inputs.jsonl", claims)
    (first,) = abv.screen(items, tmp_path, {}, {})
    triage.write_rows(job / "out_1.jsonl", [defer(first)])
    (held,) = abv.screen(items, tmp_path, {}, {})
    assert held["state"] == "held"
    later = tmp_path / "later_abv_evidence"
    later.mkdir()
    triage.write_rows(later / "inputs.jsonl", [reading("three")])
    (updated,) = abv.screen(items, tmp_path, {}, {})
    assert updated["state"] == "review" and len(updated["observations"]) == 3
    for state, route in [(held, "held"), (updated, "internal")]:
        decision = triage.classify(items["p"], {}, History(checked={"abv_percent": "old"}), strength=state)
        task = triage.assignment(decision, items["p"])
        assert set(task["fields"]) == {"grape_variety_keys"}
        assert decision["fields"]["abv_percent"]["route"] == route
        assert bool(triage.strength_work([decision])) == (route == "internal")


def test_other_evidence_and_pending_identity_block_automatic_proposals():
    h = History()
    h.numeric["abv_percent"].add(14)
    assert run([reading("a")], history={"p": h})[0]["state"] == "review"
    pending = History(held={"abv_percent": ("check", "label")})
    assert run([reading("a")], history={"p": pending})[0]["state"] == "review"
    assert run([reading("a")], problems={"p": {"I8": ["duplicate"]}})[0]["state"] == "review"
    items = catalog(category="whisky", style_key="single_malt_whisky")
    assert run([reading("a", "40%")], items)[0]["proposal"] == {"abv_percent": 40}
    with pytest.raises(ValueError):
        run([reading("a", year=2020)], items)


def test_archived_year_and_market_do_not_leak_through_old_research_format():
    h = History()
    item = catalog()["p"]
    default = {"field": "abv_percent", "result": "confirmed", "review_only": True}
    add_result(
        h,
        item,
        dict(default, scope="archived_vintage", observed_vintage=2020, release_evidence={"abv_percent": 13}),
        "old",
    )
    assert not h.checked and not h.local
    add_result(h, item, dict(default, findings={"market": "GB", "abv_percent": 14}), "limited")
    assert not h.checked and h.local["abv_percent"] == "limited"
    add_result(h, item, dict(default, findings={"vintage_year": "unknown", "abv_percent": 15}), "uncertain")
    assert not h.checked


def test_new_historical_value_reopens_only_its_own_year_even_when_flags_do_not_change():
    h = History(imported_strengths={(2020, 13), (2020, 14), (None, 13)})
    data = [reading("year", year=2020), reading("next", year=2021)]
    first = run(data, history={"p": h})
    assert "vintage_only_value" not in first[0]["reasons"]
    assert "conflicting_values" in first[1]["reasons"]
    holds = [defer(r) for r in first]
    h.imported_strengths.add((2020, 15))
    rerun = run(data, holds=holds, history={"p": h})
    assert [r["state"] for r in rerun] == ["held", "review", "held"]
    assert "new_evidence" in rerun[1]["reasons"]
    assert "proposal" not in rerun[1]
    assert run(data, holds=[*holds, defer(rerun[1])], history={"p": h})[1]["state"] == "held"


def test_catalog_vintage_cannot_be_overruled_by_a_new_common_value():
    items = catalog()
    items["v"]["abv_percent"] = 14
    (result,) = run([reading("product")], items)
    assert "different_vintage_value" in result["reasons"] and "proposal" not in result


def test_new_common_observation_reopens_previous_hold_without_publishing():
    data = [reading("unscoped", scope="unscoped", verified=False)]
    previous = defer(run(data)[0])
    (row,) = run([*data, reading("verified")], holds=[previous])
    assert row["state"] == "review" and row["reasons"] == ["new_evidence"]
    assert "proposal" not in row
    with pytest.raises(ValueError, match="Invalid ABV review"):
        run(data, holds=[dict(previous, id="other")])
    with pytest.raises(ValueError, match="Conflicting"):
        run(data, holds=[previous, dict(previous, next_evidence="other")])


def test_old_check_cannot_suppress_current_review_flag():
    h = History(checked={"abv_percent": "old"}, pilot={"abv_percent": "confirmed"})
    decision = triage.classify(catalog(abv_percent=13, abv_needs_review=True)["p"], {}, h)
    assert decision["fields"]["abv_percent"]["route"] == "internal"
    assert not list(triage.dispatch([decision]))


def test_reviewer_can_close_a_recheck_only_against_new_consistent_proof():
    original = [reading("unknown", scope="unscoped", verified=False)]
    hold = defer(run(original)[0])
    data = [*original, reading("common")]
    (reopened,) = run(data, holds=[hold])
    confirmation = {
        "field": "abv_percent",
        "result": "confirmed",
        "basis": reopened["basis"],
        "id": "p",
        "vintage_year": None,
        "value": {"abv_percent": 13},
    }
    (approved,) = run(data, holds=[hold, confirmation])
    assert approved["state"] == "candidate" and approved["proposal"] == {"abv_percent": 13}
    filled = catalog(**approved["proposal"])
    (done,) = run(data, filled, holds=[hold, confirmation])
    assert done["state"] == "consistent" and "proposal" not in done
    assert run([*data, reading("later")], filled, holds=[confirmation])[0]["state"] == "review"
    wrong = dict(confirmation, value={"abv_percent": 12})
    (rejected,) = run(data, holds=[hold, wrong])
    assert rejected["state"] == "review" and "proposal" not in rejected
    new_data = [*data, reading("contradiction", "14%")]
    (conflict,) = run(new_data, holds=[confirmation, hold])
    assert "new_evidence" in conflict["reasons"] and "proposal" not in conflict
    tried_override = dict(confirmation, basis=conflict["basis"])
    (blocked,) = run(new_data, holds=[hold, confirmation, tried_override])
    assert blocked["state"] == "review" and "unsupported_confirmation" in blocked["reasons"]
    assert "proposal" not in blocked


def test_replaying_a_confirmed_vintage_range_preserves_parent_and_reopens_changes():
    data = [reading("year", "12-13%", year=2020)]
    items = catalog(abv_percent=12)
    parent, vintage = run(data, items)
    confirmation = dict(defer(vintage), result="confirmed", value=vintage["proposal"])
    items["v"].update(vintage["proposal"])
    again, done = run(data, items, holds=[confirmation])
    assert again == parent and done["state"] == "consistent"
    items["p"]["abv_percent"] = 13
    assert "new_evidence" in run(data, items, holds=[confirmation])[1]["reasons"]


def test_cannot_confirm_a_missing_vintage_or_promote_its_value_to_product():
    data = [reading("year", "13%", 2021)]
    for pending in run(data):
        confirm = {
            "id": "p",
            "field": "abv_percent",
            "result": "confirmed",
            "vintage_year": pending["vintage_year"],
            "value": {"abv_percent": 13},
            "basis": pending["basis"],
        }
        assert all(r["state"] == "review" and "proposal" not in r for r in run(data, holds=[confirm]))
