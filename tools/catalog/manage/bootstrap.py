"""One-way bootstrap from the audited development export. Never merge by name."""

import csv
import hashlib
import json
import os
import re
import sqlite3
import tempfile
from collections import Counter
from contextlib import closing
from pathlib import Path

from tools.catalog import state
from tools.catalog.evidence_import import history_payload, lines
from tools.catalog.evidence_store import SECRET
from tools.catalog.field_contract import request_name, same_value
from tools.catalog.field_rules.replay_snapshot import decode_export
from tools.catalog.manage import reference, store, terms
from tools.catalog.support import canonical_json as encode


def insert_items(db, rows):
    makers = {}
    item = store.insert_sql("item", store.ITEM)
    tasting = store.insert_sql("tasting", ("id", *store.TASTING))
    expected = {*store.ITEM, *store.PRODUCER, "has_profile"}
    for row in rows:
        columns = expected.union(store.TASTING) if row["has_profile"] else expected
        if row.keys() != columns or type(row["has_profile"]) is not bool:
            raise ValueError(f"source columns changed: {row.keys() ^ columns}")
        if any(type(row[k]) is not bool for k in store.BOOLEANS):
            raise ValueError("invalid product flag")
        maker = row["producer_id"]
        if maker:
            entry = store.bind(row, store.PRODUCER)
            if maker not in makers:
                makers[maker] = entry
                db.execute("insert into producer values(?,?,?,?)", (maker, *entry))
            elif entry != makers[maker]:
                raise ValueError("producer mismatch")
        db.execute(item, store.bind(row, store.ITEM))
        if row["has_profile"]:
            db.execute(tasting, (row["id"], *store.bind(row, store.TASTING)))


def progress(collect):
    found = {}
    for name in state.REGISTERS:
        for path in collect.glob("*/" + name):
            with path.open(encoding="utf-8-sig", newline="") as f:
                for row in csv.DictReader(f):
                    uid = row["대상 ID"]
                    if uid in found:
                        raise ValueError("duplicate review owner")
                    found[uid] = row
    return found


def source_items(snapshot):
    with (snapshot / "items.jsonl").open("rb") as f:
        for line in f:
            yield hashlib.md5(line.rstrip(b"\n")).hexdigest(), json.loads(line)


def transfer(db, view, snapshot, collect):
    owners = progress(collect)
    eligible = 0
    products = db.execute("select current from products order by id")
    for (raw,), (digest, item), (_, task) in zip(
        products, source_items(snapshot), lines(view / "state.jsonl"), strict=True
    ):
        uid = item["id"]
        if not same_value(store.flat(json.loads(raw)), item):
            raise ValueError(f"{uid}: service roundtrip failed")
        if task["id"] != uid or task["catalog_identity"] != state.identity_stamp(decode_export(item)):
            raise ValueError(f"{uid}: audit mismatch")
        if "assigned" in task["fields"].values():
            raise ValueError("finish active work before migration")
        old = owners.pop(uid, None)
        if old:
            db.execute(
                "insert into event(item,kind,detail) values(?,'review_import',?)", (uid, encode(old))
            )
        review = task.get("review")
        if review or old:
            status = review["status"] if review else old["상태"]
            if not review and status != "해소":
                raise ValueError(f"{uid}: active review missing")
            old = old or {}
            info = review or {}
            db.execute(
                "insert into review values(?,1,?,?,?,?,?)",
                (
                    uid,
                    status,
                    old.get("담당", info.get("owner", "")),
                    old.get("처리 메모", info.get("memo", "")),
                    old.get("다음 확인 조건", info.get("next_check", "")),
                    encode(info.get("reasons", [])),
                ),
            )
        detail = {k: task[k] for k in ("changes", "history", "formatting", "release_issues") if k in task}
        db.execute(
            "insert into inspection values(?,?,?,?,?)",
            (uid, bool(task.get("identity_hold")), bool(task.get("scope_changed")), encode(detail), digest),
        )
        db.executemany(
            "insert into field_work values(?,?,?)", ((uid, k, v) for k, v in task["fields"].items())
        )
        expected = (
            []
            if (
                review
                or task.get("identity_hold")
                or task.get("scope_changed")
                or task["scope"] == "staging"
                or "reconcile" in task["fields"].values()
            )
            else sorted(request_name(k) for k, v in task["fields"].items() if v == "missing")
        )
        if expected != task["next_fields"]:
            raise ValueError(f"{uid}: planning drift")
        eligible += len(expected)
    if owners or db.execute("select count(*) from available").fetchone()[0] != eligible:
        raise ValueError("review or queue lost during transfer")


def history(db, collect):
    # Non-product decisions have no safe single bottle target. Preserve as unlinked history.
    for job in state.folders_at(collect):
        indexed = {r[0] for r in db.execute("select origin from record where job=?", (job.name,))}
        for path in sorted(job.glob("out_*.jsonl")) + [
            job / k for k in state.RESULTS if (job / k).is_file()
        ]:
            for n, row in lines(path):
                origin = f"{path.name}:{n}"
                if origin in indexed and path.name.startswith("out_"):
                    continue
                data, docs = history_payload(db, job.name, row, Counter())
                if (
                    path.name == "changes.jsonl"
                    and "before" in data
                    and "after" in data
                    and re.fullmatch("[0-9a-f]{32}", data.get("signature", ""))
                ):
                    data["row_checksum"] = data.pop("signature")
                detail = encode(dict(ref=f"{job.name}/{origin}", data=data, documents=docs))
                if SECRET.search(detail):
                    raise ValueError(f"check private data in {job.name}/{origin}")
                db.execute(
                    "insert into event(kind,detail) values(?,?)",
                    ("legacy_output" if path.name.startswith("out_") else "legacy_change", detail),
                )


def verify(db):
    if (
        db.execute("pragma quick_check").fetchone()[0] != "ok"
        or db.execute("pragma foreign_key_check").fetchone()
    ):
        raise ValueError("integrity check failed")
    store.check_books(db)
    counts = {
        table: db.execute("select count(*) from " + table).fetchone()[0]
        for table in (
            "item",
            "tasting",
            "producer",
            "components",
            "dictionary",
            "record",
            "document",
            "processing",
            "term_review",
            "review",
            "field_work",
            "available",
            "claim",
            "finding",
            "delivery",
        )
    }
    counts["open_reviews"] = db.execute("select count(*) from review where status<>'해소'").fetchone()[0]
    if counts["item"] != db.execute("select count(*) from inspection").fetchone()[0]:
        raise ValueError("missing inspection")
    from tools.catalog.field_contract import field_name
    from tools.catalog.manage import develop

    reservations = {
        (job, t["id"], field_name(key))
        for job, packet in db.execute("select job,packet from assignment where status='active'")
        for t in json.loads(packet)
        for key in t["fields"]
    }
    if reservations != set(map(tuple, db.execute("select job,item,field from claim"))):
        raise ValueError("assignment and reservations disagree")
    if db.execute("""select 1 from finding f left join field_work w using(item,field)
            where f.status='review' and (w.route is null or w.route not in ('check_evidence','review_result'))
            limit 1""").fetchone():
        raise ValueError("unreviewed observation lost from queue")
    for (batch,) in db.execute("select batch from delivery where receipt is null"):
        develop.pending(db, batch)
    return counts


def seed(path, view, paths, metadata):
    manifest = json.loads((view / "manifest.json").read_text())
    summary = manifest["summary"]
    if summary["blockers"] or summary["catalog"]["source"] != "develop":
        raise ValueError("need a reconciled develop snapshot")
    if path.exists() or path.is_symlink():
        raise FileExistsError(path)
    path.touch(mode=0o600, exist_ok=False)
    with closing(sqlite3.connect(path, uri=True)) as db:
        with closing(sqlite3.connect(paths["archive"].as_uri() + "?mode=ro", uri=True)) as old:
            old.backup(db)
        db.execute("pragma foreign_keys=on")
        store.schema(db, importing=True)
        with db:
            db.execute(
                "insert into catalog_meta(singleton,version,source) values(1,?,?)",
                (store.VERSION, encode(manifest)),
            )
            db.executemany("insert into dictionary values(?,?)", store.books().items())
            insert_items(db, (row for _, row in lines(paths["snapshot"] / "items.jsonl")))
            reference.load(db, *metadata)
            transfer(db, view, paths["snapshot"], paths["collect"])
            from tools.catalog.manage import upgrade

            upgrade.retire_queue(db, *upgrade.restrictions(db))
            upgrade.guards(db)
            history(db, paths["collect"])
            terms.seed(db, paths["collect"])
            terms.refresh(db)
            counts = verify(db)
            if (
                counts["item"] != summary["catalog"]["rows"]
                or counts["open_reviews"] != summary["review"]
                or counts["available"] != sum(summary["eligible"].values())
            ):
                raise ValueError("migration totals changed")
    return counts


def initialize(view, folder, target=store.DATABASE):
    import fcntl

    if target.name != "rows.sqlite3" or target.is_symlink() or (target.exists() and target.stat().st_size):
        raise ValueError("refuse to replace a catalog")
    paths = state.verified_view(view, current=True)
    if any(
        (job / "assignment.json").exists()
        and json.loads((job / "assignment.json").read_text())["status"] == "active"
        for job in state.folders_at(paths["collect"])
    ):
        raise ValueError("active legacy assignments")
    with tempfile.TemporaryDirectory(dir=view.parent) as tmp:
        stage = Path(tmp) / "catalog.sqlite3"
        checks = reference.stamp(reference.develop_reader)
        result = seed(stage, view, paths, (folder, checks))
        stage.chmod(0o600)
        with target.open("ab") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            if reference.stamp(reference.develop_reader) != checks:
                raise ValueError("development metadata changed")
            state.verified_view(view, current=True)
            if (
                not os.path.samestat(target.stat(), os.fstat(lock.fileno()))
                or target.is_symlink()
                or target.stat().st_size
                or target.stat().st_nlink != 1
                or any(Path(str(target) + s).exists() for s in ("-wal", "-shm", "-journal"))
            ):
                raise ValueError("catalog already changed")
            os.replace(stage, target)
    return result
