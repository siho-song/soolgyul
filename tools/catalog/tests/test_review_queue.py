import json

import pytest

from tools.catalog.field_rules import review_queue, triage


def item(uid, parent=None, year=None):
    return {
        "id": uid,
        "producer_key": "grower",
        "category": "wine",
        "wine_item_id": parent,
        "vintage_year": year,
        "style_key": "red_wine",
        "publish_status": "vintage" if parent else "published",
        "name_en": "Same name",
    }


def review(field, target="p", year=None, **changes):
    return {
        "id": "p",
        "target_id": target,
        "vintage_year": year,
        "field": field,
        "basis": "b",
        "reasons": ["check"],
        "state": "review",
        **changes,
    }


def signal(uid="p"):
    return {"id": uid, "checks": ["vintage_only_value"], "priority_reason": "vintage_only_value"}


def task(uid="p"):
    return {
        "id": uid,
        "route": "research",
        "fields": {"grape_variety_keys": {"route": "research", "reason": "core_fact"}},
        "alongside": ["grape_shares", "oak_use"],
    }


def test_one_assignment_with_internal_checks_preserves_each_field_and_original_route():
    inputs = [task()]
    original = json.dumps(inputs)
    topics = [
        ("grape", [review("grape_variety_keys"), review("grape_shares", basis="b2")]),
        ("abv", [review("abv_percent", basis="b3")]),
    ]
    (row,) = review_queue.combine({"p": item("p")}, [], inputs, [signal()], topics, {})
    assert row["route"] == "research" and row["alongside"] == ["oak_use"]
    assert len(row["fields"]) == 3
    assert row["fields"]["grape_variety_keys"]["route"] == "research"
    assert row["fields"]["grape_shares"]["route"] == "internal"
    assert row["fields"]["abv_percent"]["route"] == "internal"
    assert row["fields"]["abv_percent"]["priority_reason"] == "vintage_only_value"
    assert {d["basis"] for d in row["fields"].values()} == {"b", "b2", "b3"}
    assert json.dumps(inputs) == original


def test_dated_whisky_uses_one_lookup_for_product_and_release_checks():
    whisky = dict(item("p", year=2013), category="whisky", style_key="single_malt_whisky")
    topics = [("abv", [review("abv_percent")]), ("making", [review("cask_details")])]
    (row,) = review_queue.combine({"p": whisky}, [], [], [signal()], topics, {})
    assert row["vintage_year"] == 2013 and row["scope"] == "published"
    assert row["fields"]["abv_percent"]["basis"] == "b"
    assert row["fields"]["abv_percent"]["checks"] == signal()["checks"]
    assert row["fields"]["cask_details"]["topic"] == "making"


def test_keep_label_values_and_internal_priority_without_dispatching_twice():
    items = {"p": item("p"), "v": item("v", "p", 2022)}
    signals = [dict(signal("v"), label_abv={"label": 12.5}), signal()]
    topics = [("grape", [review("grape_shares")])]
    first, second = review_queue.combine(items, [], [], signals, topics, {})
    assert first["scope"] == "vintage" and first["style_key"] == "red_wine"
    assert first["fields"]["abv_percent"]["label_abv"] == {"label": 12.5}
    assert second["target_id"] == "p" and len(second["fields"]) == 2
    with pytest.raises(ValueError, match="Duplicate assignment"):
        list(review_queue.combine(items, [], [task(), task()], signals, topics, {}))


def test_no_matching_on_name_or_parent_alone_and_no_promotion_for_missing_vintage():
    items = {"p": item("p"), "q": item("q"), "v": item("v", "p", 2022)}
    rows = [review("grape_shares", "v", 2022), review("grape_shares", None, 2021), review("grape_shares")]
    queue = list(review_queue.combine(items, [], [task("v"), task("q")], [], [("grape", rows)], {}))
    assert [(r["id"], r["target_id"], r["vintage_year"]) for r in queue] == [
        ("p", "v", 2022),
        ("q", "q", None),
        ("p", None, 2021),
        ("p", "p", None),
    ]
    assert all(r["route"] == "internal" for r in queue[2:])
    assert "grape_shares" not in queue[1]["fields"]


def test_held_checks_candidates_and_archived_only_facts_cannot_trigger_assignments():
    decisions = [{"id": "p", "fields": {"abv_percent": {"route": "held"}}, "internal": {}}]
    rows = [
        review("grape_shares", state=status) for status in ("held", "candidate", "consistent", "retained")
    ]
    assert not list(review_queue.combine({"p": item("p")}, decisions, [], [signal()], [("grape", rows)], {}))


def test_trace_is_only_a_hint_bound_to_field_target_and_basis(tmp_path):
    folder = tmp_path / "job_grape_trace"
    folder.mkdir()
    trace = dict(review("grape_shares"), review_only=True, result="reused", reason_key="fewer_stored_shares")
    triage.write_rows(folder / "out_1.jsonl", [trace, dict(trace, result="confirmed", basis="new")])
    traces = review_queue.grape_traces(tmp_path)

    def field(r):
        (row,) = review_queue.combine({"p": item("p")}, [], [], [], [("grape", [r])], traces)
        return row["fields"][r["field"]]

    assert field(trace)["trace"] == {
        "reason": "fewer_stored_shares",
        "entry": "job_grape_trace/out_1.jsonl:1",
    }
    for diff in [
        {"basis": "new"},
        {"target_id": None, "vintage_year": 2020},
        {"field": "grape_variety_keys"},
    ]:
        assert "trace" not in field(dict(trace, **diff))
    with pytest.raises(ValueError, match="Duplicate review"):
        list(review_queue.combine({"p": item("p")}, [], [], [], [("grape", [trace, trace])], traces))


def test_internal_process_amount_check_does_not_become_research():
    d = {"id": "p", "fields": {}, "internal": {"C7": ["unknown process"]}}
    (row,) = review_queue.combine({"p": item("p")}, [d], [], [], [], {})
    assert row["route"] == "internal"
    assert row["fields"] == {"making_amounts": {"route": "internal", "reasons": ["unknown process"]}}
