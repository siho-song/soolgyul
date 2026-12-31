"""Work is claimed and closed in SQLite. Files are disposable worker packets."""

import json
import tempfile
from pathlib import Path

from tools.catalog.evidence_replay import prior
from tools.catalog.evidence_store import MEASUREMENT, SECRET, research
from tools.catalog.field_contract import field_name, request_name, same_value
from tools.catalog.field_rules.replay_snapshot import decode_export
from tools.catalog.inventory import save
from tools.catalog.manage import store
from tools.catalog.manage.fields import catalog_view, identity_stamp
from tools.catalog.support import canonical_json as encode


def identity(row):
    return identity_stamp(decode_export(row))


def targets(db, *, all_items=False, estimates=False):
    blocked = {r[0] for r in db.execute("select item from blocked")}
    assigned = set(map(tuple, db.execute("select item,field from claim")))
    fields = {}
    for uid, key, route in db.execute("select item,field,route from field_work"):
        fields.setdefault(uid, {})[key] = "assigned" if (uid, key) in assigned else route
    query = """select p.current,i.identity_hold,i.scope_changed,r.status
               from products p join inspection i on i.item=p.id left join review r on r.item=p.id order by p.id"""
    for raw, held, changed, status in db.execute(query):
        item = decode_export(store.flat(json.loads(raw)))
        uid = item["id"]
        routes = fields.get(uid, {})
        route = "display_only" if estimates else "missing"
        todo = [] if uid in blocked else sorted(request_name(k) for k, v in routes.items() if v == route)
        if all_items or todo:
            yield dict(
                catalog_view(item, todo),
                fields=routes,
                identity_hold=bool(held),
                scope_changed=bool(changed),
                review=(status or "blocked") if uid in blocked else None,
            )


def packet(db, job):
    row = db.execute("select packet from assignment where job=? and status='active'", (job,)).fetchone()
    if not row:
        raise ValueError("no active assignment")
    return json.loads(row[0])


def companions(db, task):
    """Hints on a scheduled visit only. They never require answers or claim new fields."""
    from tools.catalog.sensory.bottle_observation import GAUGES, METHODS, visible

    uid = task["id"]
    if db.execute("select 1 from claim where item=?", (uid,)).fetchone():
        return {}
    routes = dict(db.execute("select field,route from field_work where item=?", (uid,)))
    alongside = sorted(
        request_name(k) for k, route in routes.items() if route == "alongside"
    )
    hints = {"alongside": alongside} if alongside else {}
    if "cask_details" in {field_name(k) for k in task["fields"]}:
        from tools.catalog.manage.field_scope import cask_clues

        saved = db.execute("select production_process_keys from item where id=?", (uid,)).fetchone()[0]
        if known := cask_clues().intersection(json.loads(saved or "[]") or []):
            hints["known_cask_attributes"] = sorted(known)
    if task["scope"] == "published":
        category = task["category"]
        style = db.execute("select style_key from item where id=?", (uid,)).fetchone()[
            0
        ]
        extra = GAUGES.keys() & visible(category, style)
        extra.update(k for k, c in METHODS.items() if c == category)
        if extra:
            prior_fields = {
                r[0]
                for r in db.execute(
                    "select distinct field from record where item=?", (uid,)
                )
            }
            todo = extra - prior_fields - routes.keys()
            if todo:
                hints["research_only"] = sorted(todo)
    return hints


def claim(db, job, size, limit, *, reopen=(), leads=None, estimates=False):
    from tools.catalog.research_batch import current_batches

    if limit < 1 or not job or Path(job).name != job or job in (".", "..") or SECRET.search(job):
        raise ValueError("invalid assignment")
    if db.execute("select 1 from assignment where job=?", (job,)).fetchone():
        raise ValueError("job name already used")
    rows = targets(db, all_items=bool(reopen) or leads is not None, estimates=estimates)
    batches = current_batches(rows, size, reopen, leads)
    tasks = []
    for n, batch in enumerate(batches[:limit], 1):
        for task in batch:
            tasks.append(dict(task, case=len(tasks) + 1, batch=n, **companions(db, task)))
    if tasks:
        db.execute("insert into assignment(job,status,packet) values(?,'active',?)", (job, encode(tasks)))
        db.executemany(
            "insert into claim values(?,?,?)",
            ((t["id"], field_name(k), job) for t in tasks for k in t["fields"]),
        )
    return tasks


def export_packet(db, job):
    tasks = packet(db, job.name)
    local = list(prior(db, tasks, job.name))
    if job.exists():
        raise FileExistsError(job)
    with tempfile.TemporaryDirectory(dir=job.parent) as d:
        stage = Path(d) / "packet"
        stage.mkdir()
        save(stage / "inputs.jsonl", tasks)
        for n in sorted({t["batch"] for t in tasks}):
            save(stage / f"in_{n}.jsonl", [t for t in tasks if t["batch"] == n])
        if local:
            save(stage / "local_evidence.jsonl", local)
        stage.rename(job)
    return dict(
        selected_ids=len(tasks),
        selected_fields=sum(len(t["fields"]) for t in tasks),
        local_first=sum(r["route"] == "local_first" for r in local),
    )


def plan(path, job, size, limit, **options):
    if job.exists() or not job.parent.is_dir() or job.parent.resolve() != path.resolve().parent / "collect":
        raise ValueError("choose a new job in the catalog collection")
    with store.connect(path, write=True) as db:
        if not claim(db, job.name, size, limit, **options):
            return dict(selected_ids=0, selected_fields=0)
    # Committed first. A crashed export can be recreated or cancelled by job name.
    with store.connect(path) as db:
        return export_packet(db, job)


def cancel(db, job):
    packet(db, job)
    db.execute("delete from claim where job=?", (job,))
    db.execute("update assignment set status='cancelled' where job=?", (job,))


def check_packet(db, job, tasks):
    if not same_value(packet(db, job), list(tasks.values())):
        raise ValueError("assignment packet changed")
    blocked = {r[0] for r in db.execute("select item from blocked")}
    for task in tasks.values():
        row = store.flat(store.product(db, task["id"]))
        if task["catalog_identity"] != identity(row) or task["id"] in blocked:
            raise ValueError("assignment requires review")


def scoped_result(task, source, result):
    """Keep passage qualifiers even if a later answer omitted them."""
    from tools.catalog.research_batch import (
        comparison_position,
        same_observation,
        strength_mismatch,
        release_mismatch,
        proof_mismatch,
    )

    field = result["field"]
    answer = source["answers"].get(field)
    if not answer or result["result"] not in {"confirmed", "deferred", "pending"}:
        raise ValueError("missing original or unknown result")
    if source.get("identity_review") and result["result"] != "deferred":
        raise ValueError("unresolved product identity")
    comparison = None
    if "evidence_position" in result:
        if result["result"] != "confirmed" or result.get("stage") != "sol":
            raise ValueError("only final review can select a bottling")
        comparison = comparison_position(task, source, field, result["evidence_position"])
    if result["result"] != "confirmed":
        return result
    refs = [
        ref
        for pos, ref in enumerate(source["evidence"], 1)
        if pos != comparison and ref.get("url")
        and (ref.get("field") == field or (not ref.get("field") and len(task["fields"]) == 1))
    ]
    if not refs:
        raise ValueError("need a source for this specific field")
    if any(not same_value(result.get(k), answer[k]) for k in MEASUREMENT & answer.keys()):
        raise ValueError("lost measurement metadata")
    if "value" not in result or (
        result.get("stage") != "sol"
        and (answer.get("risks") or not same_observation(field, answer.get("value"), result["value"]))
    ):
        raise ValueError("unresolved observation")
    row = result.copy()
    risks = set(row.get("risks", []))
    if field.endswith("_tags"):
        from tools.catalog import observations

        for attr in ("observations", "expression", "section"):
            row.pop(attr, None)
            if attr in answer:
                row[attr] = answer[attr]
        if not answer.get("observations") and not answer.get("expression"):
            # A reviewer can propose a canonical key, but the source wording must survive.
            try:
                words = observations.sensory_words(answer.get("value"))
            except ValueError:
                risks.add("scope")
            else:
                row["observations"] = [
                    dict(section=field.removesuffix("_tags"), expression=word) for word in words
                ]
        if answer.get("inferred") or answer.get("withdrawn"):
            risks.add("scope")
    if release_mismatch(task, refs) or any(
        ref.get("vintage_year") is not None and str(ref["vintage_year"]) != str(task.get("year"))
        for ref in refs
    ):
        risks.add("release")
    if strength_mismatch(task, dict(source, evidence=refs)) or proof_mismatch(task, refs):
        risks.add("strength")
    qualifiers = MEASUREMENT | {"release", "market", "ml"}
    if field == "abv_percent":
        qualifiers.update(
            ("strength_role", "abv_percent", "label_abv_percent", "abv_min_percent", "abv_max_percent")
        )
    for ref in refs:
        for key in qualifiers:
            if key in ref and ref[key] is not None:
                if key in row and not same_value(row[key], ref[key]):
                    risks.add("conflict")
                else:
                    row[key] = ref[key]
    if risks:
        row["risks"] = sorted(risks)
    return row


def finish(db, job, tasks, raw, rows):
    check_packet(db, job, tasks)
    claims = set(map(tuple, db.execute("select item,field from claim where job=?", (job,))))
    if len(rows) != len(claims) or {(r["id"], field_name(r["field"])) for r in rows} != claims:
        raise ValueError("results must cover every assigned field once")
    if raw.keys() != tasks.keys():
        raise ValueError("missing original readings")
    checked = []
    for row in rows:
        task = tasks[row["case"]]
        if (
            row["id"] != task["id"]
            or row["field"] not in task["fields"]
            or row["catalog_identity"] != task["catalog_identity"]
            or (row["scope"], row["parent_id"], row["vintage_year"])
            != (task["scope"], task["parent"], task["year"])
        ):
            raise ValueError("result for another assignment")
        checked.append(scoped_result(task, raw[row["case"]], row))
    research(db, job, tasks, raw, checked)
    for row in checked:
        task = tasks[row["case"]]
        uid, key = row["id"], field_name(row["field"])
        held = row["result"] == "deferred"
        db.execute(
            "insert into finding(job,item,field,identity,reading,status) values(?,?,?,?,?,?)",
            (job, uid, key, task["catalog_identity"], encode(row), "held" if held else "review"),
        )
        route = "held" if held else "check_evidence" if row["result"] == "confirmed" else "review_result"
        db.execute("update field_work set route=? where item=? and field=?", (route, uid, key))
    db.execute("delete from claim where job=?", (job,))
    db.execute("update assignment set status='closed' where job=?", (job,))
