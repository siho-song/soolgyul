import hashlib
import json
import sqlite3

import pytest

from tools.catalog import catalog_snapshot, intake, state
from tools.catalog.evidence_import import import_jobs, lines
from tools.catalog.evidence_store import archive, lookup
from tools.catalog.inventory import save
from tools.catalog.reconciliation import verdict
from tools.catalog.research_batch import plan_current
from tools.catalog.tests.test_intake import bottle, catalog

OLD = "2026-12-01 10:00:00+00"
NEW = "2026-12-01 11:00:00+00"


def product(uid="a", **edits):
    status = edits.pop("publish_status", "published")
    row = bottle(
        uid,
        **(
            dict(
                name_en="Estate A",
                style_key="red_wine",
                country_code="FR",
                region_key="fr_pauillac",
                producer_id="producer",
                producer_key="maker",
                producer_en="Estate",
                wine_item_id=None,
                vintage_year=None,
                grape_variety_keys=["merlot"],
                grape_shares={},
                abv_percent=12,
                production_process_keys=[],
                ingredient_keys=[],
                updated_at=OLD,
                age_statement_years=None,
                rice_polishing_percent=None,
                korea_sale_seen=True,
            )
            | edits
        ),
    )
    row["item"]["publish_status"] = status
    row.update(aroma_tags=[], palate_tags=[], finish_tags=[], updated_at=OLD)
    return row


def setup(tmp, monkeypatch, *products):
    monkeypatch.setattr(state, "WORK", tmp)
    local = catalog(tmp, *(products or [product()]))
    snapshot = tmp / "source"
    catalog_snapshot.write_snapshot(snapshot, local)
    collect = tmp / "collect"
    collect.mkdir()
    db = tmp / "archive.sqlite3"
    with archive(db):
        pass
    return snapshot, collect, db


def test_empty_or_changing_catalog_is_never_promoted(tmp_path):
    local = tmp_path / "rows.sqlite3"
    local.touch()
    target = tmp_path / "snap"
    with pytest.raises(ValueError, match="empty"):
        catalog_snapshot.write_snapshot(target, local)
    uid = "00000000-0000-0000-0000-000000000001"
    line = json.dumps({"id": uid, "category": "wine"})
    stamp = hashlib.md5(hashlib.md5(line.encode()).hexdigest().encode()).hexdigest()
    answers = iter([[dict(n=1, stamp=stamp)], [dict(id=uid, line=line)], [dict(n=2, stamp="new")]])
    with pytest.raises(ValueError, match="changed"):
        catalog_snapshot.write_snapshot(target, local, lambda sql: next(answers))
    assert not target.exists()
    answers = iter([[dict(n=1, stamp=stamp)], [dict(id=uid, line=line)], [dict(n=1, stamp=stamp)]])
    catalog_snapshot.write_snapshot(target, local, lambda sql: next(answers))
    catalog_snapshot.assert_current(target, local, lambda sql: [dict(n=1, stamp=stamp)])
    with pytest.raises(ValueError, match="changed"):
        catalog_snapshot.assert_current(target, local, lambda sql: [dict(n=1, stamp="changed")])
    assert not local.stat().st_size


def test_pending_files_do_not_become_proof_and_multiple_citations_stay_private(tmp_path):
    job = tmp_path / "2026-12-30_history"
    job.mkdir()
    item = dict(id="a", scope="published", field="finish_tags")
    row = dict(
        **item,
        result="deferred",
        urls=["https://a.test/item?tracking=X", "https://b.test/page"],
        observations=[{"source": "https://a.test/item", "note": "see https://c.test/?token=bad"}],
    )
    save(job / "out_1.jsonl", [row])
    save(job / "pending.jsonl", [dict(id="a", recheck=True)])
    db_path = tmp_path / "history.sqlite3"
    with archive(db_path) as db:
        stats = import_jobs(db, [job])
        assert stats == dict(history=1, discarded_addresses=1, queue_rows=1, lead=1)
        assert import_jobs(db, [job]) == dict(unchanged_files=2)
        records = lookup(db, item, "finish_tags")
        assert {r["url"] for r in records} == {"https://a.test/item", "https://b.test/page"}
        assert all("://" not in r["payload"] and "token" not in r["payload"] for r in records)
    save(job / "out_2.jsonl", [dict(row, note="token=bad")])
    with pytest.raises(ValueError, match="credentials"), archive(db_path) as db:
        import_jobs(db, [job])
    with archive(db_path) as db:
        assert db.execute("select count(*) from imported").fetchone()[0] == 2


def test_scope_holds_and_changes_flow_into_one_rebuild(tmp_path, monkeypatch):
    snapshot, collect, db = setup(tmp_path, monkeypatch, product(), product("b", publish_status="staging"))
    job = collect / "2026-12-30_research"
    job.mkdir()
    rows = [
        dict(id="a", scope="published", field="no_process_keys", result="deferred", review_only=True),
        dict(id="a", scope="published", field="finish_tags", result="confirmed"),
        dict(
            id="a", scope="vintage", parent_id="x", vintage_year=2010, field="aroma_tags", result="deferred"
        ),
        dict(id="a", scope="published", field="palate_tags", release="special", result="deferred"),
    ]
    save(job / "out_1.jsonl", rows)
    view = tmp_path / "blocked"
    stats = state.build(view, snapshot, collect, db)
    assert stats["blockers"] == ["evidence_out_of_sync"]
    with pytest.raises(ValueError, match="paused"):
        plan_current(view, collect / "next", 2, 2, evidence_db=db)
    assert not (collect / "next").exists()
    with archive(db) as conn:
        import_jobs(conn, [job])
    view = tmp_path / "usable"
    assert not state.build(view, snapshot, collect, db)["blockers"]
    a, b = [r for _, r in lines(view / "state.jsonl")]
    assert a["fields"]["process"] == "held" and a["fields"]["finish_tags"] == "check_evidence"
    assert set(a["next_fields"]) == {"aroma_tags", "palate_tags"}
    assert not b["next_fields"]
    batch = collect / "2026-12-30_next"
    assert plan_current(view, batch, 2, 2, evidence_db=db)["selected_fields"] == 2
    with pytest.raises(ValueError, match="stale"):
        plan_current(view, collect / "duplicate", 2, 2, evidence_db=db)
    assert not state.build(tmp_path / "claimed", snapshot, collect, db)["eligible"]
    save(job / "out_1.jsonl", rows[:1])
    with pytest.raises(ValueError, match="stale"):
        state.verified_view(tmp_path / "claimed")
    assert state.build(tmp_path / "modified", snapshot, collect, db)["evidence"]["changed"] == 1


def test_scope_change_and_legacy_index_cannot_hide_or_assign_current_rows(tmp_path, monkeypatch):
    snapshot, collect, db = setup(tmp_path, monkeypatch)
    job = collect / "old"
    job.mkdir()
    save(
        job / "work_queue.jsonl",
        [dict(id="a", scope="published", vintage_year=2019, next_fields=["aroma_tags"])],
    )
    save(job / "producer_pending_index.jsonl",
         [dict(items=[dict(id="a", scope="published", vintage_year=2019, next_fields=["aroma_tags"])])])
    view = tmp_path / "state"
    result = state.build(view, snapshot, collect, db, legacy=job)
    assert result["queue"]["scope_changed"] == 1 and result["queue"]["missing_index"] == 0
    assert not result["blockers"]
    assert not result["eligible"]
    bad = collect / "legacy_unindexed"
    bad.mkdir()
    save(bad / "work_queue.jsonl", [dict(id="a", scope="published", next_fields=["aroma_tags"])])
    save(bad / "producer_pending_index.jsonl", [])
    mismatch = state.build(tmp_path / "unindexed", snapshot, collect, db, legacy=bad)
    assert mismatch["queue"]["missing_index"] == 1 and "legacy_index_mismatch" in mismatch["blockers"]
    with sqlite3.connect(tmp_path / "rows.sqlite3") as conn:
        conn.execute("update products set current = json_set(current, '$.item.name_ko', '다른 술')")
    with pytest.raises(ValueError, match="source changed"):
        state.verified_view(view, current=True)
    (view / "state.jsonl").write_text("")
    with pytest.raises(ValueError, match="view changed"):
        state.verified_view(view)


def test_review_gate_and_category_specific_questions():
    item = product(category="sake", style_key="junmai")["item"] | dict(
        category="sake", display_level_estimates={"body": 3}, fit_review_fields=["rice_polishing_percent"]
    )
    fields, tasks = state.work_fields(item, {}, set(), False, [])
    assert fields["body"] == "display_only" and "body" not in tasks
    assert fields["rice_polishing_percent"] == "review" and "rice_polishing_percent" not in tasks
    assert "rice_varieties" in tasks and "peat_details" not in tasks
    whisky = dict(item, category="whisky", style_key="single_malt")
    assert {"peat_details", "cask_details"} <= set(state.work_fields(whisky, {}, set(), False, [])[1])
    assert not state.work_fields(whisky, {}, set(), True, [])[1]
    korean = dict(item, category="korean_traditional", style_key="distilled_soju")
    fields, tasks = state.work_fields(korean, {}, set(), False, [])
    assert "ingredient_keys" in tasks and fields["distillation_pressure"] == "alongside"


def test_receipts_are_not_inferred_from_equality_or_aggregate_counts():
    guard = dict(
        category="wine", publish_status="vintage", wine_item_id="p", vintage_year=2016, version_item=OLD
    )
    item = dict(guard, korea_sale_seen=True, updated_at=NEW)
    del item["version_item"]
    readback = dict(korea_sale_seen=True, version_item=NEW)
    key = "korea_sale_seen"
    assert verdict(item, {}, key, True, readback) == "value_only"
    assert verdict(item, guard, key, True, {"checked": 1}) == "matches"
    assert verdict(item, guard, key, True, readback) == "readback_matches"
    assert verdict(item, guard, key, 1, readback) == "different"
    assert verdict(item, dict(guard, vintage_year=2017), key, True, readback) == "identity_changed"
    assert verdict(item, guard, key, True, dict(readback, korea_sale_seen=False)) == "readback_conflict"
    assert verdict(item, guard, key, True, dict(readback, version_item=OLD)) == "matches"


def manual_source(folder, snapshot, **values):
    item = next(lines(snapshot / "items.jsonl"))[1]
    save(folder / "out_1.jsonl", [
        dict(id=item["id"], scope=item["publish_status"], field=k, value=v, result="confirmed",
             catalog_identity=state.identity_stamp(item), reason="manual review")
        for k, v in values.items()
    ])
    with archive(folder.parent.parent / "archive.sqlite3") as conn:
        import_jobs(conn, [folder])


def test_local_intake_rejects_changed_or_unregistered_batch(tmp_path, monkeypatch):
    snapshot, collect, db = setup(tmp_path, monkeypatch)
    job = collect / "2026-12-30_case"
    job.mkdir()
    changes = job / "changes.jsonl"
    row = dict(
        id="a", before={"korea_sale_seen": True}, after={"korea_sale_seen": False}, guard={"category": "wine"}
    )
    manual_source(job, snapshot, korea_sale_seen=False)
    row["sources"] = {"korea_sale_seen": ["out_1.jsonl:1"]}
    save(changes, [row])
    view = tmp_path / "state"
    state.build(view, snapshot, collect, db)
    assert intake.main([str(changes), "--state", str(view)]) == 0
    save(changes, [row, row])  # modified after audit
    with pytest.raises(ValueError, match="stale"):
        intake.main([str(changes), "--state", str(view), "--apply"])
    with sqlite3.connect(tmp_path / "rows.sqlite3") as conn:
        assert (
            json.loads(conn.execute("select current from products").fetchone()[0])["item"]["korea_sale_seen"]
            is True
        )
    save(changes, [row])
    assert intake.main([str(changes), "--state", str(view), "--apply"]) == 0
    assert len(list((tmp_path / "backups").glob("*.sqlite3"))) == 1
    with pytest.raises(ValueError, match="source changed"):
        intake.main([str(changes), "--state", str(view), "--apply"])


def test_develop_preview_checks_the_complete_snapshot_and_stays_offline(tmp_path, monkeypatch):
    snapshot, collect, db = setup(tmp_path, monkeypatch)
    # Use an isolated fake develop export and a read-only revision check.
    info = catalog_snapshot.verified_snapshot(snapshot)
    (snapshot / "snapshot.json").write_text(json.dumps(dict(info, source="develop")))
    monkeypatch.setattr(state, "WORK", tmp_path / "no_local_data")
    raw = (snapshot / "items.jsonl").read_bytes().rstrip()
    stamp = hashlib.md5(hashlib.md5(raw).hexdigest().encode()).hexdigest()

    def read(env, sql):
        assert env == "develop" and sql == catalog_snapshot.STAMP
        return [{"n": 1, "stamp": stamp}]

    monkeypatch.setattr(catalog_snapshot, "_query", lambda: read)
    job = collect / "2026-12-30_case"
    job.mkdir()
    changes = job / "changes.jsonl"
    guard = dict(
        category="wine", publish_status="published", version_item=OLD, wine_item_id=None, vintage_year=None
    )
    save(
        changes,
        [dict(id="a", before={"korea_sale_seen": True}, after={"korea_sale_seen": False}, guard=guard,
              sources={"korea_sale_seen": ["out_1.jsonl:1"]})],
    )
    manual_source(job, snapshot, korea_sale_seen=False)
    view = tmp_path / "state"
    assert state.build(view, snapshot, collect, db)["changes"]["proposed"] == 1
    sql = tmp_path / "apply.sql"
    assert intake.main([str(changes), "--state", str(view), "--sql", str(sql)]) == 0
    rendered = sql.read_text()
    assert "stale item" in rendered and "catalog write mismatch" in rendered
    assert '"producer_id":"producer"' in rendered and "wine_item_id" in rendered


def test_closed_task_requires_the_assigned_bottle_field_and_release(tmp_path):
    from tools.catalog.reconciliation import check_sources

    job = tmp_path / "job"
    job.mkdir()
    save(job / "assignment.json", [dict(status="active")])
    save(
        job / "inputs.jsonl",
        [dict(id="a", fields=["no_process_keys", "aroma_tags"], scope="vintage", parent="p", year=2021)],
    )
    entry = dict(
        id="a", scope="vintage", parent_id="p", vintage_year=2021, field="no_process_keys", result="confirmed", value=["oak_wood"]
    )
    save(job / "out_1.jsonl", [entry, dict(entry, field="aroma_tags", result="deferred")])
    patch = dict(
        id="a",
        after={"production_process_keys": ["oak_wood"]},
        sources={"production_process_keys": ["out_1.jsonl:1"]},
    )
    with pytest.raises(ValueError, match="not closed"):
        check_sources(job, [patch])
    save(job / "assignment.json", [dict(status="closed")])
    check_sources(job, [patch])
    for bad in (
        dict(patch, id="b"),
        dict(patch, sources={}),
        dict(patch, after={"aroma_tags": ["apple"]}, sources={"aroma_tags": ["out_1.jsonl:2"]}),
    ):
        with pytest.raises(ValueError, match="evidence"):
            check_sources(job, [bad])
    save(job / "out_1.jsonl", [dict(entry, vintage_year=2018)])
    with pytest.raises(ValueError, match="scope"):
        check_sources(job, [patch])


def test_output_coverage_distinguishes_rule_scans_from_unrecognized_claims(tmp_path, monkeypatch):
    snapshot, collect, db = setup(tmp_path, monkeypatch)
    job = collect / "2026-12-30_review"
    job.mkdir()
    save(
        job / "out_1.jsonl",
        [
            dict(id="a", rule_result="clear", proposals={}),
            dict(row="b", id=None, why="not the same release"),
            dict(id="a", unrecognized_claim=True),
        ],
    )
    with archive(db) as conn:
        import_jobs(conn, [job])
    result = state.build(tmp_path / "state", snapshot, collect, db)
    assert result["outputs"] == dict(rule_scan=1, unlinked_listing=1, unmapped=1)
    assert result["blockers"] == ["unmapped_results"]


@pytest.mark.parametrize("value,expected,allowed", [
    ("12%", 12, True), ("12%", 43, False), ("12,5%", 12.5, True),
    ("12~14%", 13, False), ("12% / 43%", 12, False), ("12 proof", 12, False),
    (True, 1, False), (None, 12, False),
])
def test_manual_evidence_must_match_before_write(tmp_path, monkeypatch, value, expected, allowed):
    from tools.catalog.reconciliation import check_sources

    snap, collect, db = setup(tmp_path, monkeypatch, product(abv_percent=None))
    job = collect / "2026-12-30_manual"
    job.mkdir()
    patch = dict(id="a", after={"abv_percent": expected}, sources={"abv_percent": ["out_1.jsonl:1"]})
    with pytest.raises(ValueError, match="missing reviewed"):
        check_sources(job, [patch], view=tmp_path)
    manual_source(job, snap, abv_percent=value)
    state.build(tmp_path / "state", snap, collect, db)
    if allowed:
        check_sources(job, [patch], view=tmp_path / "state")
    else:
        with pytest.raises(ValueError, match="evidence"):
            check_sources(job, [patch], view=tmp_path / "state")


def test_normalized_ranges_and_typed_observations():
    from tools.catalog.observations import verify_values

    def verify(key, observed, expected, **metadata):
        patch = dict(after={key: expected}, sources={key: ["out_1.jsonl:1"]})
        verify_values(patch, {key: [dict(field=key, value=observed, **metadata)]})

    verify("abv_text", "12.5% ~ 13%", "12,5–13%")
    verify("grape_shares", {"merlot": "60,5%"}, {"merlot": 60.5})
    verify("rice_polishing_percent", "55%", 55)
    verify("age_statement_years", "12년", 12)
    with pytest.raises(ValueError):
        verify("grape_shares", {"merlot": "60%"}, {"merlot": 100})
    with pytest.raises(ValueError):
        verify("body", "4", 4, scale=10)
    with pytest.raises(ValueError):
        verify("korea_sale_seen", 1, True)


def test_refresh_reuses_local_catalog_and_never_collects_or_assigns(tmp_path, monkeypatch):
    _, collect, db = setup(tmp_path, monkeypatch)
    result = state.refresh(tmp_path / "new", tmp_path / "view", collect, db)
    assert result["catalog"]["source"] == "local"
    assert result["catalog"]["rows"] == 1 and not result["blockers"]
    assert not list(collect.iterdir())
    with pytest.raises(ValueError, match="distinct"):
        state.refresh(tmp_path / "new", tmp_path / "view", collect, db)


def test_legacy_staging_is_opt_in_and_rolls_back_with_the_import(tmp_path, monkeypatch):
    from tools.catalog.queue_import import import_holds

    _, collect, db = setup(tmp_path, monkeypatch)
    job = collect / "old"
    job.mkdir()
    save(job / "work_queue.jsonl", [dict(id="a", scope="published", next_fields=["abv_percent"])])
    save(job / "producer_pending_index.jsonl", [])
    with pytest.raises(ValueError, match="incomplete"), archive(db) as conn:
        assert not conn.execute("select 1 from sqlite_master where name like 'queue_%'").fetchone()
        import_holds(conn, collect, job)
    with archive(db) as conn:
        assert not conn.execute("select 1 from sqlite_master where name like 'queue_%'").fetchone()


def test_queue_import_keeps_holds_without_old_queue_and_detects_new_inputs(tmp_path, monkeypatch):
    from tools.catalog.queue_import import import_holds

    snap, collect, db = setup(tmp_path, monkeypatch)
    old = collect / "old"
    old.mkdir()
    save(old / "work_queue.jsonl", [dict(id="a", scope="published", next_fields=[],
                                        held_fields_requiring_new_evidence=["no_process_keys"])])
    save(old / "producer_pending_index.jsonl", [])
    with archive(db) as conn:
        assert import_holds(conn, collect, old) == 1
        assert import_holds(conn, collect, old) == 0
    old.rename(tmp_path / "retired")
    view = tmp_path / "view"
    assert not state.build(view, snap, collect, db)["blockers"]
    row = next(lines(view / "state.jsonl"))[1]
    assert row["fields"]["process"] == "held"
    assert row["held"] == ["process"]
    assert "no_process_keys" not in row["next_fields"]
    old.mkdir()
    save(old / "work_queue.jsonl", [])
    with pytest.raises(ValueError, match="stale"):
        state.verified_view(view)
    with pytest.raises(ValueError, match="legacy queue"):
        state.build(tmp_path / "next", snap, collect, db)


def test_receipt_uses_actual_committed_normalization_and_exact_job(tmp_path):
    from tools.catalog.reconciliation import batch_key, fetch_receipts, reconcile

    uid = "12345678-1234-1234-1234-123456789012"
    guard = dict(version_item=OLD, category="wine", publish_status="published", vintage_year=None, wine_item_id=None)
    save(tmp_path / "changes.jsonl", [dict(id=uid, before={"name_ko": "old"}, after={"name_ko": "new (700ml)"},
                                          guard=guard)])
    save(tmp_path / "out_1.jsonl", [dict(id=uid, field="name_ko")])
    stored = dict(name_ko="new", other_names=["old"])
    receipt = dict(id=uid, batch=batch_key(tmp_path), stored=stored, version_item=NEW)

    def read(sql):
        assert receipt["batch"] in sql
        return [receipt]

    with pytest.raises(ValueError, match="no complete"):
        fetch_receipts(tmp_path, lambda _: [])
    assert fetch_receipts(tmp_path, read) == fetch_receipts(tmp_path, read) == 1
    item = dict(guard, **stored, updated_at=NEW)
    del item["version_item"]
    assert reconcile({uid: item}, [tmp_path])[1] == {"readback_matches": 2}
    save(tmp_path / "out_1.jsonl", [dict(id=uid, field="other_names")])
    with pytest.raises(ValueError, match="another batch"):
        reconcile({uid: item}, [tmp_path])
