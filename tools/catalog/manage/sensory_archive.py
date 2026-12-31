"""Index historical expressions and pointers to note sources in the existing evidence store."""

import gzip
import hashlib
import io
import json
from collections import Counter

from tools.catalog import evidence_store
from tools.catalog.manage import sensory_history as senses
from tools.catalog.manage import store
from tools.catalog.sensory import expressions as sense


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
    if not sense.attributable(data, uid):
        return
    if (
        data.get("field") in senses.PHASES.values()
        and "expression" in data
        and sense.section(data.get("section")) != data["field"]
    ):
        return
    if isinstance(uid, str) and "expression" in data:
        for field, word in senses.expressions(
            {"section": data.get("section"), "expression": data["expression"]}
        ):
            yield uid, field, word
    for name, child in data.items():
        # A survey stores comparison material beside the sources for this bottle.
        # This key is unrelated to the scope of an individual deferred extraction.
        if name == "unscoped" and "sources" in data:
            continue
        if name in ("previous", "before", "withdrawn", "inference_basis"):
            continue
        if (
            name == "observations"
            and data.get("field") in senses.PHASES.values()
            and isinstance(child, list)
        ):
            for obs in child:
                if sense.attributable(obs, uid) and sense.section(obs.get("section")) == data["field"]:
                    yield from mentions(obs, uid)
        elif isinstance(child, (dict, list)):
            yield from mentions(child, uid)


NOTE_FIELDS = {phase + "_note": field for phase, field in senses.PHASES.items()}
NOTE_FIELDS["texture_note"] = "texture_note"


def note_fields(data):
    if not isinstance(data, dict) or not isinstance(data.get("source_basis"), list):
        return
    uid = data.get("alcohol_item_id")
    if not isinstance(uid, str) or not sense.attributable(data, uid) or data.get("estimated"):
        return
    for index, basis in enumerate(data["source_basis"]):
        if (not sense.attributable(basis, uid) or basis.get("inferred") is not False
                or basis.get("estimated")):
            continue
        if not all(isinstance(basis.get(k), str) and basis[k].strip()
                   for k in ("source_url", "source_excerpt")):
            continue
        field = basis.get("field")
        if not isinstance(field, str) or field not in NOTE_FIELDS:
            continue
        meta = {}
        scope, year = basis.get("source_scope"), basis.get("source_vintage_year")
        if scope in ("exact_vintage", "NA_or_NV_product_general"):
            meta["source_scope"] = scope
        if type(year) is int and 1000 <= year <= 9999:
            meta["source_vintage_year"] = year
        yield uid, NOTE_FIELDS[field], index, meta


def busy_families(db):
    return {uid for (uid,) in db.execute("""
        with busy(id) as (
            select item from claim union select id from incoming
            union select item from delivery where receipt is null
        )
        select id from item where coalesce(wine_item_id,id) in (
            select coalesce(wine_item_id,id) from item join busy using(id)
        )""")}


def index(db, *, apply=False, notes_only=False):
    """An archive is a lead only. Insert no proposed values, raw descriptions or URLs."""
    store.check_books(db)
    if apply and not notes_only and db.execute("select 1 from assignment where status='active'").fetchone():
        raise ValueError("finish active assignments first")
    live = {uid for (uid,) in db.execute("select id from item")}
    busy = busy_families(db) if notes_only else set()
    if not notes_only:
        removed, archived = senses.reviewed_exclusions(db)
        seen = {(u, f, w.casefold()) for u, f, w, *_ in senses.records(db, exclusions=(removed, archived))}
    notes = {(u, f, d["archive"], d["position"], d["basis"]): d
             for u, f, d in senses.note_references(db)}
    pending = []
    stats = Counter()
    sources = db.execute("""select distinct content from archive_source
        where (not ? and origin='collect' and path like '%.jsonl')
           or path like '%/editorial_sensory.jsonl' or path='editorial_sensory.jsonl'
        order by content""", (notes_only,))
    for (key,) in sources:
        stats["files"] += 1
        for pos, data in lines(db, key):
            origin = dict(archive=key, position=pos, review_only=True)
            for u, f, w in () if notes_only else mentions(data):
                ident = u, f, w.casefold()
                if u in live and ident not in seen and (key, pos, u, f, w) not in archived:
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
            for u, f, n, meta in note_fields(data):
                if u not in live:
                    continue
                marker = u, f, key, pos, n
                previous = notes.get(marker)
                if previous:
                    if any(k in previous and previous[k] != v for k, v in meta.items()):
                        stats["scope_conflict"] += 1
                        continue
                    if meta.keys() <= previous.keys():
                        continue
                if u in busy:
                    stats["busy_notes"] += 1
                    continue
                note = dict(previous or origin, basis=n, **meta)
                notes[marker] = note
                pending.append((u, f, "archived_note", note))
                stats["scope_added" if previous else "notes"] += 1
                if f == "texture_note" and not previous:
                    stats["texture"] += 1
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
