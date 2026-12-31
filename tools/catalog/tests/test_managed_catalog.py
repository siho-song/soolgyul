import json
import sqlite3
from concurrent.futures import ThreadPoolExecutor
from contextlib import closing

import pytest

from tools.catalog import catalog_snapshot, evidence_store, intake, queue_import
from tools.catalog.field_rules import check
from tools.catalog.manage import bootstrap, changes, develop, fields, quality, review, store, work
from tools.catalog.tests.test_catalog_state import NEW, OLD, product

ID = "40000000-0000-0000-0000-000000000001"


def sample():
    example = product(ID, abv_percent=None)
    row = dict.fromkeys((*store.ITEM, *store.PRODUCER, *store.TASTING))
    row.update(example["item"])
    row.update({k: v for k, v in example.items() if k in store.TASTING})
    row.update(
        category="wine",
        abv_needs_review=False,
        suggested_price_estimated=False,
        updated_profile=OLD,
        has_profile=True,
        other_names=[],
        fit_review_fields=[],
        making_amounts={},
        display_level_estimates={"sweetness": 3},
    )
    return row


@pytest.fixture()
def path(tmp_path):
    path = tmp_path / "rows.sqlite3"
    with closing(sqlite3.connect(path)) as db:
        db.executescript(evidence_store.SCHEMA)
        db.execute("pragma foreign_keys=on")
        store.schema(db)
        db.execute("insert into catalog_meta values(1,?,'{}',current_timestamp)", (store.VERSION,))
        db.executemany("insert into dictionary values(?,?)", store.books().items())
        bootstrap.insert_items(db, [sample()])
        db.execute("insert into inspection values(?,0,0,'{}',null)", (ID,))
        db.execute("insert into field_work values(?,'abv_percent','missing')", (ID,))
        db.execute("insert into field_work values(?,'sweetness','display_only')", (ID,))
        db.commit()
    return path


def observe(db, key, value, **args):
    row = store.flat(store.product(db, ID))
    obs = dict(
        id=ID,
        scope="published",
        field=key,
        job="example-" + key,
        origin="1",
        value=value,
        collected_at="2026-12-21",
        url="https://example.org/wine",
        catalog_identity=work.identity(row),
    )
    evidence_store.capture(db, obs | args)
    return changes.consider(db, db.execute("select max(id) from record").fetchone()[0])


def accept(db, *ids):
    sign = dict(owner="test", reason="directly compared")
    plan = changes.decide(db, ids, **sign)
    assert plan["status"] == "preview", plan
    return changes.decide(db, ids, expected=plan["batch"], **sign)


def test_roundtrip_and_readonly_legacy(path):
    assert json.loads(next(catalog_snapshot.local_lines(path))) == sample()
    with store.connect(path, write=True) as db:
        assert check.check(
            [dict(item=dict(sample(), category={"category_key": "wine"}))], check.Vocab.load()
        )
        with pytest.raises(sqlite3.OperationalError):
            db.execute("update products set current='{}'")
        with pytest.raises(sqlite3.IntegrityError):
            db.execute("update tasting set sweetness=4")
        with pytest.raises(sqlite3.IntegrityError):
            db.execute("update item set abv_percent=120")
        with pytest.raises(ValueError):
            intake._save_batch(db, path, {})
        with pytest.raises(ValueError):
            bootstrap.initialize(path, path, path)


def test_concurrent_ownership_recovery_and_close(path, tmp_path):
    def take(job):
        with store.connect(path, write=True) as db:
            return work.claim(db, job, 1, 1)

    with ThreadPoolExecutor(max_workers=2) as pool:
        a, b = pool.map(take, ["first", "next"])
    assert sorted(map(len, (a, b))) == [0, 1]
    name = "first" if a else "next"
    with store.connect(path, write=True) as db:
        assert work.export_packet(db, tmp_path / name)["selected_fields"] == 1
        work.cancel(db, name)
        tasks = work.claim(db, "recover", 1, 1)
        with pytest.raises(ValueError):
            work.check_packet(db, "recover", {1: dict(tasks[0], scope="vintage")})
        with pytest.raises(ValueError):
            work.finish(db, "recover", {1: tasks[0]}, {}, [])
        assert work.packet(db, "recover") == tasks
        answer = dict(
            id=ID,
            scope="published",
            case=1,
            field="abv_percent",
            value="13%",
            parent_id=None,
            vintage_year=None,
            catalog_identity=tasks[0]["catalog_identity"],
            result="confirmed",
        )
        raw = {
            1: dict(
                id=ID,
                answers={"abv_percent": {"value": "13%"}},
                evidence=[dict(url="https://example.org/wine", note="test", field="abv_percent")],
            )
        }
        work.finish(db, "recover", {1: tasks[0]}, raw, [answer])
        assert store.product(db, ID)["item"]["abv_percent"] is None
        assert not work.claim(db, "another", 1, 1)
        assert db.execute("select count(*) from finding where status='review'").fetchone()[0] == 1
        assert db.execute("select count(*) from record where kind='decision'").fetchone()[0] == 1


@pytest.mark.parametrize(
    "key,val,meta",
    [
        ("grape_shares", {"merlot": "70%", "cabernet_sauvignon": "50%"}, {}),
        ("grape_variety_keys", ["unknown_grape"], {}),
        ("sweetness", 3, {"scale": 10}),
        ("sweetness", 3, {"scale": 5, "estimated": True}),
        ("abv_percent", "about 12", {}),
        ("abv_percent", "90%", {}),
        ("abv_percent", "13%", {"risks": ["conflict"]}),
    ],
)
def test_invalid_inputs_are_reviewable_without_mutation(path, key, val, meta):
    with store.connect(path, write=True) as db:
        ids = [observe(db, key, val, **meta)]
        if key == "grape_shares":
            ids.append(observe(db, "grape_variety_keys", list(val)))
        response = changes.decide(db, ids, owner="test", reason="checking")
        assert response["status"] == "review"
        if key == "grape_shares":
            assert "C4" in response["reason"]
        if key == "grape_variety_keys":
            assert db.execute(
                "select 1 from term_review where json_extract(detail,'$.key')='unknown_grape'"
            ).fetchone()
        assert store.flat(store.product(db, ID)) == sample()
        assert not db.execute("select 1 from delivery").fetchone()
        assert not db.execute("select 1 from available").fetchone()


def test_reviewer_version_and_stale_identity(path):
    with store.connect(path, write=True) as db:
        with pytest.raises(ValueError):
            observe(db, "abv_percent", "11%", catalog_identity="wrong")
        review.update(db, ID, 0, "보류", "a", "source conflict", "wait for label")
        with pytest.raises(ValueError):
            review.update(db, ID, 0, "대기", "b", "other")
        assert not work.claim(db, "no", 1, 1)
        with pytest.raises(ValueError):
            review.update(db, ID, 1, "보류", "b", "missing condition")
        review.update(db, ID, 1, "해소", "a", "resolved")


def test_preview_no_implicit_write_and_failed_review_rolls_back(path):
    with store.connect(path, write=True) as db:
        fid = observe(db, "abv_percent", "12,5–13%")
        plan = changes.preview(db, [fid])
        assert store.flat(store.product(db, ID)) == sample()
        assert plan["patch"] == {"abv_min_percent": 12.5, "abv_max_percent": 13.0}
        with pytest.raises(ValueError, match="preview changed"):
            changes.decide(db, [fid], expected="stale", owner="test", reason="test")
    with pytest.raises(RuntimeError), store.connect(path, write=True) as db:
        accept(db, fid)
        raise RuntimeError("interrupted")
    with store.connect(path) as db:
        assert store.flat(store.product(db, ID)) == sample()
        assert not db.execute("select 1 from delivery").fetchone()


@pytest.mark.parametrize("sensory", [False, True])
def test_dev_projection_exact_receipt_and_recovery(path, sensory):
    with store.connect(path, write=True) as db:
        fid = observe(db, "sweetness", 4, scale=5) if sensory else observe(db, "abv_percent", "12.5%")
        batch = accept(db, fid)["batch"]
        sql = develop.render(db, batch)
        assert "example.org" not in sql and "review" not in sql and "catalog_data.receipts" in sql
        assert "display_level_estimates=src" not in sql
        row = store.flat(store.product(db, ID))
        if sensory:
            assert row["display_level_estimates"] == {} and row["sweetness"] == 4
        patch = json.loads(db.execute("select patch from delivery").fetchone()[0])
        row["updated_profile" if sensory else "updated_at"] = NEW
        receipt = dict(
            id=ID,
            batch=batch,
            stored=patch,
            line=json.dumps(row),
            version_item=row["updated_at"],
            version_profile=row["updated_profile"],
        )
        for fake in (
            [],
            [dict(receipt, stored={})],
            [dict(receipt, batch="other")],
            [dict(receipt, line=json.dumps(sample()))],
            [dict(receipt, version_item=OLD, version_profile=OLD)],
        ):
            with pytest.raises(ValueError):
                develop.confirm(db, batch, lambda sql: fake)
        assert not db.execute("select 1 from delivery where receipt is not null").fetchone()
        develop.confirm(db, batch, lambda sql: [receipt])
        with pytest.raises(ValueError):
            develop.render(db, batch)
    with store.connect(next((path.parent / "backups").glob("*.sqlite3"))) as restored:
        assert store.flat(store.product(restored, ID)) == sample()


def test_dev_changes_are_isolated_and_never_adopted_by_name(path, monkeypatch):
    import hashlib

    changed = dict(sample(), name_ko="another name")
    new = dict(sample(), id="50000000-0000-0000-0000-000000000001")
    with store.connect(path, write=True) as db:
        initial = hashlib.md5(json.dumps(sample()).encode()).hexdigest()
        db.execute("update inspection set dev_digest=?", (initial,))
        monkeypatch.setattr(catalog_snapshot, "develop_lines", lambda read: map(json.dumps, [new, changed]))
        assert develop.compare(db, lambda sql: []) == {"new": 1, "changed": 1}
        assert not work.claim(db, "stale", 1, 1)
        assert store.flat(store.product(db, ID)) == sample()
        assert db.execute("select count(*) from item").fetchone()[0] == 1
        monkeypatch.setattr(catalog_snapshot, "develop_lines", lambda read: map(json.dumps, [new]))
        assert develop.compare(db, lambda sql: []) == {"new": 1, "missing": 1}
        result = [dict(n=1, stamp=hashlib.md5(initial.encode()).hexdigest())]
        assert develop.compare(db, lambda sql: result) == {}
        assert work.claim(db, "ready", 1, 1)


def test_estimates_and_exceptions_need_explicit_route(path):
    with store.connect(path, write=True) as db:
        assert work.claim(db, "direct", 1, 1)[0]["fields"] == ["abv_percent"]
        assert work.claim(db, "legacy", 1, 1, estimates=True)[0]["fields"] == ["sweetness"]
        work.cancel(db, "legacy")
        work.cancel(db, "direct")
        db.execute("update inspection set identity_hold=1")
        assert not work.claim(db, "no", 1, 1)
        fid = observe(db, "identity", True)
        changes.resolve_identity(db, fid, "someone", "checked label")
        assert work.claim(db, "ready", 1, 1)


def test_review_files_are_output_only_and_history_is_preserved(path, tmp_path):
    with store.connect(path, write=True) as db:
        review.update(db, ID, 0, "대기", "test", "check")
        out = tmp_path / "export.csv"
        review.export(db, out)
        with pytest.raises(FileExistsError):
            review.export(db, out)
        out.chmod(0o600)
        out.write_text("edited")
        assert db.execute("select status from review").fetchone()[0] == "대기"
        with pytest.raises(sqlite3.IntegrityError):
            db.execute("delete from event")
        with pytest.raises(ValueError):
            review.update(db, ID, 1, "해소", "test", "")


def test_dictionary_release_mismatch_blocks_work_and_stale_term_review(path):
    from tools.catalog.manage import terms

    with store.connect(path, write=True) as db:
        db.execute("insert into term_review values('basis','internal','{}',null)")
        terms.decide(db, "basis", "held", "test", "missing", "wait for evidence")
        with pytest.raises(ValueError):
            terms.decide(db, "basis", "previous", "test", "override", "")
        db.execute("update dictionary set body='{}' where path='catalog/dictionary/wine.json'")
    with pytest.raises(ValueError, match="dictionary"), store.connect(path, write=True):
        pass


def test_approval_blocks_hidden_estimates_wrong_units_and_other_bottles(path):
    with store.connect(path, write=True) as db:
        fid = observe(db, "abv_percent", 80, unit="proof")
        with pytest.raises(ValueError, match="unit"):
            changes.preview(db, [fid])
        changes.reject(db, fid, "units", "reviewer")
        assert db.execute("select route from field_work where field='abv_percent'").fetchone()[0] == "held"
        with pytest.raises(ValueError):
            changes.preview(db, [fid])


def test_unrelated_review_does_not_authorize_a_write(path):
    with store.connect(path, write=True) as db:
        fid = observe(db, "abv_percent", "11%")
        preview = changes.preview(db, [fid])
        review.update(db, ID, 0, "재확인", "another", "recheck")
        with pytest.raises(ValueError, match="preview changed"):
            changes.decide(db, [fid], expected=preview["batch"], owner="test", reason="checked")


def test_consistency_check_detects_a_lost_reservation(path):
    with store.connect(path, write=True) as db:
        assert work.claim(db, "job", 2, 1)
        db.execute("delete from claim")
        with pytest.raises(ValueError, match="reservations"):
            bootstrap.verify(db)


def test_private_history_retains_origins_not_a_second_catalog(path, tmp_path):
    from tools.catalog.manage import history

    a = b'{"id":"retired","sweetness":5}\n' * 100
    b = b"different year"
    with store.connect(path, write=True) as db:
        current = store.product(db, ID)
        for src in ("local", "storage", "storage"):
            key = history.save(
                db,
                src,
                "old.jsonl",
                a,
                expected=evidence_store.digest(a),
                positions=[(ID, 1), ("retired", 2)],
            )
        new = history.save(db, "storage", "old.jsonl", b, expected=evidence_store.digest(b))
        assert key != new
        assert history.verify(db) == dict(files=3, contents=2, positions=2, bytes=len(a) + len(b))
        assert len(history.sources(db, item=ID)["files"]) == 2
        assert history.sources(db, item="retired", limit=1)["more"]
        assert not history.sources(db, item="unknown")["files"]
        assert not history.sources(db, match="unrecorded")["files"]
        assert store.product(db, ID) == current
        assert db.execute("select count(*) from record").fetchone()[0] == 0
    with store.connect(path) as db:
        out = tmp_path / "private.jsonl"
        history.restore(db, key, out)
        assert out.read_bytes() == a
        assert out.stat().st_mode & 0o077 == 0
        with pytest.raises(FileExistsError):
            history.restore(db, new, out)
        with pytest.raises(ValueError):
            history.read(db, -1)
    with store.connect(path, write=True) as db:
        with pytest.raises(ValueError, match="changed"):
            history.save(db, "storage", "old.jsonl", a, expected=evidence_store.digest(b))
        db.execute("update archive_content set body=x'01' where id=?", (new,))
        with pytest.raises(ValueError, match="damaged"):
            history.verify(db)


@pytest.mark.parametrize("form", ["jsonl", "array", "packed"])
def test_archive_restore_extracts_only_requested_row(path, tmp_path, form):
    import gzip
    from tools.catalog.manage import history

    rows = [{"item_id": "old", "text": "단맛" * 220000}, {"item_id": ID, "value": 3.52}]
    original = (
        json.dumps(rows, ensure_ascii=False)
        if form == "array"
        else "\n".join(json.dumps(r, ensure_ascii=False) for r in rows)
    ).encode()
    if form == "packed":
        original = gzip.compress(original)
    with store.connect(path, write=True) as db:
        key = history.save(
            db,
            "historical",
            "observations",
            original,
            expected=evidence_store.digest(original),
            positions=[("old", 1), (ID, 2)],
        )
    with store.connect(path) as db:
        out = tmp_path / "one.json"
        history.restore(db, key, out, position=2)
        assert json.loads(out.read_bytes()) == rows[1]
        with pytest.raises(ValueError, match="unknown archive row"):
            history.restore(db, key, tmp_path / "absent", position=3)


def test_current_catalog_never_recreates_staging_or_reopens_import(path, tmp_path):
    legacy = tmp_path / "old"
    legacy.mkdir()
    (legacy / "work_queue.jsonl").touch()
    with store.connect(path, write=True) as db:
        with pytest.raises(ValueError, match="managed catalog"):
            queue_import.import_holds(db, tmp_path, legacy)
        assert not db.execute("select 1 from sqlite_master where name like 'queue_%'").fetchone()
        statements = []
        db.set_trace_callback(statements.append)
        assert not quality.scan(db, apply=True)["delta"]["upgrade"]
        assert not any("queue_scope" in s or "queue_import" in s for s in statements)


def test_restoring_an_incomplete_queue_never_changes_the_catalog(path):
    with store.connect(path, write=True) as db:
        db.execute("update catalog_meta set version=1")
        queue_import._create_tables(db)
        db.execute("drop table queue_scope")
    with store.connect(path, write=True, upgrading=True) as db:
        with pytest.raises(ValueError, match="incomplete queue import"):
            quality.scan(db, apply=True)
        assert db.total_changes == 0


def test_quality_retires_queue_without_overwriting_holds_or_facts(path, tmp_path):
    with store.connect(path, write=True) as db:
        db.execute("update catalog_meta set version=1")
        queue_import._create_tables(db)
        db.execute("insert into queue_import values(1,'old','{}',1)")
        db.execute(
            """insert into queue_scope values(?,'wine','published',null,null,'["sweetness"]')""", (ID,)
        )
        db.execute("""update inspection set detail='{"held":["abv_percent"]}'""")
        review.update(db, ID, 0, "보류", "기존 담당", "보류", "자료 대조")
    with pytest.raises(ValueError, match="incompatible"), store.connect(path):
        pass
    with store.connect(path, upgrading=True) as db:
        before = store.product(db, ID)
        report = quality.scan(db, out=tmp_path / "audit.csv")
        assert report["affected"]["감각 추정"] == 1
        assert report["delta"]["upgrade"]
        assert db.total_changes == 0
    with store.connect(path, write=True, upgrading=True) as db:
        assert quality.scan(db, apply=True)["applied"]
    with store.connect(path, write=True) as db:
        assert not db.execute("select 1 from sqlite_master where name like 'queue_%'").fetchone()
        assert not any(quality.scan(db, apply=True)["delta"].values())
        assert db.total_changes == 0
        assert store.product(db, ID) == before
        assert tuple(db.execute("select status,owner,revision from review").fetchone()) == (
            "보류",
            "기존 담당",
            1,
        )
        review.refresh_fields(db, ID, store.flat(before), [])
        routes = dict(db.execute("select field,route from field_work"))
        assert routes["sweetness"] == routes["abv_percent"] == "held"
        assert not db.execute("select 1 from available").fetchone()


def test_audit_no_claim_loss_or_cross_scope_holds(path):
    with store.connect(path, write=True) as db:
        tasks = work.claim(db, "claimed", 1, 1)
        with pytest.raises(ValueError, match="active"):
            quality.scan(db, apply=True)
        assert work.packet(db, "claimed") == tasks
        work.cancel(db, "claimed")
        db.execute("update catalog_meta set version=1")
        queue_import._create_tables(db)
        db.execute("insert into queue_import values(1,'old','{}',1)")
        db.execute("""insert into queue_scope values(?,'wine','vintage','p',2002,'["sweetness"]')""", (ID,))
        with pytest.raises(ValueError, match="scope"):
            quality.scan(db, apply=True)
        db.execute("update inspection set scope_changed=1")
        held, info = queue_import.restrictions(db)
        assert not held and info["unmatched"][0][0] == ID


def test_work_and_quality_are_independent():
    row = dict(sample(), grape_variety_keys=["merlot", "cabernet_sauvignon"], grape_shares={"merlot": 60})
    assert fields.gaps(row)["grape_shares"] == "alongside"
    assert fields.gaps(row)["sweetness"] == "display_only"
    assert "carbonation" not in fields.gaps(row)
    pending = [("sweetness", "review", "confirmed"), ("sweetness", "rejected", "confirmed")]
    assert fields.routes(row, {}, pending)["sweetness"] == "check_evidence"
    assert fields.routes(row, {}, [("sweetness", "review", "pending")])["sweetness"] == "review_result"
    assert fields.routes(row, {}, [("grape_shares", "applied", "confirmed")])["grape_shares"] == "alongside"
    row.update(sweetness=3, level_sources={"sweetness": 1}, display_level_estimates={})
    assert "sweetness" not in fields.gaps(row)


@pytest.mark.parametrize(
    "sql",
    [
        "update item set abv_percent=81",
        "update item set serving_temp_high_c=5,serving_temp_low_c=9",
        "update item set suggested_price_year=2026,suggested_price_won=null",
        "update item set age_statement_years=1.5",
        "update item set rice_polishing_percent=50",
        """update item set grape_shares='{"merlot":true}'""",
        """update item set grape_shares='{"merlot":[20,10]}'""",
        """update item set grape_shares='{"merlot":[20,101]}'""",
        """update item set grape_shares='{"x":40}'""",
        """update item set grape_shares='{"merlot":70,"merlot":20}'""",
        """update item set grape_variety_keys='["merlot","other"]',grape_shares='{"merlot":70,"other":50}'""",
        """update tasting set display_level_estimates='{"sweetness":true}'""",
        """update tasting set level_sources='{"invented":1}'""",
    ],
)
def test_sql_rejects_invalid_facts(path, sql):
    with store.connect(path, write=True) as db:
        with pytest.raises(sqlite3.IntegrityError):
            db.execute(sql)
        db.execute("""update item set grape_variety_keys='["merlot","cabernet_sauvignon"]',
                   grape_shares='{"merlot":[55,70],"cabernet_sauvignon":[30,45]}'""")


def test_measurement_and_scope_survive_the_batch(path):
    from tools.catalog import research_batch as batch

    with store.connect(path, write=True) as db:
        (task,) = work.claim(db, "scored", 1, 1, estimates=True)
        answer = dict(value="3", reason="official scale", risks=[], scale=5, grade=1, estimated=False)
        raw = {
            1: dict(
                id=ID,
                answers={"sweetness": answer},
                evidence=[dict(url="https://example.org", note="direct")],
            )
        }
        rows = batch.merge({1: task}, raw, raw, {})
        assert rows[0]["scale"] == 5
        with pytest.raises(ValueError, match="metadata"):
            work.finish(db, "scored", {1: task}, raw, [dict(rows[0], scale=10)])
        with pytest.raises(ValueError, match="source"):
            work.finish(db, "scored", {1: task}, {1: dict(raw[1], evidence=[])}, rows)
        work.finish(db, "scored", {1: task}, raw, rows)
        assert changes.preview(db, [1])["patch"]["sweetness"] == 3


def test_numeric_inputs_and_deferred_captures(path):
    from tools.catalog.support import read_json

    for value in ('{"shares":{"a":12,"a":50}}', '{"x":NaN}', '{"x":Infinity}', '{"x":1e800}'):
        with pytest.raises(ValueError):
            read_json(value)
    with store.connect(path, write=True) as db:
        with pytest.raises(ValueError, match="unresolved"):
            observe(db, "abv_percent", "12%", result="deferred")
        assert not db.execute("select 1 from finding").fetchone()
        assert db.execute("select json_extract(payload,'$.result') from record").fetchone()[0] == "deferred"
        with pytest.raises(ValueError, match="unsupported observation"):
            observe(db, "body", 4, scale=5, is_estimate=True)
        assert (
            changes.extract(dict(field="abv_percent", value="12,5", unit="%", result="confirmed"), {})[
                "abv_percent"
            ]
            == 12.5
        )
        with pytest.raises(ValueError, match="range"):
            changes.extract(
                dict(field="abv_percent", value="41.5%", result="confirmed"),
                dict(abv_min_percent=40, abv_max_percent=43),
            )


def test_range_reaches_research_and_prevents_conflicts(path):
    from tools.catalog.research_batch import strength_mismatch

    with store.connect(path, write=True) as db:
        db.execute("update item set abv_min_percent=40,abv_max_percent=43")
        (task,) = work.claim(db, "strength", 1, 1, estimates=True)
        assert task["abv"] is None and task["abv_min_percent"] == 40 and task["abv_max_percent"] == 43
        assert not strength_mismatch(task, dict(evidence=[dict(abv_percent=42)]))
        assert strength_mismatch(task, dict(evidence=[dict(abv_percent=45)]))


def test_scope_uncertain_abv_intervals_are_clues_only(path):
    with store.connect(path, write=True) as db:
        db.execute("update item set abv_percent=12.5")
        for i, v in enumerate([(12, 13, False), (10, 12.5, True), (12, 14, False), (14, 12, False)]):
            lo, hi, exclusive = v
            evidence_store.record(
                db,
                "abv",
                str(i),
                dict(id=ID, scope="unscoped", market="JP"),
                "abv_percent",
                "observation",
                dict(abv_min_percent=lo, abv_max_percent=hi, upper_exclusive=exclusive),
            )
        before = db.total_changes
        assert not list(quality.strength_clues(db, "other"))
        assert [r[1] for r in quality.strength_clues(db, ID)] == [
            "중간값 일치",
            "범위 밖",
            "범위 안",
            "범위 형식 확인",
        ]
        result = quality.scan(db)
        assert result["affected"]["도수 원문 대조"] == 1
        assert db.total_changes == before
        assert not db.execute("select 1 from review").fetchone()
        assert quality.csv_text("  =1+2") == "'  =1+2"


def test_approval_does_not_resolve_unrelated_hold(path):
    with store.connect(path, write=True) as db:
        review.update(db, ID, 0, "보류", "a", "check", "label")
        fid = observe(db, "abv_percent", "12%")
        batch = accept(db, fid)["batch"]
        with pytest.raises(ValueError, match="reopened review"):
            develop.render(db, batch)
        assert tuple(db.execute("select status,next_check from review").fetchone()) == ("보류", "label")
        review.update(db, ID, 1, "해소", "a", "verified label")
        assert develop.render(db, batch)
        db.execute(
            "update delivery set patch='{}',original=?", (json.dumps(store.flat(store.product(db, ID))),)
        )
        with pytest.raises(ValueError, match="approval"):
            develop.render(db, batch)


@pytest.mark.parametrize(
    "field,value,metadata",
    [
        ("abv_percent", "13%", dict(grade=4)),
        ("sweetness", 3, dict(scale=5, unit="g/L")),
        ("age_statement_years", 12, dict(unit="months")),
        ("abv_percent", "13%", dict(abv_min_percent=12, abv_max_percent=14)),
        ("abv_percent", "13%", dict(label_abv_percent=14)),
        ("grape_shares", {"merlot": 100}, dict(complete_grape_list=False)),
    ],
)
def test_unresolved_metadata_cannot_enter_a_delivery(path, field, value, metadata):
    with store.connect(path, write=True) as db:
        fid = observe(db, field, value, **metadata)
        assert changes.decide(db, [fid], owner="test", reason="check")["status"] == "review"
        assert store.flat(store.product(db, ID)) == sample()
        assert not db.execute("select 1 from delivery").fetchone()


@pytest.mark.parametrize(
    "evidence",
    [
        {"market": "JP"},
        {"vintage_year": 2020},
        {"unit": "proof"},
        {"estimated": True},
        {"label_abv_percent": 55},
    ],
)
def test_passage_restrictions_reach_final_review(path, evidence):
    with store.connect(path, write=True) as db:
        (task,) = work.claim(db, "qualifiers", 1, 1)
        answer = dict(value="13%", reason="official", risks=[])
        source = dict(url="https://example.org/product", note="read", **evidence)
        raw = {1: dict(id=ID, answers={"abv_percent": answer}, evidence=[source])}
        row = dict(
            id=ID,
            case=1,
            field="abv_percent",
            parent_id=None,
            vintage_year=None,
            scope="published",
            catalog_identity=task["catalog_identity"],
            value="13%",
            result="confirmed",
        )
        with pytest.raises(ValueError, match="unresolved"):
            work.finish(db, "qualifiers", {1: task}, raw, [dict(row, value="15%")])
        work.finish(db, "qualifiers", {1: task}, raw, [row])
        assert changes.decide(db, [1], owner="test", reason="check")["status"] == "review"
        assert store.flat(store.product(db, ID)) == sample()
        assert not db.execute("select 1 from delivery").fetchone()


@pytest.mark.parametrize(
    "previous,expected,counter",
    [
        (None, "대기", "new_reviews"),
        ("대기", "대기", "updated_reviews"),
        ("진행 중", "진행 중", "updated_reviews"),
        ("보류", "보류", "updated_reviews"),
        ("해소", "재확인", "reopened_reviews"),
    ],
)
def test_quality_merges_new_reasons_once_per_product(path, previous, expected, counter):
    with store.connect(path, write=True) as db:
        if previous:
            review.update(db, ID, 0, "대기", "담당", "기존 확인")
            review.update(db, ID, 1, previous, "담당", "기존 메모", "조건 유지")
        db.execute("""update item set grape_variety_keys='["touriga","test_unlinked"]',grape_shares='{}'""")
    with store.connect(path) as db:
        before = store.product(db, ID)
        assert quality.scan(db)["delta"][counter] == 1
        assert db.total_changes == 0
    with store.connect(path, write=True) as db:
        assert quality.scan(db, apply=True)["delta"][counter] == 1
        row = db.execute("select * from review where item=?", (ID,)).fetchone()
        reasons = json.loads(row["reasons"])
        assert row["status"] == expected and row["revision"] == (3 if previous else 1)
        assert ("기존 확인" in reasons) == (previous not in (None, "해소"))
        assert sorted(r.split()[-1] for r in reasons if r.startswith("C6 ")) == ["test_unlinked", "touriga"]
        if previous:
            assert (row["owner"], row["memo"], row["next_check"]) == ("담당", "기존 메모", "조건 유지")
        assert store.product(db, ID) == before
    with store.connect(path, write=True) as db:
        assert not quality.scan(db, apply=True)["applied"]
        assert db.total_changes == 0


@pytest.mark.parametrize(
    "category,style,axis",
    [
        ("wine", "red_wine", "astringency"),
        ("wine", "orange_wine", "astringency"),
        ("wine", "port_wine", "astringency"),
        ("wine", "sparkling_wine", "carbonation"),
        ("korean_traditional", "takju", "carbonation"),
    ],
)
def test_conditional_sensory_gaps_follow_visible_gauges(category, style, axis):
    row = dict(sample(), category=category, style_key=style)
    row[axis] = None
    assert fields.gaps(row)[axis] == "alongside"
    routes, eligible = fields.work_fields(row, {}, {axis}, False, [])
    assert routes[axis] == "held" and axis not in eligible
    row["display_level_estimates"][axis] = 3
    assert fields.gaps(row)[axis] == "display_only"
    row["display_level_estimates"].pop(axis)
    row[axis] = 2
    assert axis not in fields.gaps(row)


def test_unrelated_or_unstored_gauges_do_not_create_collection_targets():
    for category, style in [
        ("wine", "sweet_red_wine"),
        ("wine", "white_wine"),
        ("korean_traditional", "yakju"),
        ("korean_traditional", "distilled_soju"),
        ("whisky", "single_malt_whisky"),
        ("sake", "junmai"),
    ]:
        row = dict(
            sample(),
            category=category,
            style_key=style,
            carbonation=None,
            astringency=None,
        )
        assert not fields.gaps(row).keys() & {
            "carbonation",
            "astringency",
            "spice",
            "peat",
            "umami",
        }


def test_extended_observations_require_identity_and_never_update_products(path):
    from tools.catalog.sensory.bottle_observation import current_values

    with store.connect(path, write=True) as db:
        db.execute(
            "update item set category='whisky',style_key='single_malt_whisky',grape_variety_keys='[]',region_key=null where id=?",
            (ID,),
        )
        item = store.flat(store.product(db, ID))
        evidence = {
            "field": "peat",
            "schema": "sensory.v1",
            "basis": "perceived_peat",
            "unit": "score",
            "scale": ["1", "5"],
            "series": "gauge_v2",
            "value": 4,
            "status": "verified",
            "method": "direct",
            "applies_to": "bottle",
        }
        obs = {
            "id": ID,
            "scope": "published",
            "field": "peat",
            "job": "direct",
            "origin": "test",
            "result": "confirmed",
            "title": "Producer",
            "section": "Profile",
            "source_type": "producer",
            "observations": [evidence],
            "url": "https://example.org/whisky",
            "collected_at": "2026-12-31",
            "catalog_identity": work.identity(item),
        }
        for invalid in [
            {"catalog_identity": "other"},
            {"estimated": True},
            {"market": "US"},
            {"reason": "pending"},
            {"observations": [dict(evidence, unit="ppm")]},
            {"observations": [dict(evidence, value=3.5)]},
            {"observations": [dict(evidence, basis="production")]},
            {"observations": [dict(evidence, grade=4)]},
            {"observations": [dict(evidence, scale=["0", "5"])]},
            {"observations": [dict(evidence, value=True)]},
            {"observations": [dict(evidence, applies_to="line")]},
            {"observations": []},
            {
                "field": "umami",
                "observations": [
                    dict(evidence, field="umami", basis="perceived_richness")
                ],
            },
        ]:
            with pytest.raises(ValueError):
                evidence_store.capture(db, obs | invalid)
        assert not db.execute("select 1 from document").fetchone()
        evidence_store.capture(db, obs)
        evidence_store.capture(db, obs)
        fact = {
            "field": "distillation_count",
            "schema": "making.v1",
            "value": 2,
            "status": "verified",
            "method": "direct",
            "applies_to": "bottle",
        }
        evidence_store.capture(db, dict(obs, field=fact["field"], observations=[fact]))
        assert current_values(db, ID) == {
            "peat": 4,
            "distillation_count": 2,
        }
        assert store.flat(store.product(db, ID)) == item
        assert not db.execute("select 1 from finding").fetchone()
        evidence_store.capture(
            db, dict(obs, origin="second", observations=[dict(evidence, value=1)])
        )
        assert current_values(db, ID) == {"distillation_count": 2}
        db.execute("update item set name_en='new edition' where id=?", (ID,))
        assert not current_values(db, ID)


def test_manufacturing_count_and_yeast_are_product_specific():
    from tools.catalog.sensory.bottle_observation import read

    sake = {"category": "sake", "style_key": "junmai"}
    whisky = {"category": "whisky", "style_key": "single_malt_whisky"}
    strain = {
        "field": "yeast_strain",
        "schema": "making.v1",
        "status": "verified",
        "method": "direct",
        "applies_to": "bottle",
        "value": "K-7",
    }
    assert read(sake, "yeast_strain", strain) == "K-7"
    with pytest.raises(ValueError):
        read(whisky, "yeast_strain", strain)
    for value in [True, 0, "2", 2.5]:
        with pytest.raises(ValueError):
            read(
                whisky,
                "distillation_count",
                dict(strain, field="distillation_count", value=value),
            )


@pytest.mark.parametrize(
    "style,axis",
    [
        ("port_wine", "astringency"),
        ("orange_wine", "astringency"),
        ("takju", "carbonation"),
    ],
)
def test_conditional_measurement_can_reach_dev_preview(path, style, axis):
    with store.connect(path, write=True) as db:
        if style == "takju":
            db.execute(
                """update item set category='korean_traditional',style_key='takju',
                       grape_variety_keys='[]',country_code='KR',region_key=null where id=?""",
                (ID,),
            )
        else:
            db.execute("update item set style_key=? where id=?", (style, ID))
        db.execute("insert into field_work values(?,?,'alongside')", (ID, axis))
        fid = observe(db, axis, 4, scale=5)
        batch = accept(db, fid)["batch"]
        row = store.flat(store.product(db, ID))
        assert row[axis] == 4 and row["level_sources"][axis] == 1
        assert axis in develop.render(db, batch)


def test_companion_readings_travel_with_a_visit_without_becoming_required(
    path, tmp_path
):
    with store.connect(path, write=True) as db:
        db.execute("update item set style_key='port_wine' where id=?", (ID,))
        db.execute(
            "insert into field_work values(?, 'astringency', 'alongside')", (ID,)
        )
        (task,) = work.claim(db, "companions", 1, 1)
        assert task["alongside"] == ["astringency"] and "research_only" not in task
        assert task["fields"] == ["abv_percent"]
        assert [r[0] for r in db.execute("select field from claim")] == ["abv_percent"]
        assert work.export_packet(db, tmp_path / "companions")["selected_fields"] == 1
        exported = json.loads((tmp_path / "companions" / "in_1.jsonl").read_text())
        assert exported == task
        assert work.companions(db, task) == {}
        work.cancel(db, "companions")
        db.execute("delete from field_work where field='abv_percent'")
        assert not work.claim(db, "optional-only", 1, 1)


def test_local_research_suggestions_skip_existing_holds_and_stay_out_of_answers(path):
    with store.connect(path, write=True) as db:
        db.execute(
            """update item set category='whisky',style_key='single_malt_whisky',
                      grape_variety_keys='[]',region_key=null where id=?""",
            (ID,),
        )
        (task,) = work.claim(db, "first", 1, 1)
        assert task["research_only"] == ["distillation_count", "peat", "spice"]
        assert task["fields"] == ["abv_percent"]
        work.cancel(db, "first")
        evidence_store.capture(
            db,
            {
                "scope": "published",
                "id": ID,
                "origin": "test",
                "field": "distillation_count",
                "job": "held",
                "url": "https://example.org/whisky",
                "collected_at": "2026-12-31",
                "reason": "uncertain edition",
                "next_evidence": "confirm release",
            },
        )
        (task,) = work.claim(db, "next", 1, 1)
        assert task["research_only"] == ["peat", "spice"]
