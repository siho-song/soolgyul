"""Index historical expressions and pointers to note sources in the existing evidence store."""

import gzip
import hashlib
import io
import json
from collections import Counter

from tools.catalog import evidence_store
from tools.catalog.manage import sensory_history as senses
from tools.catalog.manage import store


def lines(db, key):
    """Stream large JSONL archives. Verify the whole snapshot before publishing any pointers."""
    digest, size, packed, blob = db.execute(
        "select sha256,size,gzip,body from archive_content where id=?", (key,)
    ).fetchone()
    stream = io.BytesIO(blob)
    if packed:
        stream = gzip.GzipFile(fileobj=stream)
    actual, length = hashlib.sha256(), 0
    for position, line in enumerate(stream, 1):
        actual.update(line)
        length += len(line)
        if b'"expression"' in line or b'"source_basis"' in line:
            yield position, json.loads(line)
    if actual.hexdigest() != digest or length != size:
        raise ValueError(f"damaged archive content {key}")


def mentions(data, uid=None):
    """Nested records may carry a separate ID. Never borrow another bottle's ID."""
    if isinstance(data, list):
        for child in data:
            yield from mentions(child, uid)
    if not isinstance(data, dict) or data.get("withdrawn") or data.get("inferred"):
        return
    uid = data.get("alcohol_item_id") or data.get("item_id") or data.get("id", uid)
    if (
        data.get("field") in senses.PHASES.values()
        and "expression" in data
        and data.get("section") != data["field"].removesuffix("_tags")
    ):
        return
    if isinstance(uid, str) and "expression" in data:
        for field, word in senses.expressions(
            {"section": data.get("section"), "expression": data["expression"]}
        ):
            yield uid, field, word
    for name, child in data.items():
        if name in ("previous", "before", "withdrawn", "inference_basis"):
            continue
        if (
            name == "observations"
            and data.get("field") in senses.PHASES.values()
            and isinstance(child, list)
        ):
            for obs in child:
                if isinstance(obs, dict) and obs.get("section") == data["field"].removesuffix("_tags"):
                    yield from mentions(obs, uid)
        elif isinstance(child, (dict, list)):
            yield from mentions(child, uid)


def note_fields(data):
    if not isinstance(data, dict) or data.get("withdrawn") or data.get("inferred"):
        return
    uid = data.get("alcohol_item_id")
    if not isinstance(uid, str) or not isinstance(data.get("source_basis"), list):
        return
    for index, basis in enumerate(data["source_basis"]):
        if not isinstance(basis, dict) or basis.get("withdrawn") or basis.get("inferred") is not False:
            continue
        if (
            (basis.get("alcohol_item_id") or uid) != uid
            or not basis.get("source_excerpt")
            or not basis.get("source_url")
        ):
            continue
        for phase, field in senses.PHASES.items():
            if basis.get("field") == phase + "_note":
                yield uid, field, index


def index(db, *, apply=False):
    """An archive is a lead only. Insert no proposed values, raw descriptions or URLs."""
    store.check_books(db)
    if apply and db.execute("select 1 from assignment where status='active'").fetchone():
        raise ValueError("finish active assignments first")
    live = {uid for (uid,) in db.execute("select id from item")}
    seen = {(u, f, w.casefold()) for u, f, w, *_ in senses.records(db)}
    notes = {(u, f, d["archive"], d["position"], d["basis"]) for u, f, d in senses.note_references(db)}
    pending = []
    stats = Counter()
    sources = db.execute("""select distinct content from archive_source
        where (origin='collect' and path like '%.jsonl') or path like '%/editorial_sensory.jsonl'
        order by content""")
    for (key,) in sources:
        stats["files"] += 1
        for pos, data in lines(db, key):
            origin = dict(archive=key, position=pos, review_only=True)
            for u, f, w in mentions(data):
                ident = u, f, w.casefold()
                if u in live and ident not in seen:
                    seen.add(ident)
                    pending.append(
                        (
                            u,
                            f,
                            "archived_expression",
                            dict(
                                origin,
                                section=f.removesuffix("_tags"),
                                expression=w,
                            ),
                        )
                    )
                    stats["expressions"] += 1
            for u, f, n in note_fields(data):
                marker = u, f, key, pos, n
                if u in live and marker not in notes:
                    notes.add(marker)
                    pending.append((u, f, "archived_note", dict(origin, basis=n)))
                    stats["notes"] += 1
    result = dict(counts=stats, changes=len(pending), applied=False)
    if pending and apply:
        result["backup"] = store.backup(db, "index archived sensory evidence").name
        before = db.total_changes
        for uid, field, kind, data in pending:
            origin = f"{data['archive']}/{data['position']}"
            evidence_store.record(db, "sensory_archive", origin, dict(id=uid), field, kind, data)
        if db.total_changes - before != len(pending):
            raise ValueError("archive reference count mismatch")
        db.executemany(
            "insert or ignore into archive_position(item,content,position) values(?,?,?)",
            ((uid, data["archive"], data["position"]) for uid, _, _, data in pending),
        )
        result["applied"] = True
    return result
