"""One lookup per bottle, with a separate decision and evidence key per field."""

from pathlib import Path

from tools.catalog.field_rules.check import FIELD_RULES
from tools.catalog.field_rules.making_evidence import detail_draft
from tools.catalog.field_rules.research_history import records


def grape_traces(folder: Path):
    """Diagnostic import comparisons cannot approve or defer a catalog fact."""
    index = {}
    for path in sorted(folder.glob("*_grape_trace/out_*.jsonl")):
        for number, row in records(path):
            if row.get("review_only") is not True or row.get("result") != "reused":
                continue
            key = (row["id"], row["target_id"], row["vintage_year"], row["field"], row["basis"])
            index[key] = {"reason": row["reason_key"], "entry": f"{path.parent.name}/{path.name}:{number}"}
    return index


def combine(items, screened, assignments, signals, topics, traces, *, makers=(), market=()):
    """Retain dispatch priority. Add local checks without authorizing additional research."""
    work = {}
    held = {(row["id"], key) for row in screened for key, d in row["fields"].items() if d["route"] == "held"}

    def bottle(target, parent, year):
        key = (target, parent, year)
        if key not in work:
            item = items[target if target is not None else parent]
            work[key] = {
                "id": parent,
                "target_id": target,
                "vintage_year": year,
                "scope": "vintage" if target is None else item.get("publish_status"),
                "category": item["category"],
                "style_key": item.get("style_key"),
                "producer": item["producer_key"],
                "name_ko": item.get("name_ko"),
                "name_en": item.get("name_en"),
                "route": "internal",
                "fields": {},
                "alongside": [],
            }
        return work[key]

    def catalog_row(uid):
        item = items[uid]
        return bottle(uid, item.get("wine_item_id") or uid, item.get("vintage_year"))

    for task in assignments:
        row = catalog_row(task["id"])
        if row["fields"]:
            raise ValueError(f"Duplicate assignment for {task['id']}")
        row["route"] = task["route"]
        row["fields"] = {k: dict(d) for k, d in task["fields"].items()}
        row["alongside"] = task["alongside"]

    # Keep the ordering from strength_work for local discrepancies.
    for signal in signals:
        if (signal["id"], "abv_percent") in held:
            continue
        field = catalog_row(signal["id"])["fields"].setdefault("abv_percent", {"route": "internal"})
        field["checks"] = signal["checks"]
        field["priority_reason"] = signal["priority_reason"]
        if "label_abv" in signal:
            field["label_abv"] = signal["label_abv"]

    making = {}
    for topic, decisions in topics:
        for decision in decisions:
            if topic == "making" and decision.get("observations"):
                making.setdefault(decision["target_id"], []).append(decision)
            if decision["state"] != "review":
                continue
            target = decision["target_id"]
            name = decision.get("field", "abv_percent")
            if (target, name) in held:
                continue
            parent, year = decision["id"], decision["vintage_year"]
            # A dated release still uses its one catalog row. Only a missing
            # wine vintage needs a lookup keyed by the requested year.
            row = catalog_row(target) if target is not None else bottle(None, parent, year)
            field = row["fields"].setdefault(name, {"route": "internal"})
            if "basis" in field:
                raise ValueError(f"Duplicate review for {parent}, {year}, {name}")
            field.update(topic=topic, basis=decision["basis"], reasons=decision["reasons"])
            if topic == "grape":
                key = (parent, target, year, name, decision["basis"])
                if key in traces:
                    field["trace"] = traces[key]

    for uid, decisions in making.items():
        item = items[uid]
        blocked = {r["field"] for r in decisions if (uid, r["field"]) in held}
        if blocked:
            item = dict(item, fit_review_fields=sorted(blocked | set(item.get("fit_review_fields") or ())))
        if draft := detail_draft(item, decisions):
            catalog_row(uid)["fields"]["making_details"] = {
                "route": "internal", "draft": draft, "basis": sorted(r["basis"] for r in decisions),
            }

    for row in screened:
        # Preserve field-level defects even when this bottle has no research assignment.
        for name, decision in row["fields"].items():
            if decision.get("reason") == "replace_kind_estimate":
                catalog_row(row["id"])["fields"][name] = dict(decision)
            if decision.get("rules") and decision["route"] in ("previous", "internal"):
                # Keep the source decision for reuse. Only the stored link needs attention.
                catalog_row(row["id"])["fields"][name] = {**decision, "route": "internal"}
        for rule in FIELD_RULES:
            for name, details in row["internal"].get(rule, {}).items():
                if (row["id"], name) in held:
                    continue
                field = catalog_row(row["id"])["fields"].setdefault(name, {"route": "internal"})
                field.setdefault("rules", {})[rule] = details
        if "N1" in row.get("rules", ()) and (row["id"], "abv_percent") not in held:
            field = catalog_row(row["id"])["fields"].setdefault("abv_percent", {"route": "internal"})
            field.update(row["fields"].get("abv_percent", {}))
        if "C7" in row["internal"] and (row["id"], "making_amounts") not in held:
            catalog_row(row["id"])["fields"]["making_amounts"] = {
                "route": "internal",
                "reasons": row["internal"]["C7"],
            }

    for uid, lead in market:
        field = catalog_row(uid)["fields"].setdefault("abv_percent", {
            "route": "held" if (uid, "abv_percent") in held else "internal",
        })
        field.setdefault("market_differences", []).append(lead)
    for candidate in makers:
        uid = candidate["id"]
        if (uid, "producer") not in held:
            field = catalog_row(uid)["fields"].setdefault("producer", {"route": "internal"})
            field["maker_review"] = candidate
    for row in work.values():
        row["alongside"] = [k for k in row["alongside"]
                            if k not in row["fields"] or row["fields"][k]["route"] == "companion"]
        yield row
