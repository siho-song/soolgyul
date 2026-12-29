import json

import pytest

from tools.catalog.discovery import read
from tools.catalog.inventory import save
from tools.catalog.research_batch import merge
from tools.catalog.review_impact import credits, portfolio, summarize

CASE = {"case": 7, "id": "wine"}
CLAIM = {"value": "레몬", "risks": [], "reason": "직접 표기"}
HOLD = {"need": "연도별 설명", "risks": ["release"], "reason": "연도 불일치"}


@pytest.fixture
def job(tmp_path):
    folder = tmp_path / "original"
    folder.mkdir()
    raw = dict(
        CASE,
        answers={"aroma_tags": HOLD, "finish_tags": CLAIM, "palate_tags": CLAIM},
        evidence=True,
    )
    task = dict(
        CASE,
        scope="vintage",
        parent="p",
        year=2020,
        category="wine",
        fields=list(raw["answers"]),
    )
    first = dict(
        CASE,
        answers={
            "finish_tags": dict(CLAIM, risks=["scope"]),
            "palate_tags": dict(CLAIM, value="사과"),
        },
    )
    last = dict(
        CASE,
        answers={
            "finish_tags": dict(CLAIM, value="자두", risks=["scope"]),
            "aroma_tags": CLAIM,
            "palate_tags": HOLD,
        },
    )
    for name, row in [
        ("inputs", task),
        ("raw", raw),
        ("review", first),
        ("resolution", last),
    ]:
        save(folder / f"{name}.jsonl", [row])
    results = merge({7: task}, {7: raw}, {7: first}, {7: last})
    save(folder / "out_1.jsonl", results)
    return folder, results


def test_last_reading_by_field_and_final_hold_even_if_sol_proposed_a_value(job):
    folder, rows = job
    save(folder / "rechecks.jsonl", [dict(CASE, field="aroma_tags")])
    stats = summarize(folder, by_field=True)
    assert len(rows) == stats["completed_fields"] == 3
    assert stats["rechecked_fields"] == 1
    assert stats["groups"][0]["rechecked"] == 1
    assert stats["sol"]["changes"] == {
        "newly_confirmed": 1,
        "flagged_to_hold": 1,
        "unflagged_to_hold": 1,
    }
    assert stats["sol"]["products"] == 1 and stats["terra"]["fields"] == 0
    assert stats["sol"]["carried_forward"] is stats["agent_credits"] is None
    assert "레몬" not in json.dumps(stats, ensure_ascii=False)
    with pytest.raises(ValueError, match="ignore"):
        summarize(folder, unpaired=True)
    for name in ("raw", "review", "resolution"):
        (folder / f"{name}.jsonl").unlink()
    assert summarize(folder, unpaired=True)["sol"]["changes"] == {"no_baseline": 3}


def test_followup_checked_once_and_prior_match_is_not_a_reused_decision(job, tmp_path):
    folder, rows = job
    follow = tmp_path / "next"
    follow.mkdir()
    confirmed, held, other = rows
    ref = "original/out_1.jsonl"
    reuse = dict(confirmed, previous=ref + ":1", result="reused")
    del reuse["value"]
    carry = dict(held, previous=ref)
    save(follow / "out_1.jsonl", [reuse, carry])
    save(
        follow / "prior_matches.jsonl",
        [dict(r, previous_job=folder.name) for r in rows],
    )
    sol = summarize(folder, followups=[follow, follow])["sol"]
    assert sol["carried_forward"] == {"confirmed": 1, "deferred": 1}
    assert sol["matched_only"] == {"deferred": 1}
    for invalid in (
        dict(carry, vintage_year=2021),
        dict(carry, next_evidence="변경"),
        dict(reuse, previous=ref + ":3"),
    ):
        save(follow / "out_1.jsonl", [invalid])
        with pytest.raises(ValueError):
            summarize(folder, followups=[follow])
    save(
        follow / "prior_matches.jsonl",
        [dict(other, previous_job=folder.name, result="confirmed")],
    )
    with pytest.raises(ValueError, match="Stale prior"):
        summarize(folder, followups=[follow])


def test_matching_proposals_still_held_are_a_subset_not_extra_decisions(job):
    folder, _ = job
    assert not summarize(folder)["sol"]["prior_unflagged_agreement"]
    path = folder / "review.jsonl"
    [row] = read([path])
    row["answers"]["palate_tags"] = CLAIM
    save(path, [row])
    stats = summarize(folder)["sol"]
    assert stats["prior_unflagged_agreement"] == {"deferred": 1}
    assert sum(stats["changes"].values()) == stats["fields"] == 3


def test_different_values_require_source_review_before_attribution(job):
    folder, rows = job
    path = folder / "resolution.jsonl"
    [last] = read([path])
    last["answers"]["finish_tags"]["risks"] = []
    save(path, [last])
    record = next(r for r in rows if r["field"] == "finish_tags")
    record.update(result="confirmed", value="자두")
    out = folder / "out_1.jsonl"
    save(out, rows)
    assert summarize(folder)["sol"]["value_differences"] == {"unassessed": 1}
    for kind in ("same_fact", "scope_correction", "detail_change"):
        review = {
            "kind": kind,
            "basis": "같은 병입의 여운 구간 대조",
            "checked_text": True,
        }
        record["value_review"] = review
        save(out, rows)
        report = summarize(folder, by_field=True)
        stats = report["sol"]
        for group in report["groups"]:
            expected = {kind: 1} if group["field"] == "finish_tags" else {}
            assert group["value_differences"] == expected
        assert stats["value_differences"] == {kind: 1}
        assert stats["changes"]["different_value"] == 1
        assert sum(stats["changes"].values()) == stats["fields"]
    for invalid in (
        None,
        {},
        dict(review, kind="error"),
        dict(review, basis=" "),
        dict(review, checked_text=False),
        dict(review, basis="https://example.org"),
    ):
        record["value_review"] = invalid
        save(out, rows)
        with pytest.raises(ValueError, match="Invalid value review"):
            summarize(folder)
    record.pop("value_review")
    next(r for r in rows if r["field"] == "aroma_tags")["value_review"] = review
    save(out, rows)
    with pytest.raises(ValueError, match="Unexpected value review"):
        summarize(folder)


@pytest.mark.parametrize(
    "change",
    [{"stage": "terra"}, {"id": "b"}, {"parent_id": "x"}, {"value": "다른 값"}],
)
def test_invalid_stage_or_identity_rejected(job, change):
    folder, rows = job
    save(folder / "out_1.jsonl", [dict(rows[0], **change), *rows[1:]])
    with pytest.raises(ValueError):
        summarize(folder)
    save(folder / "out_1.jsonl", rows[1:])
    with pytest.raises(ValueError, match="Missing field"):
        summarize(folder)
    save(folder / "out_1.jsonl", rows + rows)
    with pytest.raises(ValueError, match="Invalid decision"):
        summarize(folder)


def test_credit_scope_and_validation(tmp_path):
    log = {
        "estimated_credits_at_pilot_rates": {
            "main": {"credits": 45},
            "sol": {"credits": 2},
        }
    }
    (tmp_path / "apply.log").write_text(json.dumps(log))
    assert credits(tmp_path) == {"sol": 2}
    row = {
        "role": "sol",
        "input": 4000,
        "cached": 2000,
        "output": 100,
        "rates": [50, 2.5, 250],
        "credits": 0.23,
    }
    path = tmp_path / "usage.jsonl"
    save(path, [row, dict(row, role="rework"), dict(row, role="main")])
    assert credits(tmp_path) == {"sol": 0.23, "rework": 0.23}
    for invalid in ([row, row], [dict(row, credits=0.0)], [dict(row, cached=-1)]):
        save(path, invalid)
        with pytest.raises(ValueError):
            credits(tmp_path)


def test_portfolio_reopening_counts_once_and_usage_is_not_imputed(tmp_path):
    task = dict(
        CASE,
        category="wine",
        scope="published",
        name="Estate",
        ko="에스테이트",
        producer="Maker",
        abv=13,
        country="FR",
        parent=None,
        year=None,
        fields=["aroma_tags"],
    )
    source = {
        "id": task["id"],
        "category": "wine",
        "scope": "published",
        "parent_id": None,
        "vintage_year": None,
    }
    save(
        tmp_path / "snapshot_0.jsonl",
        [
            [
                "wine",
                "wine",
                "published",
                None,
                None,
                task["ko"],
                "Estate",
                "FR",
                13,
                [],
                False,
                "Maker",
                None,
            ]
        ],
    )
    save(tmp_path / "work_queue.jsonl", [dict(source, next_fields=task["fields"])])
    decision = dict(
        source, case=7, field="aroma_tags", reason="연도 재확인", review_only=True
    )
    a, b = tmp_path / "a", tmp_path / "b"
    for folder in (a, b):
        folder.mkdir()
        save(folder / "inputs.jsonl", [task])
    save(
        a / "out_1.jsonl",
        [
            dict(
                decision,
                result="deferred",
                reason_key="vintage_scope",
                next_evidence="다른 연도의 원본",
            )
        ],
    )
    save(b / "out_1.jsonl", [dict(decision, result="confirmed", value="배")])
    assert portfolio(tmp_path, [a])["groups"][0]["holds"] == {"vintage_scope": 1}
    with pytest.raises(ValueError, match="Overlapping"):
        portfolio(tmp_path, [a, b])
    save(
        b / "inputs.jsonl",
        [dict(task, new_evidence={"aroma_tags": "해당 병의 기술표"})],
    )
    save(b / "rechecks.jsonl", [decision])
    usage = {
        "role": "sol",
        "model": "m",
        "rates": [1, 2, 3],
        "input": 1000,
        "cached": 0,
        "output": 0,
        "credits": 0.001,
    }
    save(b / "usage.jsonl", [usage, dict(usage, role="main")])
    stats = portfolio(tmp_path, [a, b])
    assert stats["outcomes"] == {"confirmed": 1} and stats["unique_fields"] == 1
    assert stats["credits_by_model"] == {"m": 0.001} and stats["unpriced_jobs"] == ["a"]
    assert stats["jobs"][0]["agent_credits"] is None
    assert stats["jobs"][1]["rechecked_fields"] == stats["jobs"][1]["reopened"] == 1
    assert stats["jobs"][1]["per_confirmation"] == 0.001
    with pytest.raises(ValueError, match="Duplicate job"):
        portfolio(tmp_path, [a, b, b])
    save(a / "usage.jsonl", [dict(usage, rates=[1, 2, 5])])
    with pytest.raises(ValueError, match="Incomparable rates"):
        portfolio(tmp_path, [a, b])
    save(b / "rechecks.jsonl", [dict(decision, field="palate_tags")])
    with pytest.raises(ValueError, match="Invalid recheck"):
        portfolio(tmp_path, [b])
    save(b / "inputs.jsonl", [dict(task, abv=14)])
    with pytest.raises(ValueError, match="complete, current"):
        portfolio(tmp_path, [b])
