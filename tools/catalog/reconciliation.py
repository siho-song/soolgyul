"""Compare proposals and row-level readbacks without treating either as a write log."""

import hashlib
import json
from collections import Counter, defaultdict
from datetime import datetime

from tools.catalog.evidence_import import lines
from tools.catalog.field_contract import PROFILE, destination_fields, field_name, same_value
from tools.catalog.normalization.abv import parse_abv
from tools.catalog.observations import verify_values

VERSIONS = {"version_item": "updated_at", "version_profile": "updated_profile"}


def batch_key(folder):
    # Bind the receipt to the precise evidence as well as the proposed values.
    digest = hashlib.sha256()
    for name in ("out_1.jsonl", "changes.jsonl"):
        path = folder / name
        if not path.is_file():
            raise ValueError(f"missing evidence or changes: {name}")
        with path.open("rb") as src:
            digest.update(hashlib.file_digest(src, "sha256").digest())
    return digest.hexdigest()


def revision(row, key):
    value = row.get(key) or row.get(VERSIONS[key])
    if isinstance(value, str):
        try:
            date = datetime.fromisoformat(value)
            return date if date.tzinfo else None
        except ValueError:
            pass
    return None


def verdict(item, guard, key, value, readback, *, before=None):
    if item is None:
        return "missing_item"
    if any(k not in item or not same_value(item[k], v) for k, v in guard.items()
           if k not in VERSIONS and not (readback and readback.get("batch") and k in readback["stored"])):
        return "identity_changed"
    if key not in item or not same_value(item[key], value):
        if (
            not readback
            and before
            and key in before
            and key in item
            and same_value(item[key], before[key])
            and guard.get("version_item") == item.get("updated_at")
            and (key not in PROFILE or guard.get("version_profile") == item.get("updated_profile"))
        ):
            return "proposed"
        return "different"
    identity = {"category", "publish_status", "vintage_year", "wine_item_id"}
    if not identity <= guard.keys():
        return "value_only"
    if not readback or key not in readback:
        return "matches"
    if not same_value(readback[key], value):
        return "readback_conflict"
    version = "version_profile" if key in PROFILE else "version_item"
    before = revision(guard, version)
    after = revision(readback, version)
    current = revision(item, version)
    if not (before and after and current and before < after == current):
        return "matches"
    return "readback_matches"


def check_sources(folder, changes, *, view=None):
    """A manual correction and a batch both cite scoped, value-bearing readings."""
    ticket = folder / "assignment.json"
    tasks = None
    if ticket.is_file():
        if json.loads(ticket.read_text())["status"] != "closed":
            raise ValueError("research batch not closed")
        tasks = {row["id"]: row for _, row in lines(folder / "inputs.jsonl")}
    if not (folder / "out_1.jsonl").is_file() or (tasks is None and view is None):
        raise ValueError("missing reviewed evidence")
    uids = {change["id"] for change in changes}
    current = {}
    if view is not None:
        current = {r["id"]: r for _, r in lines(view / "state.jsonl") if r["id"] in uids}
    if view is not None and current.keys() != uids:
        raise ValueError("missing catalog identity")
    approved = {}
    seen = set()
    for number, row in lines(folder / "out_1.jsonl"):
        uid = row.get("id")
        if uid not in uids:
            continue
        if tasks is not None:
            task = tasks.get(uid)
            if not task or row.get("field") not in task["fields"]:
                raise ValueError("unassigned evidence")
            expected = (task["scope"], task["parent"], task["year"])
            if row.get("catalog_identity") != task.get("catalog_identity"):
                raise ValueError("source identity changed")
        else:
            expected = tuple(current[uid].get(k) for k in ("scope", "parent_id", "vintage_year"))
            if not str(row.get("reason") or "").strip():
                raise ValueError("manual evidence requires a reason")
        if view is not None:
            item = current.get(uid, {})
            if not item or item["catalog_identity"] != row.get("catalog_identity"):
                raise ValueError(f"{uid}: catalog identity changed since assignment")
            if item.get("identity_hold") or item.get("scope_changed") or item["scope"] == "staging":
                raise ValueError("unresolved catalog identity")
        if (tuple(row.get(k) for k in ("scope", "parent_id", "vintage_year")) != expected
                or any(row.get(k) is not None for k in ("release", "market", "ml", "upper_exclusive"))):
            raise ValueError("source scope changed")
        key = uid, field_name(row["field"])
        if key in seen:
            raise ValueError("conflicting or duplicate field evidence")
        seen.add(key)
        if row.get("result") == "reused" and not row.get("previous"):
            raise ValueError("missing reference to previously reviewed evidence")
        if row.get("result") in ("confirmed", "reused"):
            approved[uid, f"out_1.jsonl:{number}"] = row
    for change in changes:
        uid = change["id"]
        citations = {}
        for key in change["after"]:
            refs = change.get("sources", {}).get(key)
            if not isinstance(refs, list) or not refs:
                raise ValueError(f"{uid}: missing evidence for {key}")
            citations[key] = []
            for ref in refs:
                source = approved.get((uid, ref)) if isinstance(ref, str) else None
                if not source or key not in destination_fields(source["field"]):
                    raise ValueError(f"{uid}: missing or unrelated evidence for {key}")
                citations[key].append(source)
        verify_values(change, citations)


def reconcile(items, folders):
    by_id = defaultdict(list)
    counts = Counter()
    for folder in folders:
        path = folder / "changes.jsonl"
        if not path.is_file():
            continue
        readbacks = {}
        batch = None
        for name in ("dev_after.jsonl", "dev_verified.jsonl"):
            if not (folder / name).is_file():
                continue
            for _, record in lines(folder / name):
                uid = record.get("id")
                if not uid:  # an aggregate count is not a row-level receipt
                    continue
                if "batch" in record:
                    batch = batch or batch_key(folder)
                    if record["batch"] != batch:
                        raise ValueError(f"readback for another batch: {uid}")
                if uid in readbacks:
                    raise ValueError(f"duplicate readback in {folder.name}: {uid}")
                readbacks[uid] = record
        for number, change in lines(path):
            uid = change.get("id")
            if not uid or "before" not in change or "after" not in change:
                counts["legacy_rows_without_diff"] += 1
                continue
            before, after = change["before"], change["after"]
            if "field" in change:
                before, after = {change["field"]: before}, {change["field"]: after}
            if isinstance(after, dict) and "abv_text" in after:
                after = after.copy()
                limits = parse_abv(after.pop("abv_text"))
                if not limits or limits.keys() & after.keys():
                    raise ValueError(f"ambiguous strength in {folder.name}:{number}")
                after.update(limits)
            if not isinstance(after, dict) or not after:
                raise ValueError(f"empty change in {folder.name}:{number}")
            receipt = readbacks.get(uid, {})
            if receipt.get("batch"):
                # The write can have derived aliases, canonical tags or merged grades.
                stored = receipt.get("stored")
                if not isinstance(stored, dict) or not after.keys() <= stored.keys():
                    raise ValueError(f"partial normalized readback: {uid}")
                after = stored
                receipt = receipt | stored
            for key, value in after.items():
                state = verdict(
                    items.get(uid), change.get("guard", {}), key, value, receipt, before=before
                )
                counts[state] += 1
                by_id[uid].append(
                    dict(field=field_name(key), state=state, ref=f"{folder.name}/{path.name}:{number}")
                )
    return by_id, counts


def fetch_receipts(folder, read):
    """Download committed values by exact job digest, never by a mutable item ID alone."""
    from uuid import UUID

    from tools.catalog.support import jsonl_bytes

    batch = batch_key(folder)
    changes = [row for _, row in lines(folder / "changes.jsonl")]
    ids = {change["id"] for change in changes}
    if not ids or len(ids) != len(changes):
        raise ValueError("empty or duplicate changes")
    found = {}
    last = ""
    while len(found) < len(ids):
        where = f" and item_id > '{last}'::uuid" if last else ""
        rows = read(
            "select batch,item_id as id,version_item,version_profile,stored from catalog_data.receipts "
            f"where batch='{batch}'{where} order by item_id limit 500"
        )
        if not rows:
            raise ValueError("no complete committed receipt for this job")
        for row in rows:
            uid = str(UUID(row["id"]))
            if uid <= last or uid not in ids or row["batch"] != batch or not row.get("stored"):
                raise ValueError("invalid receipt identity or values")
            found[uid] = row
            last = uid
    if batch_key(folder) != batch:
        raise ValueError("job changed while reading receipts")
    data = jsonl_bytes(list(found.values()))
    path = folder / "dev_after.jsonl"
    if not path.exists():
        with path.open("xb") as f:
            f.write(data)
    elif path.read_bytes() != data:
        raise ValueError("preserve existing readback")
    return len(found)


if __name__ == "__main__":
    import argparse
    from pathlib import Path

    from tools.catalog.catalog_snapshot import develop_reader

    parser = argparse.ArgumentParser(description="확인된 개발 DB 반영 내역 가져오기")
    parser.add_argument("job", type=Path)
    print(fetch_receipts(parser.parse_args().job, develop_reader))
