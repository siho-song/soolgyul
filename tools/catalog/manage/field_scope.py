"""Use only field-level review decisions tied to the current product and evidence."""

import json
from collections import defaultdict
from functools import cache

from tools.catalog.dictionary import project
from tools.catalog.field_rules.making_evidence import CASK
from tools.catalog.manage import fields


@cache
def cask_clues():
    """Look up maturation attributes without treating bottle ageing as a cask."""
    groups = json.loads(project.path("whisky").read_text(encoding="utf-8"))["making"]["maturations"]
    return {"wooden_cask", "multi_cask_blend"} | {
        row["key"]
        for group in groups
        if group["key"] in ("wood_species", "vessel_treatment", "maturation_regime")
        for row in group["items"]
        if not row.get("reference_only")
    }


def decisions(db, items):
    """Reuse the last matching audit. An unrelated or stale pointer cannot release a hold."""
    result = defaultdict(dict)
    sql = "select item,kind,detail from event where kind in ('catalog_trace','catalog_applicability')"
    args = ()
    if len(items) == 1:
        sql += " and item=?"
        args = (next(iter(items)),)
    for uid, kind, raw in db.execute(sql + " order by seq", args):
        if uid not in items:
            continue
        event = json.loads(raw)
        if event.get("identity") != fields.identity_stamp(items[uid]):
            continue
        if kind == "catalog_applicability":
            result[uid]["checks"] = event.get("scope_checks", {})
            result[uid]["prior"] = event.get("local_core_review", {})
            continue
        opposite = {}
        for field, h in event.get("held_fields", {}).items():
            if h.get("relation") != "other_field":
                continue
            for rid in h.get("records", []):
                ref = db.execute(
                    "select job||'/'||origin from record where item=? and id=?", (uid, rid)
                ).fetchone()
                # A replay often has the requested field. The traced source behind
                # that replay is what was verified as belonging to another field.
                if ref:
                    opposite[field] = ref[0]
        result[uid]["other"] = opposite
    return result


def classify(item, detail, gaps, decisions):
    """Separate applicability, completeness and historical reasons from the work route."""
    notes = {}
    if item["category"] == "whisky" and CASK in gaps:
        clues = cask_clues().intersection(item.get("production_process_keys") or ())
        if clues:
            notes[CASK] = ("partial", ", ".join(sorted(clues)))
    checks = decisions.get("checks", {})
    grape = checks.get("grape_requirement", {})
    if item["category"] == "wine" and grape.get("result") == "not_applicable_to_non_grape":
        notes["grape_variety_keys"] = ("not_applicable", grape.get("reason", ""))
    place = checks.get("place", {})
    if place.get("result") == "single_region_not_applicable":
        notes["region"] = ("not_applicable", place.get("reason", ""))
    prior = detail.get("history", {})
    unrelated = {
        field
        for field, ref in decisions.get("other", {}).items()
        if prior.get(field, {}).get("held") == ref
    }
    return notes, unrelated


def plan(item, detail, findings, decisions):
    gaps = fields.gaps(item)
    notes, other = classify(item, detail, gaps, decisions)
    for field, (state, _) in notes.items():
        if state == "not_applicable":
            gaps.pop(field, None)
    if other:
        history = dict(detail["history"])
        for field in other:
            history[field] = {key: ref for key, ref in history[field].items() if key != "held"}
            if not history[field]:
                del history[field]
        detail = dict(detail, history=history)
    planned = fields.routes(item, detail, findings, base=gaps)
    for field in other:
        # Never reopen collection on the strength of a cross-field reference.
        if planned.get(field) in ("missing", "alongside", "display_only"):
            planned[field] = "review_result"
    return gaps, planned, notes, other


def next_step(field, route, *, blocked, notes, other, decisions):
    """A gap may be real while this bottle is not ready for another source search."""
    if field in notes and notes[field][0] == "not_applicable":
        return "적용 제외"
    if blocked:
        return "상품 보류"
    if route == "held":
        return "해당 항목 보류"
    if field in other:
        return "보류 근거 대조"
    if route == "missing":
        return "부족한 세부 정보 조사" if field in notes else "추가 조사"
    if route in ("check_evidence", "review_result"):
        step = decisions.get("prior", {}).get(field, {}).get("step")
        if step in ("no_verified_product_value", "needs_source", "process_only", "other_process_recorded"):
            return "기존 근거 부족"
    return "기존 자료 검수"
