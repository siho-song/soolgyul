"""One-time import of scope and exclusions, without importing work assignments."""

import hashlib
import json

from tools.catalog.evidence_import import lines
from tools.catalog.field_contract import field_name
from tools.catalog.support import canonical_json


def queue_sources(collect):
    return sorted(p for p in collect.glob("*/work_queue.jsonl") if not p.parent.is_symlink())


def fingerprints(collect):
    result = {}
    for path in queue_sources(collect):
        with path.open("rb") as src:
            result[path.parent.name] = hashlib.file_digest(src, "sha256").hexdigest()
    return result


def _tables(db):
    tables = db.execute(
        "select name from sqlite_master where type='table' and name in ('queue_scope','queue_import')"
    ).fetchall()
    if len(tables) == 1:
        raise ValueError("incomplete queue import")
    return bool(tables)


def _create_tables(db):
    # Keep both DDL statements and all rows in one transaction, even with no prior writes.
    if not db.in_transaction:
        db.execute("begin")
    db.execute("""create table queue_import (
        singleton integer primary key check(singleton=1), source text not null,
        files text not null, total integer not null check(total>0)
    )""")
    db.execute("""create table queue_scope (
        item text primary key not null, category text, scope text not null,
        parent text, year integer, held text not null
    )""")


def _held_fields(values):
    if not isinstance(values, list) or not all(isinstance(k, str) and k.strip() for k in values):
        raise ValueError("invalid inherited holds")
    return set(map(field_name, values))


def import_holds(db, collect, legacy):
    """The designated last cumulative queue must contain its matching producer index."""
    if legacy.is_symlink() or legacy.resolve().parent != collect.resolve():
        raise ValueError("use the last cumulative queue in this collection")
    sources = fingerprints(collect)
    if legacy.name not in sources:
        raise ValueError("queue missing")
    if db.execute("select 1 from sqlite_master where name='catalog_meta'").fetchone():
        raise ValueError("cannot import a legacy queue into a managed catalog")
    if not _tables(db):
        _create_tables(db)
    existing = db.execute("select source, files from queue_import").fetchone()
    if existing:
        if existing[0] != legacy.name or json.loads(existing[1]) != sources:
            raise ValueError("legacy inputs changed after migration")
        return 0
    pending = {}
    count = 0
    for _, row in lines(legacy / "work_queue.jsonl"):
        uid = row["id"]
        if row["next_fields"]:
            pending[uid] = row
        if len(row["next_fields"]) != len(set(row["next_fields"])):
            raise ValueError(f"duplicate queue field: {uid}")
        held = row.get("held_fields_requiring_new_evidence", [])
        _held_fields(held)
        db.execute("insert into queue_scope values(?,?,?,?,?,?)", (
            uid, row.get("category"), row["scope"], row.get("parent_id"),
            row.get("vintage_year"), canonical_json(held),
        ))
        count += 1
    for _, group in lines(legacy / "producer_pending_index.jsonl"):
        for row in group["items"]:
            old = pending.pop(row["id"], None)
            if not old or any(old.get(k) != row.get(k) for k in
                              ("scope", "parent_id", "vintage_year", "next_fields")):
                raise ValueError("legacy queue and index disagree")
    if pending or not count or sources != fingerprints(collect):
        raise ValueError("incomplete or changing queue")
    db.execute("insert into queue_import values(1,?,?,?)", (legacy.name, canonical_json(sources), count))
    return count


def imported_holds(db, collect, items, held, changed):
    if not _tables(db):
        return None
    info = db.execute("select files,total from queue_import").fetchone()
    if not info:
        if db.execute("select 1 from queue_scope limit 1").fetchone():
            raise ValueError("incomplete queue import")
        return None
    sources = json.loads(info[0])
    if any(sources.get(name) != digest for name, digest in fingerprints(collect).items()):
        raise ValueError("new legacy queue detected after migration")
    count = 0
    for uid, category, scope, parent, year, fields in db.execute("select * from queue_scope"):
        count += 1
        item = items.get(uid)
        if not item:
            continue
        if (category or item["category"], scope, parent, year) != (
            item["category"], item["publish_status"], item.get("wine_item_id"), item.get("vintage_year")
        ):
            changed.add(uid)
        else:
            held[uid].update(_held_fields(json.loads(fields)))
    if count != info[1]:
        raise ValueError("incomplete legacy import")
    return count


def restrictions(db):
    if not _tables(db):
        return {}, {}
    source = db.execute("select source,files,total from queue_import").fetchone()
    total = db.execute("select count(*) from queue_scope").fetchone()[0]
    if total != (source[2] if source else 0):
        raise ValueError("incomplete queue import")
    info = dict(rows=total, unmatched=[])
    if source:
        info.update(source=source[0], files=json.loads(source[1]))
    held = {}
    for uid, category, scope, parent, year, raw, current, status, owner, vintage, changed, prior in db.execute(
        """select q.*,i.category,i.publish_status,i.wine_item_id,i.vintage_year,s.scope_changed,
                  json_extract(s.detail,'$.held')
           from queue_scope q left join item i on q.item=i.id left join inspection s on q.item=s.item"""
    ):
        if (category or current, scope, parent, year) != (current, status, owner, vintage):
            if current and not changed:
                raise ValueError("unacknowledged change in bottle scope")
            info["unmatched"].append([uid, category, scope, parent, year, json.loads(raw)])
        elif values := _held_fields(json.loads(raw)):
            # A restored snapshot may already carry separate, more recent holds.
            if prior is not None:
                values.update(_held_fields(json.loads(prior)))
            held[uid] = sorted(values)
    return held, info


def retire_queue(db, held, info):
    if not info:
        return
    from tools.catalog.manage import review

    db.executemany(
        """update inspection set detail=json_set(detail,'$.held',json(?)) where item=?""",
        ((canonical_json(keys), uid) for uid, keys in held.items()),
    )
    saved = {
        uid: json.loads(raw)
        for uid, raw in db.execute(
            "select item,json_extract(detail,'$.held') from inspection where json_type(detail,'$.held') is not null"
        )
    }
    if any(saved.get(uid) != keys for uid, keys in held.items()):
        raise ValueError("lost inherited holds")
    if info["rows"]:
        review.log(db, None, "queue_import", dict(info, held_items=len(held)))
    db.execute("drop table queue_scope")
    db.execute("drop table queue_import")
