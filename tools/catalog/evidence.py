"""Private, offline catalog evidence. All paths refer to local files."""

from __future__ import annotations

import argparse
import json
import os
import sqlite3
import sys
from pathlib import Path

from tools.catalog.evidence_import import import_jobs, import_links
from tools.catalog.evidence_replay import replay, rules
from tools.catalog.evidence_store import archive, capture, default_db, digest, lookup
from tools.catalog.support import read_json, canonical_json


def counts(db):
    if (
        db.execute("PRAGMA quick_check").fetchone()[0] != "ok"
        or db.execute("PRAGMA foreign_key_check").fetchone()
    ):
        raise ValueError("Archive integrity check failed")
    return {
        "integrity": "ok",
        "files": db.execute("SELECT count(*) FROM imported").fetchone()[0],
        "records": dict(db.execute("SELECT kind,count(*) FROM record GROUP BY kind")),
        "documents": dict(
            db.execute("SELECT kind,count(*) FROM document GROUP BY kind")
        ),
        "bodies": dict(
            db.execute(
                "SELECT media,count(*) FROM document WHERE body IS NOT NULL GROUP BY media"
            )
        ),
        "processed_versions": db.execute("SELECT count(*) FROM processing").fetchone()[
            0
        ],
    }


def backup(db, path):
    path = Path(path)
    from tools.catalog.manage.store import managed
    if managed(db) or path.name == "rows.sqlite3":
        raise ValueError("Choose a separate archive path")
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    os.close(os.open(path, os.O_EXCL | os.O_CREAT | os.O_WRONLY, 0o600))
    try:
        dest = sqlite3.connect(path)
        try:
            db.backup(dest)
            return counts(dest)
        finally:
            dest.close()
    except BaseException:
        path.unlink()
        raise


def show(db, args):
    if args.record:
        rows = db.execute(
            """SELECT r.*, d.source,d.url,d.collected,d.digest,d.media
            FROM record r LEFT JOIN document d ON r.doc=d.id WHERE r.id=?""",
            (args.record,),
        ).fetchall()
        if not rows:
            raise ValueError("Unknown record")
    else:
        if not args.field or not args.scope:
            raise ValueError("Supply --field and --scope for an item")
        rows = lookup(db, vars(args), args.field)
    _, _, wine, senses = rules(args.dictionary)
    for r in rows:
        entry = dict(r)
        entry["payload"] = json.loads(entry["payload"])
        entry["release"] = json.loads(entry["release"])
        entry["record"] = entry.pop("id")
        version = senses if r["field"].endswith("_tags") else wine
        processed = db.execute(
            "SELECT output FROM processing WHERE record=? AND version=?",
            (r["id"], version),
        ).fetchone()
        entry["processed"] = json.loads(processed[0]) if processed else None
        if args.body and r["media"] == "text":
            entry["excerpt"] = load_body(db, r["doc"]).decode()
        print(canonical_json(entry))


def load_body(db, doc):
    row = db.execute("SELECT digest,body FROM document WHERE id=?", (doc,)).fetchone()
    if not row or row[1] is None or digest(row[1]) != row[0]:
        raise ValueError("Missing or corrupt document body")
    return row[1]


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--db", default=default_db(), type=Path)
    commands = parser.add_subparsers(dest="cmd", required=True)
    sync = commands.add_parser("sync")
    sync.add_argument("--collect", type=Path)
    sync.add_argument("--holds", type=Path, help="one-time import of the final cumulative queue")
    links = commands.add_parser("links")
    links.add_argument("--job", type=Path, required=True)
    links.add_argument("--input", type=Path, required=True)
    commands.add_parser("stats")
    commands.add_parser("backup").add_argument("path", type=Path)
    export = commands.add_parser("export")
    export.add_argument("document", type=int)
    export.add_argument("path", type=Path)
    read = commands.add_parser("lookup")
    group = read.add_mutually_exclusive_group(required=True)
    group.add_argument("--record", type=int)
    group.add_argument("--id")
    for name in ("scope", "field", "parent", "release", "market"):
        read.add_argument("--" + name)
    for name in ("year", "ml"):
        read.add_argument("--" + name, type=int)
    read.add_argument("--body", action="store_true")
    for cmd in (
        sync,
        read,
        commands.add_parser("capture"),
        commands.add_parser("replay"),
    ):
        cmd.add_argument("--dictionary", type=Path)
    args = parser.parse_args(argv)
    if args.cmd in {"backup", "export", "stats", "lookup"} and not args.db.is_file():
        parser.error("Evidence archive not found")
    from tools.catalog.manage import store
    managed = args.db.name=="rows.sqlite3"
    if managed and args.cmd in ("backup","sync"):
        parser.error("managed catalog: use backup_local_db.sh or the DB work queue")
    if managed and getattr(args,"dictionary",None):
        parser.error("use the catalog dictionary")
    readonly = args.cmd in ("stats","lookup","export")
    with (store.connect(args.db) if managed and readonly else archive(args.db)) as db:
        if args.cmd == "lookup":
            return show(db, args)
        if args.cmd == "stats":
            result = counts(db)
        elif args.cmd == "links":
            initial = db.total_changes
            result = dict(import_links(db, args.job, args.input))
            result["changes"] = db.total_changes - initial
        elif args.cmd == "backup":
            result = backup(db, args.path)
        elif args.cmd == "export":
            body = load_body(db, args.document)
            if args.path.name == "rows.sqlite3":
                raise ValueError("Use a separate document path")
            with os.fdopen(
                os.open(args.path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "wb"
            ) as stream:
                stream.write(body)
            result = {"document": args.document, "bytes": len(body)}
        else:
            initial = db.total_changes
            if args.cmd == "sync":
                root = args.collect or args.db.parent.parent / "collect"
                result = dict(
                    import_jobs(
                        db,
                        sorted(
                            d
                            for d in root.iterdir()
                            if d.is_dir() and not d.is_symlink()
                        ),
                    )
                )
                if args.holds:
                    from tools.catalog.queue_import import import_holds
                    result["queue_rows_imported"] = import_holds(db, root, args.holds)
            elif args.cmd == "capture":
                docs = []
                records = []
                for line in sys.stdin:
                    if not line.strip():
                        continue
                    raw = read_json(line)
                    docs.append(capture(db, raw))
                    if managed:
                        records.extend(r[0] for r in db.execute(
                            "select id from record where job=? and origin=? and item=? and field=? and kind='extraction'",
                            (raw["job"], raw["origin"],raw["id"],raw["field"])))
                if not docs:
                    raise ValueError("Supply source evidence as JSONL on stdin")
                result = {"documents": sorted(set(docs)), "inputs": len(docs)}
                if managed:
                    result["records"] = sorted(set(records))
            else:
                result = {}
            result["reprocessed"] = replay(db, args.dictionary)
            result["changes"] = db.total_changes - initial
    print(canonical_json(result))


if __name__ == "__main__":
    main()
