"""Use only synthetic catalogs, including in interrupted subprocesses."""

import json
import sqlite3
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from threading import Barrier

import pytest

from tools.catalog.manage import (
    bootstrap,
    changes,
    develop,
    quality,
    review,
    standardize,
    store,
    work,
)
from tools.catalog.tests import test_managed_catalog as catalog

catalog_path = catalog.path
ID = catalog.ID
OTHER = "40000000-0000-0000-0000-000000000002"
CHILD = "40000000-0000-0000-0000-000000000003"
SIGN = {"owner": "tester", "reason": "checked bottle"}


def add_bottle(db, uid, **updates):
    row = catalog.sample() | {"id": uid, "name_ko": "다른 상품", "name_en": "Another Wine"} | updates
    db.execute(store.insert_sql("item", store.ITEM), store.bind(row, store.ITEM))
    db.execute(
        store.insert_sql("tasting", ("id", *store.TASTING)), (uid, *store.bind(row, store.TASTING))
    )
    db.execute("insert into inspection values(?,0,0,'{}',null)", (uid,))


def test_busy_bottle_does_not_create_a_review_that_blocks_its_current_job(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        task = work.claim(db, "strength", 1, 1)[0]
        fid = catalog.observe(db, "sweetness", 4, scale=5)
        assert changes.decide(db, [fid], **SIGN)["status"] == "blocked"
        work.check_packet(db, "strength", {1: task})
        work.cancel(db, "strength")
        batch = catalog.accept(db, fid)["batch"]
        other = catalog.observe(db, "abv_percent", "12%")
        assert changes.decide(db, [other], **SIGN)["status"] == "blocked"
        assert not db.execute("select 1 from review").fetchone()
        assert batch in develop.render(db, batch)
        assert bootstrap.verify(db)["finding"] == 2


def test_two_sessions_accepting_one_preview_only_commit_once(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        fid = catalog.observe(db, "abv_percent", "13%")
        stamp = changes.preview(db, [fid])["batch"]
    start = Barrier(2)

    def apply():
        start.wait(timeout=15)
        try:
            with store.connect(catalog_path, write=True) as db:
                return changes.decide(db, [fid], **SIGN, expected=stamp)["status"]
        except ValueError as exc:
            assert "expected open findings" in str(exc)
            return "stale"

    with ThreadPoolExecutor(max_workers=2) as pool:
        futures = [pool.submit(apply) for _ in range(2)]
        assert sorted(f.result() for f in futures) == ["pending_dev", "stale"]
    with store.connect(catalog_path) as db:
        assert bootstrap.verify(db)["delivery"] == 1
        assert db.execute("select count(*) from event where kind='accepted'").fetchone()[0] == 1
        assert develop.pending(db, stamp)[2] == {"abv_percent": 13}


def test_process_death_during_delivery_leaves_a_readable_precommit_catalog(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        fid = catalog.observe(db, "abv_percent", "13%")
    # Force uncommitted pages out of memory. No exception handler or connection close runs.
    script = """
import os, sys
from tools.catalog.manage import store
from tools.catalog.tests.test_managed_catalog import accept
with store.connect(sys.argv[1], write=True) as db:
    db.execute('pragma cache_size=1')
    accept(db, int(sys.argv[2]))
    for _ in range(12):
        db.execute("insert into event(kind,detail) values('spill', ?)", ('["' + 'x'*4096 + '"]',))
    os._exit(73)
"""
    proc = subprocess.run(
        [sys.executable, "-c", script, str(catalog_path), str(fid)], check=False, timeout=45
    )
    assert proc.returncode == 73
    with store.connect(catalog_path) as db:
        assert bootstrap.verify(db)["delivery"] == 0
        assert store.flat(store.product(db, ID)) == catalog.sample()
        assert db.execute("select status from finding").fetchone()[0] == "review"
        assert not db.execute("select 1 from event").fetchone()
        with pytest.raises(sqlite3.OperationalError, match="readonly"):
            db.execute("update item set abv_percent=9")
    with store.connect(catalog_path, write=True) as db:
        assert catalog.accept(db, fid)["status"] == "pending_dev"


def test_failed_local_confirmation_can_be_retried_without_a_second_delivery(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        batch = catalog.accept(db, catalog.observe(db, "abv_percent", "12%"))["batch"]
        uid, original, patch = develop.pending(db, batch)
        actual = original | patch | {"updated_at": catalog.NEW}
        receipt = {
            "id": uid,
            "batch": batch,
            "stored": patch,
            "version_item": catalog.NEW,
            "version_profile": actual["updated_profile"],
            "line": json.dumps(actual),
        }
    with pytest.raises(RuntimeError), store.connect(catalog_path, write=True) as db:
        develop.confirm(db, batch, lambda _: [receipt])
        raise RuntimeError("interrupted before local commit")
    with store.connect(catalog_path, write=True) as db:
        assert develop.pending(db, batch)[2] == patch
        assert develop.confirm(db, batch, lambda _: [receipt])["status"] == "confirmed"
        for call in (develop.confirm, develop.render):
            with pytest.raises(ValueError, match="no pending"):
                call(db, batch)
        assert db.execute("select count(*) from event where kind='dev_confirmed'").fetchone()[0] == 1
        assert bootstrap.verify(db)["delivery"] == 1


def test_vintage_conflict_blocks_pending_parent_title_at_delivery(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        db.execute("update item set name_ko='다 빈치 끼안티 리제르바'")
        basis = standardize.run(db)["basis"]
        standardize.run(db, basis, "tester", "spelling")
        batch = db.execute("select batch from delivery").fetchone()[0]
        add_bottle(
            db,
            CHILD,
            wine_item_id=ID,
            publish_status="vintage",
            vintage_year=2020,
            style_key="white_wine",
        )
        with pytest.raises(ValueError, match="C5"):
            develop.render(db, batch)
        assert develop.pending(db, batch)[0] == ID
        db.execute("update item set style_key='red_wine' where id=?", (CHILD,))
        assert batch in develop.render(db, batch)


def test_standardization_excludes_broken_family_and_pending_items_only(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        db.execute("update item set name_ko='다 빈치 끼안티 리제르바'")
        add_bottle(
            db,
            CHILD,
            wine_item_id=ID,
            publish_status="vintage",
            vintage_year=2020,
            style_key="white_wine",
        )
        add_bottle(db, OTHER, grape_variety_keys=["shiraz"])
        preview = standardize.run(db)
        assert preview["eligible"] == 1
        assert preview["titles"] == 0
        assert preview["grapes"] == 1


def test_held_delivery_survives_unrelated_quality_scan_and_standardization(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        quality.scan(db, apply=True)
        batch = catalog.accept(db, catalog.observe(db, "abv_percent", "12%"))["batch"]
        review.update(db, ID, 0, "보류", "tester", "unresolved grape", "check label")
        add_bottle(db, OTHER, grape_variety_keys=["shiraz"])
        add_bottle(
            db, CHILD, name_en="Test C", name_ko="검수 대상", grape_variety_keys=["unknown_variety"]
        )
        before = develop.pending(db, batch)
        held = tuple(db.execute("select * from review where item=?", (ID,)).fetchone())
    with store.connect(catalog_path, write=True) as db:
        result = standardize.run(db)
        assert result["eligible"] == 1
        assert standardize.run(db, result["basis"], "tester", "synonym")["pending_dev"] == 1
        assert quality.scan(db, apply=True)["applied"]
        assert not quality.scan(db, apply=True)["applied"]
    with store.connect(catalog_path) as db:
        assert develop.pending(db, batch) == before
        assert tuple(db.execute("select * from review where item=?", (ID,)).fetchone()) == held
        with pytest.raises(ValueError, match="reopened review"):
            develop.render(db, batch)
        assert bootstrap.verify(db)["delivery"] == 2
        assert not db.execute("select 1 from available where item in (?,?)", (ID, OTHER)).fetchone()
        assert db.execute("select status from review where item=?", (CHILD,)).fetchone()[0] == "대기"


def test_backup_recovers_review_evidence_claim_and_unsent_change_together(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        batch = catalog.accept(db, catalog.observe(db, "sweetness", 4, scale=5))["batch"]
        review.update(db, ID, 0, "보류", "tester", "different label", "photo")
        add_bottle(db, OTHER)
        db.execute("insert into field_work values(?,'abv_percent','missing')", (OTHER,))
        tasks = work.claim(db, "restore-work", 1, 1)
        assert tasks[0]["id"] == OTHER
    with store.connect(catalog_path) as db:
        counts = bootstrap.verify(db)
        assert counts["record"] and counts["document"]
        backed_up = store.backup(db, "test interrupted work")
    with store.connect(catalog_path, write=True) as db:
        work.cancel(db, "restore-work")
    with store.connect(backed_up) as db:
        assert bootstrap.verify(db) == counts
        assert work.packet(db, "restore-work") == tasks
        assert not db.execute("select 1 from available").fetchone()
        assert db.execute("select status, memo from review").fetchone()[:] == ("보류", "different label")
        assert develop.pending(db, batch)[2]["sweetness"] == 4
        assert db.execute("select count(*) from event where kind='accepted'").fetchone()[0] == 1


def test_replayed_result_or_changed_bottle_cannot_close_another_job(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        task = work.claim(db, "sample", 1, 1)[0]
        tasks = {1: task}
        raw = {
            1: {
                "id": ID,
                "answers": {"abv_percent": {"value": "13%"}},
                "evidence": [
                    {"field": "abv_percent", "url": "https://example.org/bottle", "note": "13% on label"}
                ],
            }
        }
        rows = [
            {
                "id": ID,
                "scope": "published",
                "case": 1,
                "field": "abv_percent",
                "value": "13%",
                "parent_id": None,
                "vintage_year": None,
                "catalog_identity": task["catalog_identity"],
                "result": "confirmed",
            }
        ]
    with store.connect(catalog_path, write=True) as db:
        db.execute("update item set name_en='Another edition'")
        with pytest.raises(ValueError, match="requires review"):
            work.finish(db, "sample", tasks, raw, rows)
        assert bootstrap.verify(db)["claim"] == 1
        assert not db.execute("select 1 from record").fetchone()
        db.execute("update item set name_en=?", (catalog.sample()["name_en"],))
        work.finish(db, "sample", tasks, raw, rows)
        before = bootstrap.verify(db)
    with store.connect(catalog_path, write=True) as db:
        with pytest.raises(ValueError, match="no active assignment"):
            work.finish(db, "sample", tasks, raw, rows)
        assert bootstrap.verify(db) == before
        assert before["finding"] == 1 and before["claim"] == 0
        assert not db.execute("select 1 from delivery").fetchone()


def test_pending_family_cannot_be_standardized_via_a_sibling(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        catalog.accept(db, catalog.observe(db, "abv_percent", "13%"))
        add_bottle(
            db,
            CHILD,
            wine_item_id=ID,
            publish_status="vintage",
            vintage_year=2020,
            grape_variety_keys=["shiraz"],
        )
        assert standardize.run(db)["eligible"] == 0
        db.execute("update item set name_ko='다 빈치 끼안티 리제르바' where id=?", (CHILD,))
        assert not standardize.run(db)["eligible"]
        # A normal inspection can run while this family is waiting for delivery.
        assert not quality.scan(db, apply=True)["delta"]["upgrade"]
        assert not standardize.run(db)["eligible"]
        assert db.execute("select count(*) from delivery where receipt is null").fetchone()[0] == 1


def test_pending_delivery_blocks_a_real_schema_upgrade(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        batch = catalog.accept(db, catalog.observe(db, "abv_percent", "13%"))["batch"]
        db.execute("update catalog_meta set version=1")
    with store.connect(catalog_path, write=True, upgrading=True) as db:
        assert quality.scan(db)["delta"]["upgrade"]
        with pytest.raises(ValueError, match="before upgrading"):
            quality.scan(db, apply=True)
        assert db.total_changes == 0
        assert develop.pending(db, batch)[0] == ID


def test_reopened_manual_review_keeps_new_reason_and_prior_history(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        review.update(db, ID, 0, "대기", "a", "first issue")
        review.update(db, ID, 1, "해소", "a", "checked")
        review.update(db, ID, 2, "대기", "b", "new issue")
        row = db.execute("select revision,status,reasons from review").fetchone()
        assert row["revision"] == 3 and row["status"] == "대기"
        assert json.loads(row["reasons"]) == ["new issue"]
        history = [json.loads(r[0])["memo"] for r in db.execute("select detail from event order by seq")]
        assert history == ["first issue", "checked", "new issue"]


def test_unconfirmed_old_title_stays_reserved_until_readback():
    original = catalog.sample() | {"name_ko": "포도원 소나무"}
    edited = original | {"name_ko": "하늘 포도원"}
    other = original | {"id": OTHER, "name_ko": "포도원 소나므", "name_en": "Estate B"}
    items = {ID: edited, OTHER: other}
    proposed = {OTHER: other | {"name_ko": original["name_ko"]}}
    assert standardize.title_conflicts(items, proposed, pending=[(ID, original)]) == {OTHER}
    assert not standardize.title_conflicts(items, proposed)


def test_photo_leads_compare_only_distinct_families_and_preserve_reviews(catalog_path, monkeypatch, tmp_path):
    import hashlib

    with store.connect(catalog_path, write=True) as db:
        db.execute("update item set abv_percent=13 where id=?", (ID,))
        add_bottle(db, OTHER, abv_percent=15.5)
        add_bottle(db, CHILD, wine_item_id=ID, publish_status="vintage", vintage_year=2020)
        for uid in (ID, OTHER, CHILD):
            media = dict(media_path=f"wine/{uid}.webp", publish_status="published")
            db.execute("insert into reference values('media',?,?,?)", (uid, uid, json.dumps(media)))
        stamp = hashlib.md5("\n".join(f"{uid}|wine/{uid}.webp" for uid in (ID, OTHER, CHILD)).encode()).hexdigest()
        result = dict(total=3, checked=3, stamp=stamp, groups=[[ID, OTHER]])
        original = develop.photo_groups
        with pytest.raises(ValueError, match="photo inventory"):
            original(db, lambda _: [dict(result, checked=2)])
        with pytest.raises(ValueError, match="photo inventory"):
            original(db, lambda _: [dict(result, stamp="changed")])
        monkeypatch.setattr(develop, "photo_groups", lambda db: original(db, lambda _: [result]))
        before = db.total_changes
        baseline = quality.scan(db)
        out = tmp_path / "quality.csv"
        report = quality.scan(db, photos=True, out=out)
        assert report["affected"]["상품 사진 중복 후보"] == 2
        assert "도수 차이" in out.read_text(encoding="utf-8-sig")
        assert report["delta"] == baseline["delta"] and db.total_changes == before
        result["groups"] = [[ID, CHILD]]
        assert not quality.scan(db, photos=True)["affected"].get("상품 사진 중복 후보")
        assert not db.execute("select 1 from review").fetchone()


def test_same_strength_does_not_hide_shared_photos():
    items = {uid: dict(id=uid, category="sake", publish_status="published",
                      abv_percent=14, rice_polishing_percent=50) for uid in (ID, OTHER)}
    clues = list(quality.photo_clues(items, [[ID, OTHER]]))
    assert len(clues) == 2 and all(c[3] == "라벨과 판본 대조" for c in clues)


def batch_findings(db):
    from tools.catalog import evidence_store

    add_bottle(db, OTHER)
    ids = []
    for uid in (ID, OTHER):
        row = store.flat(store.product(db, uid))
        evidence_store.capture(db, dict(
            id=uid, scope="published", field="aroma_tags", job="aromas", origin=uid,
            value=["레몬"], collected_at="2026-12-31", url="https://example.org/bottle",
            catalog_identity=work.identity(row),
        ))
        ids.append(changes.consider(db, db.execute("select max(id) from record").fetchone()[0]))
    return ids


def test_grouped_review_backs_up_and_recomputes_once_with_individual_deliveries(catalog_path, monkeypatch):
    from tools.catalog.manage import terms

    with store.connect(catalog_path, write=True) as db:
        ids = batch_findings(db)
        calls = []
        backup, refresh = store.backup, terms.refresh

        def count_backup(db, note):
            calls.append("backup")
            return backup(db, note)

        def count_refresh(db):
            calls.append("refresh")
            return refresh(db)

        monkeypatch.setattr(store, "backup", count_backup)
        monkeypatch.setattr(terms, "refresh", count_refresh)
        before = db.total_changes
        plan = changes.decide_many(db, ids, **SIGN)
        assert len(plan["products"]) == 2 and plan["status"] == "preview"
        assert db.total_changes == before and not calls
        with pytest.raises(ValueError, match="distinct"):
            changes.decide_many(db, [ids[0], ids[0]], **SIGN)
        with pytest.raises(ValueError, match="preview changed"):
            changes.decide_many(db, ids[:1], expected=plan["batch"], **SIGN)
        assert db.total_changes == before and not calls
        result = changes.decide_many(db, ids[::-1], expected=plan["batch"], **SIGN)
        assert calls == ["backup", "refresh"]
        assert {p["id"] for p in result["products"]} == {ID, OTHER}
        for item in result["products"]:
            assert item["status"] == "pending_dev"
            assert item["batch"] in develop.render(db, item["batch"])
        assert db.execute("select count(*) from finding where status='applied'").fetchone()[0] == 2
        assert db.execute("select count(*) from event where kind='accepted'").fetchone()[0] == 2


def test_grouped_review_never_keeps_a_partial_write(catalog_path, monkeypatch):
    from tools.catalog.manage import terms

    with store.connect(catalog_path, write=True) as db:
        ids = batch_findings(db)
        plan = changes.decide_many(db, ids, **SIGN)
        original = [store.product(db, u) for u in (ID, OTHER)]
        def interrupted(db):
            assert db.execute("select count(*) from delivery").fetchone()[0] == 2
            raise ValueError("refresh interrupted")
        monkeypatch.setattr(terms, "refresh", interrupted)
        with pytest.raises(ValueError, match="refresh interrupted"):
            changes.decide_many(db, ids, expected=plan["batch"], **SIGN)
        assert [store.product(db, u) for u in (ID, OTHER)] == original
        assert db.execute("select count(*) from finding where status='review'").fetchone()[0] == 2
        assert not db.execute("select 1 from delivery").fetchone()
        assert not db.execute("select 1 from event where kind='accepted'").fetchone()
        review.flag(db, OTHER, "recheck edition")
        with pytest.raises(changes.WorkBlocked, match="open product review"):
            changes.decide_many(db, ids, expected=plan["batch"], **SIGN)
