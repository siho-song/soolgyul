from collections import Counter

import pytest

from tools.catalog.field_rules import check, triage
from tools.catalog.field_rules.research_history import (
    History,
    _audit_holds,
    add_result,
    audit_basis,
    index_history,
)
from tools.catalog.field_rules.wine_screening import refine_leads, strength_signals
from tools.catalog.normalization.abv import AlcoholStrength, parse_abv


def bottle(**changes):
    row = {
        "id": "a",
        "category": "wine",
        "publish_status": "published",
        "wine_item_id": None,
        "vintage_year": None,
        "style_key": "red_wine",
        "name_en": "Wine",
        "name_ko": "와인",
        "producer_key": "maker",
        "abv_percent": 13,
        "country_code": "FR",
        "region_key": "fr_bordeaux",
        "grape_variety_keys": ["merlot"],
        "grape_shares": {},
        "production_process_keys": [],
        "ingredient_keys": [],
        "age_statement_years": None,
        "rice_polishing_percent": None,
    }
    return dict(row, **changes)


def decide(item, history=None, rules=None):
    return triage.classify(item, rules or {}, history or History())


def test_malformed_lists_do_not_break_batch_or_trigger_duplicate_collection(tmp_path, monkeypatch):
    monkeypatch.setattr(triage.dictionary_queue, "fit_links", lambda *_: {"unused": [], "styles": []})
    items = {
        "a": bottle(grape_variety_keys=1, grape_shares={"merlot": 100}),
        "b": bottle(id="b", category="whisky", style_key="single_malt_whisky", production_process_keys=[{}]),
        "c": bottle(id="c", category="sake", style_key="junmai", ingredient_keys=7),
        "d": bottle(id="d", production_process_keys=42),
        "e": bottle(id="e", grape_variety_keys=[]),
    }
    for uid, item in items.items():
        item["producer_key"] = "maker_" + uid
    vocab = check.Vocab.load()
    rules = triage.issues(items, vocab, 2026)
    decisions = {uid: decide(item, rules=rules.get(uid)) for uid, item in items.items()}
    assert all("C2" in decisions[k]["internal"] for k in "abcd")
    assert not any("missing_term" in row["issues"] for row in triage.dictionary_queue.build(items, tmp_path))
    assert not list(triage.making_evidence.decisions(items, [], vocab=vocab, problems=rules))
    assert audit_basis(items["b"], "cask_details")
    assert decisions["b"]["fields"]["cask_details"]["reason"] == "malformed_list"
    assert decisions["c"]["fields"]["rice_varieties"]["route"] == "internal"
    assert decisions["c"]["fields"]["rice_polishing_percent"]["route"] == "research"
    assert decisions["d"]["fields"]["oak_use"]["route"] == "internal"
    assert decisions["e"]["fields"]["grape_variety_keys"]["route"] == "research"


def test_legacy_rule_uses_alias_before_comparing_and_does_not_fill_ratios():
    row = bottle(grape_variety_keys=["lambrusco_di_sorbara"], grape_shares={"lambrusco": 100})
    shiraz = bottle(id="b", grape_variety_keys=["shiraz", "merlot"], grape_shares={"syrah": 97, "merlot": 3})
    errors = triage.issues({"a": row, "b": shiraz}, check.Vocab.load(), 2026)
    assert "C4" not in errors.get("a", {})
    assert not {"C4", "C6"}.intersection(errors.get("b", {}))
    assert "grape_shares" not in decide(bottle())["fields"]


def test_previously_checked_links_still_in_conflict_stay_visible_without_new_research():
    items = {
        "v": bottle(id="v", wine_item_id="p", publish_status="vintage", vintage_year=2020),
        "w": bottle(id="w", category="whisky", style_key="single_malt_whisky",
                    region_key="gb_county_antrim", country_code="IE"),
    }
    rules = triage.issues(items, check.Vocab.load(), 2026)
    previous = History(checked={"vintage_link": "series", "region": "label"})
    rows = [decide(item, previous, rules[uid]) for uid, item in items.items()]
    queue = {r["target_id"]: r for r in triage.review_queue.combine(items, rows, [], [], [], {})}
    for row, key, rule in zip(rows, ("vintage_link", "region"), ("C5", "N6")):
        uid = row["id"]
        field = queue[uid]["fields"][key]
        assert field["route"] == "internal" and field["previous"] == previous.checked[key]
        assert field["rules"][rule] == rules[uid][rule]
        assert key not in triage.assignment(row, items[uid])["fields"]
    assert queue["v"]["id"] == "p" and queue["v"]["vintage_year"] == 2020


def test_overflow_and_single_vintage_are_not_product_level_facts():
    row = bottle(
        grape_variety_keys=["merlot", "cabernet_franc"], grape_shares={"merlot": 90, "cabernet_franc": 30}
    )
    rules = triage.issues({"a": row}, check.Vocab.load(), 2026)["a"]
    assert "C4" in rules
    assert decide(row, rules=rules)["fields"]["grape_shares"]["reason"] == "missing_release_key"
    h = History()
    add_result(
        h,
        row,
        {"field": "grape_shares", "result": "confirmed", "vintage_year": 2021, "value": {"merlot": 100}},
        "ref",
    )
    assert not h.checked
    assert row["grape_shares"]["merlot"] == 90


def test_same_series_is_not_a_grape_list_or_a_different_parent():
    row = bottle(wine_item_id="b", vintage_year=2021, publish_status="vintage", grape_variety_keys=[])
    h = History()
    result = {
        "ids": ["a", "c"],
        "field": "vintage_link",
        "result": "confirmed",
        "review_only": True,
        "vintage_year": 2021,
        "finding": "series_only",
    }
    add_result(h, row, result, "wrong")
    assert not h.checked
    add_result(h, row, dict(result, ids=["a", "b"]), "right")
    fields = decide(row, h, {"C5": ["producer"]})["fields"]
    assert fields["vintage_link"]["previous"] == "right"
    assert fields["grape_variety_keys"]["route"] == "research"


def test_incomplete_claim_does_not_clear_list_or_apply_a_different_year():
    row = bottle(wine_item_id="b", vintage_year=2021, publish_status="vintage")
    h = History()
    for year in (None, 2020):
        add_result(
            h, row, {"field": "grape_variety_keys", "result": "confirmed", "vintage_year": year}, "wrong"
        )
    assert not h.checked
    claim = {"field": "grape_shares", "result": "confirmed", "vintage_year": 2021}
    add_result(h, row, dict(claim, value={"syrah": 20}), "partial")
    assert not h.differences and "grape_variety_keys" not in h.checked
    add_result(h, row, dict(claim, value={"syrah": 100}), "full")
    assert h.differences == {"missing": ["syrah"], "extra": ["merlot"]}
    assert decide(row, h)["route"] == "internal"


def test_held_share_is_not_retried_as_an_unversioned_list():
    row = bottle(grape_shares={"syrah": 50})
    h = History()
    add_result(h, row, {"field": "grape_shares", "result": "deferred", "next_evidence": "year"}, "ref")
    fields = decide(row, h, {"C4": ["extra"]})["fields"]
    assert fields["grape_variety_keys"]["route"] == "held"
    assert fields["grape_shares"]["next_evidence"] == "year"


def test_specific_hold_does_not_mask_other_fields_or_disclose_a_whole_row():
    row = bottle(abv_percent=None, grape_variety_keys=[])
    h = History()
    add_result(h, row, {"field": "abv_percent", "result": "deferred", "next_evidence": "label"}, "r1")
    fields = decide(row, h)["fields"]
    assert fields["abv_percent"]["route"] == "held"
    assert fields["grape_variety_keys"]["route"] == "research"
    add_result(h, row, {"field": "abv_percent", "result": "confirmed", "value": 13}, "r2")
    assert decide(row, h)["fields"]["abv_percent"]["previous"] == "r2"


@pytest.mark.parametrize("reason", ["identity_conflict", "maker_conflict", "identity_collision"])
def test_existing_values_do_not_hide_an_unresolved_identity(reason):
    row = bottle(category="korean_traditional", style_key="korean_fruit_wine", ingredient_keys=["grape"])
    assert decide(row)["route"] == "clear"
    history = History()
    add_result(
        history,
        row,
        {
            "field": "multi_field_research",
            "result": "deferred",
            "reason_key": reason,
            "next_evidence": "producer label",
        },
        "r1",
    )
    decision = decide(row, history)
    assert decision["route"] == "held"
    assert decision["fields"]["identity"]["previous"] == "r1"
    assert next(triage.review_log([decision]))["next_evidence"] == "producer label"
    assert not list(triage.dispatch([decision]))


def test_unscoped_hold_stays_visible_without_inventing_an_identity_conflict():
    row = bottle(category="korean_traditional", style_key="korean_fruit_wine", ingredient_keys=["grape"])
    history = History(held={"*": ("old", "full specification")})
    decision = decide(row, history)
    assert decision["route"] == "held" and decision["fields"] == {}
    assert decision["internal"]["unscoped_hold"]["previous"] == "old"
    assert not list(triage.dispatch([decision]))


def test_hold_for_a_present_field_stays_scoped_until_it_is_checked():
    row = bottle(production_process_keys=["oak_wood"])
    history = History(held={"grape_variety_keys": ("old", "blend sheet")})
    decision = decide(row, history)
    assert decision["fields"]["grape_variety_keys"]["route"] == "held"
    assert "identity" not in decision["fields"]
    history.checked["grape_variety_keys"] = "verified"
    assert decide(row, history)["route"] == "clear"


def test_edition_gap_in_a_tasting_note_does_not_block_the_product():
    row = bottle(category="sake", style_key="junmai", rice_polishing_percent=75)
    history = History()
    add_result(
        history,
        row,
        {
            "field": "multi_field_research",
            "result": "deferred",
            "investigated_fields": ["finish_tags", "palate_tags"],
            "reason_key": "missing_release_key",
            "next_evidence": "tasting note",
        },
        "r1",
    )
    assert set(history.held) == {"finish_tags", "palate_tags"}
    assert decide(row, history)["fields"]["rice_varieties"]["route"] == "research"
    add_result(
        history,
        row,
        {
            "field": "multi_field_research",
            "result": "deferred",
            "field_deferrals": [{"field": "finish_tags", "next_evidence": "note"}],
            "reason_key": "missing_release_key",
            "next_evidence": "note",
        },
        "r2",
    )
    assert set(history.held) == {"finish_tags", "palate_tags"}


def test_sample_flags_are_scoped_to_the_original_field_and_are_never_approvals(tmp_path):
    batch = tmp_path / "2026-12-24_unflagged_audit"
    batch.mkdir()
    item = bottle(
        category="whisky",
        style_key="single_malt_whisky",
        age_statement_years=12,
        production_process_keys=["ex_sherry_cask", "unpeated_malt", "cask_finishing"],
    )
    key = "cask_details"
    review = {
        "id": "a",
        "field": key,
        "review_only": True,
        "result": "deferred",
        "recheck": True,
        "next_evidence": "batch label",
        "basis": audit_basis(item, key),
    }
    path = batch / "out_1.jsonl"
    triage.write_rows(path, [review, {"id": "a", "field": "peat_details", "result": "confirmed"}])

    def screen(current):
        h = History(checked={key: "old"})
        _audit_holds({"a": current}, tmp_path, {"a": h})
        return decide(current, h)

    first = screen(item)
    assert first["route"] == "held" and set(first["fields"]) == {key}
    assert first["fields"][key]["next_evidence"] == "batch label"
    assert first == screen(dict(item, production_process_keys=item["production_process_keys"][::-1]))
    assert first == screen(
        dict(item, production_process_keys=["ex_sherry_cask", "peated_malt", "cask_finishing"])
    )
    assert screen(dict(item, producer_key="other"))["route"] == "clear"
    assert screen(dict(item, abv_percent=55))["route"] == "clear"
    assert (
        screen(dict(item, production_process_keys=item["production_process_keys"] + ["ex_bourbon_cask"]))[
            "route"
        ]
        == "clear"
    )
    triage.write_rows(path, [dict(review, result="confirmed")])
    with pytest.raises(ValueError, match="Invalid audit hold"):
        screen(item)


def test_sample_strength_review_never_sets_a_value_and_does_not_spread_to_other_fields(tmp_path):
    item = bottle(abv_percent=13.5, region_key=None)
    batch = tmp_path / "2026-12-24_unflagged_audit"
    batch.mkdir()
    key = "abv_percent"
    triage.write_rows(
        batch / "out_1.jsonl",
        [
            {
                "id": "a",
                "field": key,
                "review_only": True,
                "result": "deferred",
                "recheck": True,
                "next_evidence": "point or interval",
                "basis": audit_basis(item, key),
            }
        ],
    )
    h = History()
    _audit_holds({"a": item}, tmp_path, {"a": h})
    row = decide(item, h)
    assert row["fields"][key]["route"] == "held" and item[key] == 13.5
    assert triage.strength_work([row])[0]["checks"] == ["needs_review"]
    assert set(triage.assignment(row, item)["fields"]) == {"region"}


def test_duplicate_alias_or_unknown_term_is_dictionary_work():
    assert decide(bottle(), rules={"C3": ["repeated"], "C6": ["unknown"]})["route"] == "internal"


def test_peat_generic_wood_and_nas_are_distinct():
    row = bottle(
        category="whisky",
        style_key="single_malt_whisky",
        production_process_keys=["wooden_cask", "unpeated_malt"],
    )
    fields = decide(row)["fields"]
    assert fields["cask_details"]["route"] == "research"
    assert "peat_details" not in fields
    assert fields["age_statement_or_nas"]["route"] == "companion"
    h = History()
    add_result(
        h,
        row,
        {
            "field": "cask_details",
            "result": "deferred",
            "reason_key": "missing_release_key",
            "next_evidence": "batch",
        },
        "old",
    )
    row["production_process_keys"] = []
    assert decide(row, h)["fields"]["peat_details"]["next_evidence"] == "batch"


def test_rice_generic_input_is_not_a_variety_and_existing_text_is_checked_first():
    row = bottle(category="sake", style_key="junmai", ingredient_keys=["rice", "koji_starter"])
    assert decide(row)["fields"]["rice_varieties"]["route"] == "research"
    h = History()
    add_result(
        h,
        row,
        {
            "field": "multi_field_research",
            "result": "confirmed",
            "findings": {"ingredients": ["쌀"], "rice_polishing_percent": 45},
        },
        "r",
    )
    fields = decide(row, h)["fields"]
    assert fields["rice_polishing_percent"]["route"] == "previous"
    assert fields["rice_varieties"]["route"] == "internal"
    row["ingredient_keys"].append("rice_omachi")
    assert "rice_varieties" not in decide(row, h)["fields"]


def test_traditional_ingredient_details_and_applicable_process():
    row = bottle(category="korean_traditional", style_key="distilled_soju")
    h = History()
    add_result(
        h,
        row,
        {
            "field": "multi_field_research",
            "result": "confirmed",
            "findings": {"ingredient_keys": [], "ingredient_details": ["멥쌀"]},
        },
        "r",
    )
    fields = decide(row, h)["fields"]
    assert fields["ingredient_keys"]["route"] == "previous"
    assert "pasteurisation" not in fields
    assert fields["distillation_pressure"]["route"] == "companion"


def test_field_leads_and_confirmed_numeric_conflicts_have_separate_priorities():
    wine = bottle(grape_variety_keys=[])
    h = History()
    add_result(h, wine, {"field": "abv_percent", "result": "confirmed", "value": 15}, "conflicting")
    conflict = decide(wine, h)
    lead = decide(dict(wine, id="other"), History(leads={"grape_variety_keys"}))
    assert conflict["route"] == "conflict"
    tasks = list(triage.dispatch([lead, decide(bottle(id="unneeded")), conflict]))
    assert [r["id"] for r in tasks] == ["a", "other"]


def test_one_task_per_id_and_group_producers_with_equal_priority():
    decisions = [
        decide(bottle(id=k, producer_key=p, grape_variety_keys=[]))
        for k, p in [("x", "second"), ("y", "first"), ("z", "second")]
    ]
    ids = [t["id"] for t in triage.dispatch(decisions)]
    assert Counter(ids) == Counter(["x", "y", "z"])
    assert abs(ids.index("x") - ids.index("z")) == 1


def test_duplicate_inputs_are_rejected(tmp_path):
    (tmp_path / "inputs.jsonl").write_text('{"id":"a"}\n' * 2)
    with pytest.raises(ValueError, match="Duplicate input"):
        triage.read_inputs(tmp_path, tmp_path)


def test_empty_ingredient_list_does_not_clear_a_missing_ingredient():
    row = bottle(category="korean_traditional", style_key="takju")
    h = History()
    add_result(
        h,
        row,
        {
            "field": "multi_field_research",
            "result": "confirmed",
            "findings": {"ingredient_keys": [], "ingredient_details": [], "process_details": ["저온 발효"]},
        },
        "r",
    )
    assert decide(row, h)["fields"]["ingredient_keys"]["route"] == "research"


@pytest.mark.parametrize("evidence", [{"abv_percent": 34.23}, {"abv_percent": 39, "release": "export"}])
def test_precision_or_market_differences_are_not_escalated(evidence):
    row = bottle(abv_percent=34.2)
    h = History()
    add_result(h, row, {"field": "abv_percent", "result": "confirmed", "findings": evidence}, "r")
    assert decide(row, h)["fields"]["abv_percent"]["route"] == "internal"
    assert row["abv_percent"] == 34.2


def test_dispatch_excludes_holds_and_previously_checked_fields():
    row = bottle(abv_percent=None, region_key=None, grape_variety_keys=[])
    h = History(checked={"region": "r1"}, held={"abv_percent": ("r2", "label")})
    decision = decide(row, h)
    task = triage.assignment(decision, row)
    assert set(task["fields"]) == {"grape_variety_keys"}
    assert task["alongside"] == ["oak_use"]
    log = list(triage.review_log([decision]))
    assert {r["result"] for r in log} == {"reused", "deferred"}
    assert all(r["review_only"] for r in log)


def test_dictionary_queue_groups_by_distinct_term(tmp_path, monkeypatch):
    monkeypatch.setattr(triage.dictionary_queue, "fit_links", lambda *_: {"unused": [], "styles": []})
    items = {k: bottle(id=k, grape_variety_keys=["merlot", "unknown_term", "Unknown_Term"]) for k in "ab"}
    missing = [r for r in triage.dictionary_queue.build(items, tmp_path) if "missing_term" in r["issues"]]
    assert [(r["domain"], r["key"], r["item_ids"]) for r in missing] == [("grape", "unknown_term", ["a", "b"])]


def test_review_queue_keeps_alias_collisions_on_the_exact_vintage_and_prior_invalid_abv(tmp_path, monkeypatch):
    monkeypatch.setattr(triage.dictionary_queue, "fit_links", lambda *_: {"unused": [], "styles": []})
    items = {
        "a": bottle(abv_percent=97),
        "v": bottle(id="v", publish_status="vintage", wine_item_id="a", vintage_year=2022,
                    grape_variety_keys=["lambrusco_salamino", "lambrusco_di_sorbara"]),
        "b": bottle(id="b", producer_key="other", grape_variety_keys=["merlot", "merlot"]),
    }
    issues = triage.issues(items, check.Vocab.load(), 2026)
    rows = [decide(item, History(checked={"abv_percent": "prior"}), issues.get(i)) for i, item in items.items()]
    assert not list(triage.dispatch(rows))
    work = {r["target_id"]: r for r in triage.review_queue.combine(items, rows, [], [], [], {})}
    assert work["a"]["fields"] == {"abv_percent": {"route": "internal", "reason": "abv_review", "previous": "prior"}}
    assert work["v"]["id"] == "a" and work["v"]["vintage_year"] == 2022
    for uid in ("v", "b"):
        field = work[uid]["fields"]["grape_variety_keys"]
        assert field["route"] == "internal" and "C3" in field["rules"]
    collisions = [r for r in triage.dictionary_queue.build(items, tmp_path) if "alias_collisions" in r]
    assert len(collisions) == 1 and collisions[0]["key"] == "lambrusco"
    assert collisions[0]["alias_collisions"] == {"v": ["lambrusco_di_sorbara", "lambrusco_salamino"]}
    assert items["v"]["grape_variety_keys"] == ["lambrusco_salamino", "lambrusco_di_sorbara"]


def test_wrong_category_reaches_review_on_the_exact_field():
    item = bottle(category="whisky", style_key="single_malt_whisky", grape_variety_keys=["merlot"],
                  grape_shares={"merlot": 100}, rice_polishing_percent=45)
    rules = triage.issues({"a": item}, check.Vocab.load(), 2026)
    # The fixture also carries Bordeaux, a valid wine key in the wrong drink.
    assert set(rules["a"]["C2"]) == {"grape_variety_keys", "grape_shares", "rice_polishing_percent", "region_key"}


def test_sensory_profile_and_malformed_keys_reach_internal_review_without_hiding_other_tags(tmp_path, monkeypatch):
    items = {
        "a": bottle(category="whisky", style_key="single_malt_whisky", grape_variety_keys=[],
                    region_key="gb_islay", country_code="GB", production_process_keys=7),
        "b": bottle(id="b", producer_key="other", body=2),
    }
    path = tmp_path / "profiles.jsonl"
    triage.write_rows(path, [
        {"id": "a", "body": 2, "level_sources": {"body": 5}, "aroma_tags": [None, "new_term"],
         "palate_tags": [], "finish_tags": []},
        {"id": "b", "level_sources": {"body": 4}, "aroma_tags": ["new_term"],
         "palate_tags": [], "finish_tags": []},
    ])
    rules = triage.issues(items, check.Vocab.load(), 2026, path)
    assert set(rules) == {"a"}
    rows = [decide(item, rules=rules.get(i)) for i, item in items.items()]
    (task,) = triage.review_queue.combine(items, rows, [], [], [], {})
    assert set(task["fields"]) == {"production_process_keys", "body", "aroma_tags"}
    assert all(f["route"] == "internal" for f in task["fields"].values())
    monkeypatch.setattr(triage.dictionary_queue, "fit_links", lambda _, tags: {"unused": list(tags), "styles": []})
    row, = [r for r in triage.dictionary_queue.build(items, tmp_path, path) if r["key"] == "new_term"]
    assert row["item_ids"] == ["a", "b"] and row["tag_counts"] == {"aroma_tags": 2}


def test_new_year_does_not_inherit_history_or_mask_a_hole_in_the_original_queue(tmp_path):
    for name in ("whisky_screened", "input_label_matches", "wine_archive_results"):
        triage.write_rows(tmp_path / f"{name}.jsonl", [])
    triage.write_rows(tmp_path / "work_queue.jsonl", [
        {"id": "a", "scope": "published", "category": "wine", "parent_id": None,
         "vintage_year": None, "previous_results": [{"entry": "old", "fields": ["abv_percent"]}]},
    ])
    items = {"a": bottle(), "b": bottle(id="b", publish_status="vintage", wine_item_id="a", vintage_year=2024)}
    triage.write_rows(tmp_path / "snapshot_0.jsonl", [["a"]])
    history = index_history(items, tmp_path)
    assert "abv_percent" in history["a"].held and "b" not in history
    triage.write_rows(tmp_path / "snapshot_0.jsonl", [["a"], ["b"]])
    with pytest.raises(ValueError, match="Incomplete queue"):
        index_history(items, tmp_path)


def test_field_reviews_expire_with_their_input_or_new_evidence(tmp_path):
    research = tmp_path / "survey"
    batch = tmp_path / "2026-12-23_wine_field_leads"
    research.mkdir()
    batch.mkdir()
    item = bottle(abv_percent=None)
    triage.write_rows(
        research / "work_queue.jsonl",
        [
            {
                "id": "a",
                "scope": "published",
                "category": "wine",
                "parent_id": None,
                "vintage_year": None,
                "previous_results": [],
            }
        ],
    )
    triage.write_rows(research / "whisky_screened.jsonl", [])
    triage.write_rows(research / "input_label_matches.jsonl", [])
    archive = {
        "id": "a",
        "fact_lead_fields": ["process", "abv"],
        "detail_input_ids": ["1"],
        "has_archived_process_review": False,
    }
    triage.write_rows(research / "wine_archive_results.jsonl", [archive])
    common = {"id": "a", "case_no": 1, "scope": "published", "vintage_year": None, "review_only": True}
    snapshot = dict(
        item,
        case_no=1,
        scope="published",
        fields=["process", "abv_percent"],
        detail_ids=["1"],
        label_checks=[],
    )
    triage.write_rows(batch / "inputs.jsonl", [snapshot])
    triage.write_rows(
        research / "out_field_replay.jsonl",
        [{"id": "a", "field": "process", "result": "reused", "review_only": True,
          "previous": f"{batch.name}/out_1.jsonl:1"},
         {"id": "a", "field": "abv_percent", "result": "deferred", "review_only": True,
          "next_evidence": "exact strength", "previous": f"{batch.name}/out_1.jsonl:2"}],
    )
    triage.write_rows(
        batch / "out_1.jsonl",
        [
            dict(common, field="process", result="confirmed", finding="oak_ageing"),
            dict(common, field="abv_percent", result="deferred", next_evidence="exact strength"),
        ],
    )

    def routes(current):
        h = index_history({"a": current}, research)["a"]
        return {k: v["route"] for k, v in decide(current, h)["fields"].items()}

    assert routes(item)["process"] == "previous"
    assert "oak_use" not in routes(item)
    assert routes(item)["abv_percent"] == "held"
    assert routes(dict(item, production_process_keys=["oak_wood"]))["process"] == "research"
    assert routes(dict(item, name_en="Other"))["process"] == "research"
    triage.write_rows(
        research / "input_label_matches.jsonl",
        [{"id": "a", "evidence_checks": [{"maker_match": True, "label_abv": 12}]}],
    )
    assert routes(item)["abv_percent"] == "research"
    assert routes(item)["process"] == "previous"
    triage.write_rows(research / "wine_archive_results.jsonl", [dict(archive, detail_input_ids=["1", "2"])])
    assert routes(item)["process"] == "research"
    assert routes(item)["oak_use"] == "companion"
    triage.write_rows(batch / "inputs.jsonl", [dict(snapshot, fields=["abv_percent"])])
    with pytest.raises(ValueError, match="does not match"):
        routes(item)


@pytest.mark.parametrize(
    "text,expected",
    [
        ("12 ~ 14 %", {"midpoint_candidate"}),
        ("13–14%", set()),
        ("12-13 %", set()),
        ("13%", set()),
        ("11~12 %", {"outside_range"}),
        ("13.5 %", {"different_number"}),
        ("14~12 %", set()),
        ("약 15% (2021)", set()),
        ("0 ~ 120 %", set()),
    ],
)
def test_ranges_provide_review_signals_only(text, expected):
    item = bottle()
    assert refine_leads(item, set(), [{"알코올": text}]) == expected
    assert item["abv_percent"] == 13


@pytest.mark.parametrize("text", ["13~14%", "13 % – 14 %", "13.0-14.00 %", "13,0～14%"])
def test_import_keeps_both_limits_without_synthesizing_a_strength(text):
    result = parse_abv(text)
    assert result == {"abv_percent": None, "abv_min_percent": 13, "abv_max_percent": 14}
    item = bottle(**result)
    assert "abv_percent" not in decide(item)["fields"]
    assert not refine_leads(item, set(), [{"알코올": "13.5%"}])
    assert refine_leads(item, set(), [{"알코올": "15%"}]) == {"different_number"}
    held = decide(bottle(abv_needs_review=True))
    assert triage.strength_work([held])[0]["checks"] == ["needs_review"]
    assert not list(triage.dispatch([held]))


@pytest.mark.parametrize(
    "text", [None, "", "13", "13~", "13~13%", "14~13%", "13% (2021)", "13-114%", "13 / 14%"]
)
def test_ambiguous_strength_stays_empty(text):
    assert parse_abv(text) is None


def test_equal_midpoint_is_only_a_clue_and_a_direct_number_prevents_it():
    point = parse_abv("13.5%")
    assert point == {"abv_percent": 13.5, "abv_min_percent": None, "abv_max_percent": None}
    item = bottle(**point)
    assert not refine_leads(item, set(), [{"알코올": "13~14%"}, {"알코올": "13.5%"}])
    assert refine_leads(item, set(), [{"알코올": "13~14%"}]) == {"midpoint_candidate"}
    assert item["abv_percent"] == 13.5


def test_compatible_range_never_promotes_a_midpoint_or_another_vintage():
    h = History()
    item = bottle(abv_percent=None)
    result = {"field": "multi_field_research", "result": "confirmed", "findings": parse_abv("12-14%")}
    add_result(h, item, dict(result, vintage_year=2022), "vintage")
    assert not h.abv_ranges
    add_result(h, item, result, "product")
    assert decide(item, h)["fields"]["abv_percent"]["route"] == "previous"
    assert h.abv_ranges == {AlcoholStrength(12, 14)} and not h.numeric.get("abv_percent")
    add_result(h, item, {"field": "abv_percent", "result": "confirmed", "value": 15}, "other")
    assert decide(item, h)["fields"]["abv_percent"]["route"] == "conflict"
    assert item["abv_percent"] is None


def test_generic_blend_and_range_do_not_remove_required_research():
    history = History(leads={"grape_variety_keys", "abv_percent", "process"})
    item = bottle(abv_percent=None, grape_variety_keys=[])
    detail = {"알코올": "12~14 %", "주요품종": "보르도 블렌드 레드 (Bordeaux Blend Red)", "양조": "손 수확"}
    assert not refine_leads(item, history.leads, [detail])
    fields = decide(item, history)["fields"]
    assert fields["grape_variety_keys"]["reason"] == "core_fact"
    assert fields["abv_percent"]["reason"] == "identity_check"
    assert "process" not in fields and fields["oak_use"]["route"] == "companion"
    assert not history.checked


@pytest.mark.parametrize(
    "description",
    [
        {"숙성": "배럴에서 12개월"},
        {"숙성": "Old French Oak에서 16개월 숙성"},
        {"양조": "오크통에서 발효"},
        {"숙성": "오크 숙성 없이 병입"},
        {"양조": "샤르망 방식으로 2차 발효"},
    ],
)
def test_process_clues_do_not_confirm_oak_or_overlook_a_contradiction(description):
    item = bottle(style_key="sparkling_wine", production_process_keys=["bottle_secondary_fermentation"])
    h = History(leads={"process"})
    refine_leads(item, h.leads, [description])
    decision = decide(item, h)
    assert decision["fields"]["process"]["route"] == "research"
    assert not list(triage.review_log([decision]))


def test_colour_mismatch_and_second_detail_survive_filter():
    leads = {"process", "grape_variety_keys", "abv_percent"}
    item = bottle()
    refine_leads(
        item,
        leads,
        [{"title": "[로제] 와인", "양조": "저온 발효"}, {"주요품종": "메를로 (Merlot)", "알코올": "13 %"}],
    )
    assert leads == {"process", "grape_variety_keys", "abv_percent"}
    vintage = bottle(publish_status="vintage", wine_item_id="parent", vintage_year=2020)
    assert not refine_leads(vintage, leads, [{"알코올": "12 %"}])
    assert "process" in leads


def strength_input(*values):
    return {
        "id": "a",
        "abv_percent": 13,
        "observations": [{"vintage_year": year, "abv_percent": value} for year, value in values],
    }


def test_only_direct_matching_observations_count_for_scope():
    zero = dict(strength_input((None, 0)), abv_percent=0)
    assert not strength_signals(bottle(abv_percent=0), zero)
    revised = dict(strength_input((2025, 13)), year_changed=True)
    assert strength_signals(bottle(), revised) == {"vintage_only_value", "release_year_changed"}
    assert not strength_signals(bottle(), strength_input((None, 13), (2022, 13)))
    assert strength_signals(bottle(), strength_input((2021, 13), (2022, 13))) == {"vintage_only_value"}
    assert strength_signals(bottle(), strength_input((2021, 13), (2022, 14))) == {
        "multiple_values",
        "vintage_only_value",
    }
    assert strength_signals(bottle(), strength_input((None, 13), (None, 14))) == {
        "multiple_values",
        "unscoped_difference",
    }


@pytest.mark.parametrize(
    "record",
    [
        strength_input((None, 12)),
        strength_input((2024, 13), (True, 10)),
        strength_input((2024, 13), (2024, 200)),
        dict(strength_input((None, 13)), id="b"),
        dict(strength_input((None, 13)), abv_percent=12),
    ],
)
def test_reject_unlinked_malformed_and_stale_observations(record):
    with pytest.raises(ValueError):
        strength_signals(bottle(), record)


def test_same_year_difference_ranks_first_without_triggering_an_external_lookup():
    flags = strength_signals(bottle(), strength_input((2023, 13), (2023, 14), (2023, 14)))
    assert flags == {"multiple_values", "same_year_difference", "vintage_only_value"}
    a = decide(bottle(), History(strength_checks=flags))
    b = decide(bottle(id="b"), History(strength_checks={"outside_range"}))
    assert not list(triage.dispatch([b, a]))
    assert not list(triage.review_log([a, b]))
    assert [r["id"] for r in triage.strength_work([b, a])] == ["a", "b"]


def test_cross_field_note_is_an_internal_check_only_for_the_unchanged_product():
    record = {"id": "a", "abv_percent": 13, "prior_review": "previous/out_1.jsonl:3"}
    flags = strength_signals(bottle(), record)
    assert flags == {"prior_difference"}
    assert decide(bottle(), History(strength_checks=flags))["route"] == "internal"
    with pytest.raises(ValueError, match="Stale"):
        strength_signals(bottle(abv_percent=14), record)


def test_labelling_and_other_tasks_survive_optional_archive_filter(tmp_path):
    triage.write_rows(
        tmp_path / "work_queue.jsonl",
        [
            {
                "id": "a",
                "scope": "published",
                "category": "wine",
                "parent_id": None,
                "vintage_year": None,
                "previous_results": [],
            }
        ],
    )
    triage.write_rows(tmp_path / "whisky_screened.jsonl", [])
    triage.write_rows(
        tmp_path / "input_label_matches.jsonl",
        [{"id": "a", "evidence_checks": [{"maker_match": True, "label_abv": 13}]}],
    )
    triage.write_rows(
        tmp_path / "wine_archive_results.jsonl",
        [
            {
                "id": "a",
                "fact_lead_fields": ["process", "abv"],
                "detail_input_ids": ["1"],
                "has_archived_process_review": False,
            }
        ],
    )
    d, a = tmp_path / "detail.jsonl", tmp_path / "strength.jsonl"
    triage.write_rows(d, [{"id": "1", "양조": "손 수확", "알코올": "10~11 %"}])
    record = strength_input((2021, 13))
    triage.write_rows(a, [record])
    item = bottle(grape_variety_keys=[])
    h = index_history({"a": item}, tmp_path, wine_details=d, wine_abv=a)["a"]
    assert h.leads == {"abv_percent"}
    decision = decide(item, h)
    assert decision["internal"]["abv_percent"] == ["outside_range", "vintage_only_value"]
    assert set(triage.assignment(decision, item)["fields"]) == {"grape_variety_keys"}
    triage.write_rows(d, [{"id": "1", "알코올": "12~14%"}])
    h = index_history({"a": item}, tmp_path, wine_details=d, wine_abv=a)["a"]
    assert h.strength_checks == {"vintage_only_value"}
    triage.write_rows(a, [record, record])
    with pytest.raises(ValueError, match="Duplicate"):
        index_history({"a": item}, tmp_path, wine_abv=a)


def test_collection_never_runs_formatting_but_still_protects_identity(monkeypatch):
    def unexpected(*args):
        pytest.fail("collection attempted name formatting")

    monkeypatch.setattr(check, "check_formatting", unexpected)
    items = {
        "a": bottle(name_ko="테스트, 카베르네 소비뇽", abv_percent=None),
        "b": bottle(id="b", name_ko="둘째 병 2020", vintage_year=2019),
        "c": bottle(id="c", name_ko="같은 병"),
        "d": bottle(id="d", name_ko="같은 병"),
        "e": bottle(id="e", name_ko="  ", name_en=None, abv_percent=None),
        "f": bottle(id="f", name_ko=None, name_en="Machine Readable", abv_percent=None),
    }
    issues = triage.issues(items, check.Vocab.load(), 2026)
    assert "a" not in issues
    assert "I9" in issues["b"]
    assert "I8" in issues["c"] and "I8" in issues["d"]
    decisions = {k: decide(item, rules=issues.get(k)) for k, item in items.items()}
    assert decisions["a"]["fields"]["abv_percent"]["route"] == "research"
    assert decisions["e"]["fields"]["abv_percent"]["reason"] == "missing_identity"
    assert decisions["f"]["fields"]["abv_percent"]["route"] == "research"
    out = triage.review_queue.combine(items, list(decisions.values()), [], [], [], {})
    assert {r["id"] for r in out if "name_ko" in r["fields"]} == {"e", "f"}


def test_replace_only_explicit_kind_estimates_including_separate_profiles(tmp_path):
    items = {"a": bottle(sweetness=3, acidity=3, body=4)}
    path = tmp_path / "profiles.jsonl"
    triage.write_rows(path, [{"id": "a", "level_sources": {"sweetness": 1, "acidity": 4, "body": 4},
                              "aroma_tags": [], "palate_tags": [], "finish_tags": []}])
    estimates = {}
    triage.issues(items, check.Vocab.load(), 2026, path, estimates=estimates)
    assert estimates == {"a": ["acidity", "body"]}
    decision = triage.classify(items["a"], {}, History(), estimates=estimates["a"])
    assert not list(triage.dispatch([decision]))
    [row] = triage.review_queue.combine(items, [decision], [], [], [], {})
    assert row["route"] == "internal" and not row["alongside"]
    assert set(row["fields"]) == {"acidity", "body"}
    assert row["fields"]["body"] == {"route": "companion", "reason": "replace_kind_estimate"}
    assert items["a"]["sweetness"] == items["a"]["acidity"] == 3

    migrated = dict(items["a"], acidity=None, body=None)
    triage.write_rows(path, [{"id": "a", "level_sources": {"sweetness": 1},
                              "display_level_estimates": {"acidity": 3, "body": 4},
                              "aroma_tags": [], "palate_tags": [], "finish_tags": []}])
    after = {}
    triage.issues({"a": migrated}, check.Vocab.load(), 2026, path, estimates=after)
    assert after == estimates


def test_estimates_travel_with_an_existing_assignment_only_if_eligible():
    item = bottle(abv_percent=None, sweetness=3, acidity=3, body=4, carbonation=1)
    history = History()
    history.held["body"] = ("old", "source")
    history.checked["acidity"] = "checked"
    levels = ["sweetness", "acidity", "body", "carbonation"]
    rules = {"S3": {"carbonation": ["check"]}}
    decision = triage.classify(item, rules, history, estimates=levels)
    [task] = [triage.assignment(r, item) for r in triage.dispatch([decision])]
    [queue] = triage.review_queue.combine({"a": item}, [decision], [task], [], [], {})
    assert task["alongside"] == queue["alongside"] == ["oak_use", "sweetness"]
    assert set(task["fields"]) == {"abv_percent"}
    assert queue["fields"]["sweetness"]["reason"] == "replace_kind_estimate"
    assert queue["fields"]["carbonation"]["route"] == "internal"
    assert not {"acidity", "body"} & queue["fields"].keys()
    blocked = triage.classify(item, {"I8": ["identity"]}, History(), estimates=levels)
    assert not set(levels) & set(triage.assignment(blocked, item)["alongside"])


def test_maker_review_keeps_reviewed_names_distinct_from_authoritative_links():
    from tools.catalog.field_rules.producer_review import review, role

    item = bottle(publish_status="staging", producer_key=None)
    original = dict(item, style_key=None)
    old = dict(id="a", field="producer", result="confirmed", reason="winery", scope="staging",
               value={"en": "Domaine A", "ko": "도멘 에이"})
    items = {"a": item, "b": bottle(id="b", producer_id="m"), "c": bottle(id="c", producer_id="n"),
             "d": bottle(id="d", producer_id="foreign", country_code="JP"),
             "e": bottle(id="e", producer_id="wrong", category="whisky")}
    names = [dict(id=pid, name_en="Domaine A Co., Ltd.") for pid in ("m", "foreign", "wrong")]

    def check(catalog, before=original, decisions=(old,)):
        [lead] = review(items, catalog, {"a": before}, decisions)
        assert lead["review_only"] and "producer_id" not in lead
        return lead["state"], lead["candidates"]

    assert check(names) == ("verify_candidate", ["m"])
    assert check(names + [dict(id="n", name_ko="도멘 에이")]) == ("multiple_candidates", ["m", "n"])
    assert check([]) == ("no_candidate", [])
    assert check(names, decisions=[]) == ("verify_maker", [])
    assert check(names, dict(original, name_en="Another")) == ("verify_identity", [])
    with pytest.raises(ValueError, match="Conflicting producer"):
        check(names, decisions=[old, dict(old, value="different")])
    for kind, expected in (("single_malt_whisky", "distillery"), ("blended_whisky", "brand"),
                           ("bourbon", "distillery_or_brand")):
        assert role(bottle(category="whisky", style_key=kind)) == expected
    assert role(bottle(category="sake")) == "brewery"
    assert role(bottle(category="korean_traditional")) == "manufacturer"


def test_staging_facts_are_checked_without_requiring_public_names():
    item = bottle(name_ko=None, publish_status="staging", producer_key=None,
                  grape_variety_keys=["merlot", "chardonnay"], grape_shares={"merlot": 70, "chardonnay": 50})
    issues = triage.issues({"a": item}, check.Vocab.load(), 2026)
    assert set(issues["a"]) == {"C4"}


def test_vintage_of_staged_wine_uses_actual_parent_before_publication():
    parent = bottle(publish_status="staging")
    child = bottle(id="v", publish_status="vintage", wine_item_id="a", vintage_year=2020)
    items = {"a": parent, "v": child}
    assert not triage.issues(items, check.Vocab.load(), 2026)
    child["producer_key"] = "wrong"
    assert "C5" in triage.issues(items, check.Vocab.load(), 2026)["v"]


def test_missing_identity_is_collected_and_bad_measurements_go_to_internal_review():
    item = bottle(style_key=None, producer_key=None, country_code=None, serving_temp_high_c=8,
                  suggested_price_won=35000, korea_sale_seen="no")
    rules = triage.issues({"a": item}, check.Vocab.load(), 2026)["a"]
    result = decide(item, rules=rules)
    task = triage.assignment(result, item)
    assert set(task["fields"]) == {"country_code", "producer", "style_key"}
    [review] = triage.review_queue.combine({"a":item}, [result], [task], [], [], {})
    for field in ("suggested_price_won", "serving_temp_low_c", "korea_sale_seen"):
        assert review["fields"][field]["route"] == "internal"
