import json
from itertools import permutations

import pytest

from tools.catalog.field_rules import grape_evidence as grapes
from tools.catalog.field_rules import triage
from tools.catalog.field_rules.research_history import History, add_result

LIST, SHARES = grapes.LIST, grapes.SHARES
VOCAB = {"merlot", "syrah", "macabeo", "sangiovese", "colorino"}
BLEND = {"merlot": 80, "syrah": 20}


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
        LIST: [],
        SHARES: {},
        "production_process_keys": [],
        "ingredient_keys": [],
        "abv_percent": 12,
    }
    vintage = dict(product, id="v", publish_status="vintage", wine_item_id="p", vintage_year=2020)
    return {"p": {**product, **changes}, "v": vintage}


def claim(key="a", shares=BLEND, year=None, **changes):
    return {
        "id": "p",
        "evidence_id": key,
        "scope": "vintage" if year else "product",
        "vintage_year": year,
        "verified": True,
        "complete_grape_list": True,
        LIST: list(shares),
        SHARES: shares,
        **changes,
    }


def run(*claims, items=None, reviews=(), **kwargs):
    return {
        (r["vintage_year"], r["field"]): r
        for r in grapes.decisions(items or catalog(), claims, reviews, vocab=VOCAB, **kwargs)
    }


def test_confirmed_blend_respects_an_explicit_negative_verification_flag():
    item = catalog()["p"]
    h = History()
    add_result(h, item, {"field": LIST, "value": ["merlot"], "complete_grape_list": True,
                         "result": "confirmed", "scope": "product", "verified": False}, "archive")
    assert not h.blends[0]["verified"]
    assert "proposal" not in run(*h.blends, history={"p": h})[None, LIST]


def test_partial_grape_membership_does_not_supply_shares_or_override_an_edition():
    part = claim(shares={"merlot": 40}, complete_grape_list=False)
    row = run(part)[None, LIST]
    assert row["partial_evidence_ids"] == ["a"] and "proposal" not in row
    assert "partial_evidence_ids" not in run(part)[None, SHARES]
    assert "partial_evidence_ids" not in run(part, claim("v", year=2020))[None, LIST]
    fake = dict(part, evidence_id="prior_123", scope="unscoped", verified=False)
    assert "comparison_only_ids" not in run(fake)[None, LIST]
    h = History()
    add_result(h, catalog()["p"], {"field": LIST, "value": ["merlot"], "result": "confirmed"}, "archive")
    prior = run(*h.blends, history={"p": h})[None, LIST]
    assert prior["comparison_only_ids"] and "proposal" not in prior


def defer(row):
    return {
        **{k: row[k] for k in ("id", "field", "vintage_year", "basis")},
        "result": "deferred",
        "reason_key": "source_conflict",
        "next_evidence": "label",
    }


def test_conflicting_ratios_do_not_erase_full_list_or_follow_majority():
    claims = [claim(), claim("b", {"syrah": 80, "merlot": 20}), claim("c")]
    expected = run(*claims)
    for ordered in permutations(claims):
        assert run(*ordered, ordered[0]) == expected
    assert expected[None, LIST]["proposal"] == {LIST: ["merlot", "syrah"]}
    ratio = expected[None, SHARES]
    assert ratio["state"] == "review" and "conflicting_shares" in ratio["reasons"]
    confirmed = dict(defer(ratio), result="confirmed", value=BLEND)
    assert "unsupported_confirmation" in run(*claims, reviews=[confirmed])[None, SHARES]["reasons"]
    with pytest.raises(ValueError, match="Changed"):
        run(claim(), claim(shares={"merlot": 100}))


@pytest.mark.parametrize(
    "shares,reason",
    [
        ({"merlot": 90, "syrah": 30}, "over_total"),
        ({"merlot": [80, 90], "syrah": [25, 30]}, "over_total"),
        ({"merlot": [30, 50], "syrah": [20, 40]}, "incomplete_total"),
        ({"merlot": 20, "syrah": 40}, "incomplete_total"),
        ({"merlot": 0}, "invalid_share"),
        ({"merlot": True}, "invalid_share"),
        ({"merlot": [60, 40]}, "invalid_share"),
        ({"merlot": "100"}, "invalid_share"),
    ],
)
def test_suspect_amounts_never_become_proposals(shares, reason):
    row = run(claim(shares=shares))[None, SHARES]
    assert row["state"] == "review" and reason in row["reasons"] and "proposal" not in row


def test_no_room_and_unlisted_grapes():
    row = run(claim(shares={"merlot": 100}, grape_variety_keys=["merlot", "syrah"]))
    assert "no_room" in row[None, SHARES]["reasons"]
    row = run(claim(grape_variety_keys=["merlot"]))
    assert "unlisted_grape" in row[None, LIST]["reasons"]
    assert all(r["state"] == "review" for r in row.values())


@pytest.mark.parametrize(
    "shares", [{"merlot": [65, 90], "syrah": [15, 30]}, {"sangiovese": 98.3, "colorino": 1.7}]
)
def test_preserves_ranges_and_decimal_proportions(shares):
    assert run(claim(shares=shares))[None, SHARES]["proposal"] == {SHARES: shares}


def test_compatible_ranges_are_not_averaged_or_intersected():
    row = run(claim(), claim("b", {"merlot": [60, 90], "syrah": [15, 45]}))[None, SHARES]
    assert "different_precision" in row["reasons"] and "proposal" not in row


def test_new_precision_is_reviewed_but_only_incompatible_shares_are_held():
    items = catalog(grape_variety_keys=list(BLEND), grape_shares=BLEND)
    for shares in ({"merlot": [75, 85], "syrah": [15, 25]}, {"merlot": 50, "syrah": 50}):
        row = run(claim(shares=shares), items=items)[None, SHARES]
        assert row["state"] == "review" and "proposal" not in row
        held = list(triage.fit_holds(items, [("grape", [row])], []))
        if shares["merlot"] == 50:
            assert held[0]["proposal"] == {"fit_review_fields": [SHARES]}
        else:
            assert not held


def test_overlapping_ranges_must_still_allow_one_hundred_percent():
    old = {"merlot": [80, 90], "syrah": [5, 12], "colorino": [5, 12]}
    new = {"merlot": [70, 80], "syrah": [12, 18], "colorino": [10, 14]}
    items = catalog(grape_variety_keys=list(old), grape_shares=old)
    row = run(claim(shares=new), items=items)[None, SHARES]
    assert "conflicting_shares" in row["reasons"]
    assert list(triage.fit_holds(items, [("grape", [row])], []))


def test_aliases_are_checked_before_canonicalization():
    a = claim(shares={"shiraz": [100, 100]})
    b = claim(shares={"syrah": 100})
    assert run(a, b) == run(b)
    assert run(claim(shares={"viura": 100}))[None, SHARES]["state"] == "review"
    conflict = run(claim(shares={"shiraz": 50, "syrah": 50}))
    assert "duplicate_grape" in conflict[None, LIST]["reasons"]
    assert "duplicate_share" in conflict[None, SHARES]["reasons"]
    assert run(claim(shares={"not_a_grape": 100}))[None, SHARES]["state"] == "review"


@pytest.mark.parametrize("left,right,conflict", [
    (65, 60, True), ([51, 60], [50, 55], True), (70, 30, False), (50, 20, False),
])
def test_disjoint_partial_readings_still_have_to_fit_one_bottle(left, right, conflict):
    a = claim(shares={"merlot": left}, complete_grape_list=False)
    b = claim("b", {"syrah": right}, complete_grape_list=False)
    result = run(a, b)[None, SHARES]
    assert result["state"] == "review" and "proposal" not in result
    assert ("conflicting_shares" in result["reasons"]) == conflict
    full = claim("names", {}, grape_variety_keys=["merlot", "syrah"])
    if left == 50:
        assert "conflicting_shares" in run(a, b, full)[None, SHARES]["reasons"]


def test_partial_disclosures_never_become_a_full_blend_by_addition_or_guessing():
    a = claim(shares={"merlot": 80}, complete_grape_list=False)
    b = claim("b", {"syrah": 20}, complete_grape_list=False)
    decisions = run(a, b)
    assert all(r["state"] == "review" for r in decisions.values())
    assert "partial_shares" in decisions[None, SHARES]["reasons"]
    assert "incomplete_total" not in decisions[None, SHARES]["reasons"]
    assert run(claim(shares={"merlot": 100}, complete_grape_list=False))[None, LIST]["state"] == "review"
    only = run(claim(shares={}, grape_variety_keys=["merlot"]))
    assert set(only) == {(None, LIST)}
    names = {"grape_variety_keys": ["merlot", "syrah"]}
    partial = run(claim(shares={"merlot": 80}, **names), claim("b", {"syrah": 20}, **names))
    assert partial[None, LIST]["state"] == "candidate"
    assert partial[None, SHARES]["state"] == "review"
    assert run(a, claim("all"))[None, SHARES]["state"] == "candidate"
    assert run(a, claim("other", {"syrah": 100}))[None, LIST]["state"] == "review"


@pytest.mark.parametrize(
    "meta",
    [
        {"scope": "unscoped"},
        {"verified": False},
        {"scope": "release"},
        {"ml": 750},
        {"release": "batch2"},
        {"market": "US"},
    ],
)
def test_restricted_claims_do_not_become_general(meta):
    assert all(r["state"] == "review" for r in run(claim(**meta)).values())


def test_no_vintage_fallback_and_no_cross_year_ratio_conflict():
    first = claim("old", year=2020)
    other = claim("new", {"merlot": 20, "syrah": 80}, year=2021)
    results = run(first, other)
    assert len(results) == 4 and results[2020, SHARES]["target_id"] == "v"
    assert results[2020, SHARES]["proposal"] == {SHARES: BLEND}
    assert results[2021, SHARES]["target_id"] is None
    assert "no_catalog_vintage" in results[2021, SHARES]["reasons"]
    common = run(first, other, claim())
    assert common[None, LIST]["state"] == "candidate"
    assert "different_vintage_shares" in common[None, SHARES]["reasons"]
    items = catalog()
    items["v2"] = dict(items["v"], id="v2")
    with pytest.raises(ValueError, match="Ambiguous"):
        run(first, items=items)


def test_existing_catalog_and_identity_are_never_overwritten():
    items = catalog(grape_variety_keys=["syrah", "merlot"], grape_shares=BLEND)
    assert all(r["state"] == "consistent" for r in run(claim(), items=items).values())
    items["p"][LIST] = ["merlot"]
    results = run(claim(), items=items)
    assert all(r["state"] == "review" for r in results.values())
    assert "catalog_list_difference" in results[None, LIST]["reasons"]
    assert all(
        "identity_unresolved" in r["reasons"]
        for r in run(claim(year=2020), problems={"p": {"I8": []}}).values()
    )


def test_c4_survives_old_checked_and_does_not_dispatch():
    items = catalog(grape_variety_keys=list(BLEND), grape_shares={"merlot": 90, "syrah": 30})
    history = History(checked={SHARES: "prior"})
    problems = {"p": {"C4": ["120%"]}}
    result = run(items=items, history={"p": history}, problems=problems)
    assert "over_total" in result[None, SHARES]["reasons"]
    row = triage.classify(items["p"], problems["p"], history, blends=result.values())
    assert row["fields"][SHARES]["route"] == "internal" and not list(triage.dispatch([row]))
    history.held[SHARES] = ("prior", "release label")
    result = run(items=items, history={"p": history}, problems=problems)
    assert result[None, SHARES]["state"] == "held"


def test_replay_after_confirmed_fill_preserves_scope_and_reopens_new_evidence():
    first = run(claim())
    reviews = [dict(defer(row), result="confirmed", value=row["proposal"][row["field"]])
               for row in first.values()]
    filled = catalog(grape_variety_keys=list(BLEND), grape_shares=BLEND)
    done = run(claim(), items=filled, reviews=reviews)
    assert all(row["state"] == "consistent" and "proposal" not in row for row in done.values())
    changed = run(claim(), claim("extra"), items=filled, reviews=reviews)
    assert all("new_evidence" in row["reasons"] for row in changed.values())
    filled["p"][SHARES] = {"merlot": 50, "syrah": 50}
    assert "conflicting_shares" in run(claim(), items=filled, reviews=reviews)[None, SHARES]["reasons"]


def test_review_is_bound_to_field_scope_and_current_evidence():
    v = claim("v", year=2020)
    a = claim()
    hold = defer(run(a, v)[None, SHARES])
    held = run(a, v, reviews=[hold])
    assert held[None, SHARES]["state"] == "held"
    assert held[None, LIST]["state"] == held[2020, SHARES]["state"] == "candidate"
    new = claim("new")
    changed = run(a, v, new, reviews=[hold])[None, SHARES]
    assert "new_evidence" in changed["reasons"] and "proposal" not in changed
    confirm = dict(defer(changed), result="confirmed", value=BLEND)
    assert run(a, v, new, reviews=[hold, confirm])[None, SHARES]["state"] == "candidate"
    assert run(a, reviews=[defer(run(a)[None, LIST])])[None, SHARES]["state"] == "review"


def test_previous_partial_or_base_year_claim_does_not_clear_product(tmp_path):
    items = catalog()
    h = History()
    add_result(
        h,
        items["p"],
        {
            "field": LIST,
            "result": "confirmed",
            "scope": "product",
            "findings": {LIST: ["merlot"], "complete_grape_list": False},
        },
        "x",
    )
    add_result(
        h, items["p"], {"field": SHARES, "result": "confirmed", "base_year": 2020, "value": BLEND}, "y"
    )
    assert LIST not in h.checked and "merlot" not in h.checked
    assert all(r["state"] == "review" for r in grapes.screen(items, tmp_path, {"p": h}, {}, VOCAB))


def test_job_reader_preserves_old_review_and_rejects_duplicate_json_keys(tmp_path):
    job = tmp_path / "2026-12-23_new_grape_evidence"
    job.mkdir()
    path = job / "inputs.jsonl"
    path.write_text(json.dumps(claim()))
    items = catalog()
    first = grapes.screen(items, tmp_path, {}, {}, VOCAB)
    (job / "out_1.jsonl").write_text(json.dumps(defer(first[-1])))
    assert grapes.screen(items, tmp_path, {}, {}, VOCAB)[-1]["state"] == "held"
    path.write_text('{"grape_shares":{"merlot":70,"merlot":30}}')
    with pytest.raises(ValueError, match="Duplicate field"):
        grapes.screen(items, tmp_path, {}, {}, VOCAB)


def test_catalog_only_hold_retires_when_corrected_and_reopens_on_change():
    bad = catalog(grape_variety_keys=list(BLEND), grape_shares={"merlot": 90, "syrah": 30})
    hits = {"p": {"C4": ["120%"]}}
    hold = defer(run(items=bad, problems=hits)[None, SHARES])
    assert run(items=bad, problems=hits, reviews=[hold])[None, SHARES]["state"] == "held"
    fixed = catalog(grape_variety_keys=list(BLEND), grape_shares=BLEND)
    assert not run(items=fixed, reviews=[hold])
    bad["p"][SHARES]["merlot"] = 95
    assert "new_evidence" in run(items=bad, problems=hits, reviews=[hold])[None, SHARES]["reasons"]


def test_missing_vintage_reopens_only_when_its_row_exists():
    pending = [claim(year=2020), claim("b", year=2021)]
    items = catalog()
    holds = [defer(r) for r in run(*pending, items={"p": items["p"]}).values()]
    assert all(r["state"] == "held" for r in run(*pending, items={"p": items["p"]}, reviews=holds).values())
    resumed = run(*pending, items=items, reviews=holds)
    for field in (LIST, SHARES):
        assert resumed[2020, field]["state"] == "review"
        assert "new_evidence" in resumed[2020, field]["reasons"]
        assert resumed[2021, field]["state"] == "held"


def test_old_explicit_blend_and_restricted_scope(tmp_path):
    items = catalog()
    past = {
        "field": LIST,
        "result": "confirmed",
        "scope": "product",
        "findings": {
            LIST: ["merlot"],
            "complete_grape_list": True,
            "grape_blend": [{"grape": "merlot", "percent": 100}],
        },
    }
    h = History()
    add_result(h, items["p"], past, "page")
    names, shares = grapes.screen(items, tmp_path, {"p": h}, {}, VOCAB)
    assert names["proposal"] == shares["requires"] == {LIST: ["merlot"]}
    assert shares["proposal"] == {SHARES: {"merlot": 100}}
    limited = History()
    add_result(limited, items["p"], dict(past, market="US", ml=750), "label")
    for row in grapes.screen(items, tmp_path, {"p": limited}, {}, VOCAB):
        assert row["state"] == "review"
        assert row["observations"][0]["market"] == "US"
        assert row["observations"][0]["ml"] == 750


def test_bad_total_alone_cannot_supply_a_list_without_a_separate_valid_claim():
    bad = claim(shares={"merlot": 80, "syrah": 40})
    assert all(r["state"] == "review" for r in run(bad).values())
    separate = claim("list", {}, grape_variety_keys=["merlot", "syrah"])
    result = run(bad, separate)
    assert result[None, LIST]["state"] == "candidate"
    assert result[None, SHARES]["state"] == "review"


def test_yearly_list_blocks_incompatible_general_list_but_not_the_reverse():
    out = run(claim(), claim("other", {"macabeo": 100}, year=2020))
    assert "different_vintage_list" in out[None, LIST]["reasons"]
    assert out[None, SHARES]["state"] == "review"
    assert out[2020, SHARES]["state"] == "candidate"
