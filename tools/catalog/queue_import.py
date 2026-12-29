"""One-time import of scope and exclusions, without importing work assignments."""

import hashlib
import json

from tools.catalog.evidence_import import lines
from tools.catalog.support import canonical_json


def queue_sources(collect):
    return sorted(p for p in collect.glob("*/work_queue.jsonl") if not p.parent.is_symlink())


def fingerprints(collect):
    result = {}
    for path in queue_sources(collect):
        with path.open("rb") as src:
            result[path.parent.name] = hashlib.file_digest(src, "sha256").hexdigest()
    return result


def import_holds(db, collect, legacy):
    """The designated last cumulative queue must contain its matching producer index."""
    if legacy.is_symlink() or legacy.resolve().parent != collect.resolve():
        raise ValueError("use the last cumulative queue in this collection")
    sources = fingerprints(collect)
    if legacy.name not in sources:
        raise ValueError("queue missing")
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
        held = row.get("held_fields_requiring_new_evidence") or []
        if not isinstance(held, list) or not all(isinstance(k, str) and k for k in held):
            raise ValueError(f"invalid legacy holds: {uid}")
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
    from tools.catalog.field_contract import field_name

    if not db.execute("select 1 from sqlite_master where name='queue_import'").fetchone():
        return None
    info = db.execute("select files,total from queue_import").fetchone()
    if not info:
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
            held[uid].update(map(field_name, json.loads(fields)))
    if count != info[1]:
        raise ValueError("incomplete legacy import")
    return count
