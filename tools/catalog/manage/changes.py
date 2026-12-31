"""Only structured, scoped readings can be previewed. A named reviewer must accept that exact preview."""

import json

from tools.catalog import intake, observations
from tools.catalog.normalization.labels import dictionaries, require_clear_aliases, grape
from tools.catalog.evidence_store import digest
from tools.catalog.field_contract import (
    BLEND,
    COLLECTIBLE,
    PROFILE,
    WRITABLE,
    destination_fields,
    field_name,
    same_value,
)
from tools.catalog.field_rules import check
from tools.catalog.manage import aliases, review, sensory_history, sensory_intake, store, work
from tools.catalog.normalization.abv import ABV_FIELDS
from tools.catalog.normalization.names import replacements
from tools.catalog.normalization.sensory_service_vocabulary import UnreviewedSense
from tools.catalog.sensory.level_source_grades import DISPLAY, LEVELS
from tools.catalog.support import canonical_json as encode


def consider(db, record_id):
    """Bring a captured, same-bottle observation to review without treating it as a successful write."""
    record = db.execute(
        "select * from record where id=? and kind='extraction' and doc is not null", (record_id,)
    ).fetchone()
    if not record:
        raise ValueError("need a captured observation")
    uid, key = record["item"], field_name(record["field"])
    row = store.flat(store.product(db, uid))
    raw = json.loads(record["payload"])
    if key in check.TAG_FIELDS and record_id in sensory_history.reviewed_exclusions(db, uid)[0]:
        raise ValueError("use a fresh observation after sensory review")
    if "value" not in raw and key in check.TAG_FIELDS:
        if expressions := observations.sensory_expressions(raw, key, row, unplaced=[]):
            raw["value"] = expressions
    if "value" not in raw and key in BLEND | {"abv_percent", "making_amounts"} and raw.get(key) is not None:
        raw["value"] = raw[key]
    if (
        record["release"] != "{}"
        or (record["scope"], record["parent"], record["year"])
        != (row["publish_status"], row["wine_item_id"] or "", row["vintage_year"] or 0)
        or raw.get("catalog_identity") != work.identity(row)
        or "value" not in raw
    ):
        raise ValueError("unverified product identity or scope")
    if db.execute("select 1 from claim where item=? and field=?", (uid, key)).fetchone():
        raise ValueError("work already assigned")
    if raw.get("result", "confirmed") != "confirmed" or raw.get("next_evidence") or raw.get("reason_key"):
        raise ValueError("unresolved observation cannot be promoted")
    reading = dict(raw, record=record_id, field=record["field"], result="confirmed")
    fid = db.execute(
        """insert into finding(job,item,field,identity,reading,status)
                     values(?,?,?,?,?,'review')""",
        (record["job"], uid, key, work.identity(row), encode(reading)),
    ).lastrowid
    db.execute(
        """insert into field_work values(?,?,'check_evidence')
                  on conflict(item,field) do update set route=excluded.route""",
        (uid, key),
    )
    return fid


def decisions(db, ids):
    if not ids or len(set(ids)) != len(ids) or any(type(k) is not int for k in ids):
        raise ValueError("supply distinct finding ids")
    found = []
    for fid in sorted(ids):
        entry = db.execute("select * from finding where id=? and status='review'", (fid,)).fetchone()
        if not entry or (found and found[0]["item"] != entry["item"]):
            raise ValueError("expected open findings for one bottle")
        found.append(entry)
    return found


def reject(db, fid, reason, owner):
    if not reason.strip() or not owner.strip():
        raise ValueError("give the reviewer and reason")
    (entry,) = decisions(db, [fid])
    uid, key = entry["item"], entry["field"]
    db.execute("update finding set status='rejected' where id=?", (fid,))
    db.execute(
        """update field_work set route='held' where item=? and field=?
                  and not exists(select 1 from finding where item=? and field=? and status='review')""",
        (uid, key, uid, key),
    )
    review.log(db, uid, "reject", dict(finding=fid, owner=owner, reason=reason))


def blend_patch(raw, key, old, resolve=None):
    require_clear_aliases(old, resolve=resolve)

    def previous(k):
        return grape(resolve("grape_variety_keys", k) if resolve else k)

    if raw.get("complete_grape_list", True) is not True:
        raise ValueError("incomplete grape declaration")
    if key in raw and not same_value(raw[key], raw["value"]):
        raise ValueError("conflicting grape declarations")
    patch = {}
    if key == "grape_variety_keys":
        if raw.get("unit") not in (None, "%", "％"):
            raise ValueError("unsupported grape unit")
        grapes, shares = observations.blend(raw["value"], resolve)
        patch["grape_variety_keys"] = grapes
        if raw.get("grape_shares"):
            supplied = observations.proportions(raw["grape_shares"], raw.get("unit"), resolve)
            if any(not same_value(supplied.get(k), v) for k, v in shares.items()):
                raise ValueError("C4 conflicting percentages")
            shares = supplied
    else:
        shares = observations.proportions(raw.get("value"), raw.get("unit"), resolve)
        if "grape_variety_keys" in raw:
            declared, inline = observations.blend(raw["grape_variety_keys"], resolve)
            if set(declared) != {previous(k) for k in old.get("grape_variety_keys") or []} or inline:
                raise ValueError("check the declared grape list before applying percentages")
    if shares:
        if any(previous(k) not in shares for k in old.get("grape_shares") or {}):
            raise ValueError("cannot discard previously reported shares")
        patch["grape_shares"] = shares
    return patch


# A later observation supplements the same bottle and stage. A correction
# that deliberately removes a value still requires a separate reviewed edit.
ADDITIVE = {"production_process_keys", "ingredient_keys", *check.TAG_FIELDS}


def verified_question(raw):
    question = field_name(raw["field"])
    if (
        raw.get("result") != "confirmed"
        or raw.get("identity_review")
        or raw.get("risks", []) != []
        or raw.get("next_evidence")
        or raw.get("reason_key")
        or raw.get("upper_exclusive", False) is not False
        or any(raw.get(k) is not None for k in ("release", "market", "ml"))
    ):
        raise ValueError("unresolved evidence")
    if raw.get("estimated", False) is not False:
        raise ValueError("an estimate is not a collected fact")
    if type(raw.get("grade", 1)) is not int or raw.get("grade", 1) != 1:
        raise ValueError("need a bottle-specific observation")
    if "scale" in raw and question not in LEVELS:
        raise ValueError("unexpected measurement scale")
    return question


def extract(raw, old, resolve=None):
    question = verified_question(raw)
    if question == "abv_percent":
        if raw.get("strength_role", "bottling") != "bottling":
            raise ValueError("need a bottling strength")
        stated = observations.strength(raw["value"], raw.get("unit"))
        for key in (*ABV_FIELDS, "label_abv_percent"):
            if raw.get(key) is None:
                continue
            point = observations.strength(raw[key], "%")["abv_percent"]
            if point is None or not same_value(
                point, stated["abv_percent" if key == "label_abv_percent" else key]
            ):
                raise ValueError("conflicting strength readings")
        if old.get("abv_min_percent") is not None and stated["abv_percent"] is not None:
            raise ValueError("a point reading cannot replace a reported range")
        return stated
    if question in BLEND:
        return blend_patch(raw, question, old, resolve)
    choices = destination_fields(question) - {"level_sources"}
    if question != "making_amounts":
        choices.discard("making_amounts")
    if len(choices) != 1:
        raise ValueError("ambiguous target")
    (key,) = choices
    if key not in COLLECTIBLE:
        raise ValueError("non-collectible field")
    if key in LEVELS and raw.get("observations"):
        raise ValueError("check the underlying sensory measurements separately")
    if key in LEVELS and not observations.direct_scale(raw.get("scale")):
        raise ValueError("need a direct 1–5 reading")
    value = observations.reading(raw, key, item=old, resolve=resolve)
    if key == "region_key" and old.get(key) and value != old[key]:
        places = dictionaries()[1][old["category"]]
        if places.inside(old[key], {value}):
            raise ValueError("cannot replace a specific region with its ancestor")
    if key == "making_amounts":
        if key in raw and not same_value(raw[key], raw["value"]):
            raise ValueError("conflicting process measurements")
        existing = old.get(key) or {}
        value = existing | {k: existing.get(k, {}) | amount for k, amount in value.items()}
    if key == "korea_sale_seen" and value is not True:
        raise ValueError("a missing listing cannot invalidate sale history")
    if key in ADDITIVE:
        value = list(dict.fromkeys((old.get(key) or []) + value))
    return {key: value}


def normalized(db, old, findings):
    row = store.flat(old)
    uid = row["id"]
    after = {}
    notes = []
    book = aliases.Registry(db)
    # Scope the region first, then the grapes, even if observations arrived out of order.
    order = {"country_code": 0, "region": 1}
    for entry in sorted(findings, key=lambda x: order.get(field_name(x["field"]), 2)):
        if entry["identity"] != work.identity(row):
            raise ValueError("product identity changed")
        raw = json.loads(entry["reading"])
        if entry["field"] != field_name(raw["field"]) or entry["identity"] != raw.get("catalog_identity"):
            raise ValueError("inconsistent observation field or identity")
        base = row | {k: after[k] for k in ("country_code", "region_key") if k in after}
        field = entry["field"]
        if field in check.TAG_FIELDS:
            if raw.get("record") in sensory_history.reviewed_exclusions(db, uid)[0]:
                raise ValueError("use a fresh observation after sensory review")
            verified_question(raw)
            tags, extra = sensory_intake.partition(book, base, raw, field)
            notes.extend(dict(finding=entry["id"], field=field, **note) for note in extra)
            if not tags:
                continue
            values = {field: list(dict.fromkeys((row.get(field) or []) + tags))}
        else:
            values = extract(raw, base, book.for_item(base))
        for key, value in values.items():
            if key in after and key in ADDITIVE:
                value = list(dict.fromkeys(after[key] + value))
            elif key in after and not same_value(value, after[key]):
                raise ValueError("conflicting observations")
            after[key] = value
    if axes := after.keys() & set(LEVELS):
        after["level_sources"] = dict.fromkeys(axes, 1)
    if (after.keys() & PROFILE and not row["has_profile"]) or after.keys() - row.keys():
        raise ValueError("missing profile or original")
    change = dict(id=uid, before={k: row[k] for k in after}, after=after)
    vocab = check.Vocab.load()
    new = old
    if after:
        new = intake.prepare_change(old, change, vocab=vocab, rules=replacements(), resolve=book.for_item(row))
    intake._check_local_families(db, {uid: (old, new)})
    issues, formatting = review.inspect(db, new, vocab)
    if issues:
        raise ValueError(" / ".join(issues))
    result = store.flat(new)
    patch = {k: v for k, v in result.items() if not same_value(v, row[k])}
    if patch.keys() - (WRITABLE | {DISPLAY}):
        raise ValueError("unsupported derived change")
    return patch, formatting, notes


class WorkBlocked(ValueError):
    """Temporary workflow state. Opening a product review here would block the other job."""


def preview(db, ids):
    findings = decisions(db, ids)
    uid = findings[0]["item"]
    old = store.product(db, uid)
    row = store.flat(old)
    if db.execute("select 1 from claim where item=?", (uid,)).fetchone():
        raise WorkBlocked("active assignment")
    if db.execute("select 1 from delivery where item=? and receipt is null", (uid,)).fetchone():
        raise WorkBlocked("unacknowledged delivery")
    flags = db.execute("select identity_hold,scope_changed from inspection where item=?", (uid,)).fetchone()
    if db.execute("select 1 from incoming where id=?", (uid,)).fetchone():
        raise WorkBlocked("unreconciled development product")
    if any(flags) or row["publish_status"] == "staging":
        raise ValueError("resolve identity or publication before changing facts")
    open_fields = set().union(*(destination_fields(f["field"]) - {"level_sources"} for f in findings))
    if open_fields & BLEND:
        open_fields.update(BLEND)
    for fid, field in db.execute("select id,field from finding where item=? and status='review'", (uid,)):
        if fid not in ids and destination_fields(field) & open_fields:
            raise ValueError("review competing evidence first")
    patch, formatting, notes = normalized(db, old, findings)
    current = db.execute("select revision from review where item=?", (uid,)).fetchone()
    basis = [row, [dict(r) for r in findings], patch, current[0] if current else 0]
    if notes:
        basis.append(notes)
    batch = digest(encode(basis).encode())
    pending = sorted({n["finding"] for n in notes if n["status"] != "note"})
    return dict(batch=batch, id=uid, original=row, patch=patch, formatting=formatting,
                sensory_notes=notes, pending_findings=pending)


def persist(db, uid, original, patch, expected):
    """Write one approved version and its DEV delivery in the caller's transaction."""
    if patch:
        for table, allowed in (("item", store.ITEM), ("tasting", store.TASTING)):
            keys = sorted(set(allowed) & patch.keys())
            if keys:
                setters = ",".join(k + "=?" for k in keys)
                if (
                    db.execute(
                        f"update {table} set {setters} where id=?", (*store.bind(patch, keys), uid)
                    ).rowcount
                    != 1
                ):
                    raise ValueError("missing local destination")
        db.execute(
            "insert into delivery(batch,item,patch,original) values(?,?,?,?)",
            (expected, uid, encode(patch), encode(original)),
        )
    actual = store.flat(store.product(db, uid))
    if not same_value(actual, original | patch):
        raise ValueError("local readback mismatch")
    return actual


def decide(db, ids, *, owner, reason, expected=None):
    if not owner.strip() or not reason.strip():
        raise ValueError("a reviewer and reason are required")
    try:
        plan = preview(db, ids)
    except WorkBlocked as error:
        return {"status": "blocked", "id": decisions(db, ids)[0]["item"], "reason": str(error)}
    except (TypeError, ValueError, KeyError) as error:
        uid = decisions(db, ids)[0]["item"]
        review.flag(db, uid, str(error))
        if isinstance(error, UnreviewedSense):
            from tools.catalog.manage import terms

            terms.refresh(db)
        if isinstance(error, intake.InvalidCatalogFacts) and "C6" in error.rules:
            from tools.catalog.manage import terms

            terms.missing_grapes(db, uid, decisions(db, ids))
        return dict(status="review", id=uid, reason=str(error))
    notes = plan["sensory_notes"]
    pending = plan["pending_findings"]
    if expected is not None and expected != plan["batch"]:
        raise ValueError("preview changed")
    if pending and not plan["patch"]:
        from tools.catalog.manage import terms

        terms.refresh(db)
        return dict(status="review", id=plan["id"], reason="unresolved sensory expressions", sensory_notes=notes)
    if expected is None:
        return dict(status="preview", **plan)
    from tools.catalog.manage import develop

    if missing := develop.unavailable_details(db, plan["patch"]):
        return dict(status="blocked", id=plan["id"], reason="missing service sensory terms", terms=missing)
    store.backup(db, "reviewed catalog update " + expected[:12])
    result = _accept(db, ids, plan, owner, reason)
    if _affects_terms(plan):
        from tools.catalog.manage import terms

        terms.refresh(db)
    return result


def _accept(db, ids, plan, owner, reason):
    uid, patch, original = plan["id"], plan["patch"], plan["original"]
    expected, notes, pending = plan["batch"], plan["sensory_notes"], plan["pending_findings"]
    actual = persist(db, uid, original, patch, expected)
    db.executemany("update finding set status='applied' where id=?", ((k,) for k in ids if k not in pending))
    review.log(db, uid, "accepted", dict(
        findings=ids, owner=owner, reason=reason, batch=expected, patch=patch,
        sensory_notes=notes, pending_findings=pending,
    ))
    review.refresh_fields(db, uid, actual, plan["formatting"])
    # An accepted observation is not permission to close an unrelated review or release a hold.
    result = dict(batch=expected, id=uid, status="pending_dev" if patch else "unchanged")
    if notes:
        result.update(sensory_notes=notes, pending_findings=pending)
    return result


def _affects_terms(plan):
    return bool(plan["pending_findings"] or plan["patch"].keys() & {
        "grape_shares", "grape_variety_keys", "ingredient_keys", "region_key",
        "style_key", "production_process_keys", *check.TAG_FIELDS,
    })


def decide_many(db, ids, *, owner, reason, expected=None):
    """Review explicit findings together. Keep an independent delivery and readback per product."""
    from tools.catalog.manage import develop, terms

    if not owner.strip() or not reason.strip():
        raise ValueError("a reviewer and reason are required")
    if not ids or any(type(k) is not int for k in ids) or len(set(ids)) != len(ids):
        raise ValueError("supply distinct finding ids")
    grouped = {}
    for fid in sorted(ids):
        (entry,) = decisions(db, [fid])
        grouped.setdefault(entry["item"], []).append(fid)
    plans = []
    for uid, selected in grouped.items():
        if db.execute("select 1 from review where item=? and status<>'해소'", (uid,)).fetchone():
            raise WorkBlocked(f"{uid}: open product review")
        plan = preview(db, selected)
        if plan["pending_findings"] and not plan["patch"]:
            raise WorkBlocked(f"{uid}: unresolved sensory expressions")
        if develop.unavailable_details(db, plan["patch"]):
            raise WorkBlocked(f"{uid}: missing service sensory terms")
        plans.append(dict(plan, findings=selected))
    basis = digest(encode([[p["findings"], p["batch"]] for p in plans]).encode())
    if expected is None:
        return dict(status="preview", batch=basis, products=plans)
    if expected != basis:
        raise ValueError("preview changed")
    if not db.in_transaction:
        raise ValueError("need a managed write transaction")
    backup = store.backup(db, "reviewed catalog batch " + basis[:12])
    db.execute("savepoint accept_findings")
    try:
        results = []
        for plan in plans:
            selected = plan["findings"]
            # A preceding edit may affect a sibling, parent or producer peer.
            current = preview(db, selected)
            if current["batch"] != plan["batch"]:
                raise ValueError("preview changed within batch")
            results.append(_accept(db, selected, current, owner, reason))
        if any(_affects_terms(plan) for plan in plans):
            terms.refresh(db)
        for result in results:
            if result["status"] == "pending_dev":
                develop.render(db, result["batch"])
    except BaseException:
        db.execute("rollback to accept_findings")
        raise
    finally:
        db.execute("release accept_findings")
    return dict(status="accepted", batch=basis, products=results, backup=backup.name)


def resolve_identity(db, fid, owner, reason):
    """Release an inherited identity block only on a freshly scoped, directly checked record."""
    (entry,) = decisions(db, [fid])
    raw = json.loads(entry["reading"])
    uid = entry["item"]
    row = store.product(db, uid)
    if (
        not owner.strip()
        or not reason.strip()
        or entry["field"] != "identity"
        or raw.get("result") != "confirmed"
        or not raw.get("record")
        or raw.get("value") is not True
        or raw.get("risks")
        or raw.get("estimated", False) is not False
        or not same_value(raw.get("grade", 1), 1)
        or entry["identity"] != work.identity(store.flat(row))
    ):
        raise ValueError("identity requires matching direct evidence")
    if db.execute("select 1 from incoming where id=?", (uid,)).fetchone():
        raise ValueError("unreconciled development product")
    issues, _ = review.inspect(db, row, check.Vocab.load())
    if any(x.startswith(("C5 ", "I8 ", "I9 ", "대표 상품")) for x in issues):
        raise ValueError("family or release conflict")
    if (
        db.execute(
            """update inspection set identity_hold=0,scope_changed=0 where item=?
                 and (identity_hold or scope_changed)""",
            (uid,),
        ).rowcount
        != 1
    ):
        raise ValueError("not on identity hold")
    db.execute("update finding set status='applied' where id=?", (fid,))
    db.execute("delete from field_work where item=? and field='identity'", (uid,))
    review.log(db, uid, "identity_resolved", dict(finding=fid, owner=owner, reason=reason))
