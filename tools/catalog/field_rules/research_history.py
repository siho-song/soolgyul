"""Index prior catalog research by item, release and field. Never apply the findings."""
from __future__ import annotations

import json
from collections import defaultdict
from dataclasses import dataclass, field
from pathlib import Path

from tools.catalog.dictionary.item_facts import grape_key, grape_problems, listed_keys
from tools.catalog.field_rules import evidence as ledger
from tools.catalog.field_rules import making_evidence
from tools.catalog.field_rules.making_history import previous_making
from tools.catalog.field_rules.wine_screening import refine_leads, strength_signals
from tools.catalog.normalization.abv import (
    ABV_MAX, AlcoholStrength, bounds, separated, stated_strength, strength_snapshot,
)


def records(path: Path):
    with path.open(encoding="utf-8") as stream:
        for number, line in enumerate(stream, 1):
            if line.strip():
                yield number, json.loads(line)


ALIASES = {
    "region_key": "region", "producer_key": "producer", "grapes": "grape_variety_keys",
    "grape_variety": "grape_variety_keys", "ingredients": "ingredient_keys", "ingredient_details": "ingredient_keys",
    "rice_polishing_components": "rice_polishing_percent", "rice_polishing_by_role": "rice_polishing_percent",
    "rice_grains": "rice_varieties", "rice_variety": "rice_varieties", "peated_malt": "peat_details",
    "product_identity": "identity", "release_identity": "identity",
    "production_process_keys": "process", "production_process": "process", "no_process_keys": "process",
    "age_years": "age_statement_years",
}

IDENTITY_REASONS = {
    "identity_unresolved", "identity_conflict", "identity_scope_unclear", "identity_collision",
    "identity_missing", "identity_ambiguous", "ambiguous_identity", "maker_conflict",
    "release_identity_conflict", "product_identity_unresolved", "release_identity_unresolved",
    "missing_release_key", "edition_not_resolved",
}
NON_PRODUCT_FIELDS = {"aroma_tags", "palate_tags", "finish_tags", "sensory_observations", "korea_sale_seen"}


@dataclass
class History:
    checked: dict[str, str] = field(default_factory=dict)
    held: dict[str, tuple[str, str]] = field(default_factory=dict)
    leads: set[str] = field(default_factory=set)
    conflicts: set[str] = field(default_factory=set)
    differences: dict[str, list[str]] = field(default_factory=dict)
    local: dict[str, str] = field(default_factory=dict)
    numeric: dict[str, set[float]] = field(default_factory=lambda: defaultdict(set))
    abv_ranges: set[AlcoholStrength] = field(default_factory=set)
    pilot: dict[str, str] = field(default_factory=dict)
    strength_checks: set[str] = field(default_factory=set)
    label_abv: dict[str, float] = field(default_factory=dict)
    imported_strengths: set[tuple[int | None, float]] = field(default_factory=set)
    blends: list[dict] = field(default_factory=list)
    making: list[dict] = field(default_factory=list)
    audit_holds: set[str] = field(default_factory=set)


def audit_basis(item, key):
    """Bind a review flag to the exact product and the field that was sampled."""
    if key in (making_evidence.CASK, making_evidence.FINISH):
        processes = listed_keys(item.get("production_process_keys"))
        value = dict(making_evidence.process_facts("whisky", processes)).get(key)
    elif key == "abv_percent":
        value = None  # Included in the strength snapshot below.
    elif key in ("grape_variety_keys", "rice_polishing_percent", "ingredient_keys"):
        value = item[key]
    else:
        raise ValueError(f"Unsupported audit field: {key}")
    if isinstance(value, list) and all(isinstance(v, str) for v in value):
        value = sorted(value)
    return ledger.fingerprint([ledger.identity(item), strength_snapshot(item),
                               item.get("age_statement_years"), key, value])


def _audit_holds(items, folder, history):
    # Only explicitly flagged discrepancies enter screening. Inconclusive
    # samples and matches cannot approve, erase or defer any catalog fact.
    for path in sorted(folder.glob("*_unflagged_audit/out_*.jsonl")):
        for number, row in records(path):
            if row.get("recheck") is not True:
                continue
            entry = f"{path.parent.name}/{path.name}:{number}"
            if (row.get("review_only") is not True or row.get("result") != "deferred"
                    or not row.get("next_evidence") or not row.get("basis")):
                raise ValueError(f"Invalid audit hold at {entry}")
            uid, key = row["id"], row["field"]
            if uid not in items or audit_basis(items[uid], key) != row["basis"]:
                continue
            h = history[uid]
            h.audit_holds.add(key)
            h.held[key] = (entry, row["next_evidence"])
            if key == "abv_percent":
                h.strength_checks.add("needs_review")


def _previous_blends(item, row, entry, key, raw, values):
    """Older checks often confirm one fact without identifying a complete blend."""
    if item["category"] != "wine" or row["result"] != "confirmed":
        return
    year = item.get("vintage_year")
    supplied = row.get("listed_varieties")
    names = supplied or values.get("grape_variety_keys")
    if key == "grape_variety_keys" and isinstance(raw, list):
        names = raw
    shares = values.get("grape_shares") or row.get("reported_shares")
    if key == "grape_shares" and "value" in row and "findings" not in row and not shares:
        shares = raw
    if values.get("grape_blend") and not shares:
        parts = values["grape_blend"]
        if (isinstance(parts, list)
                and all(isinstance(p, dict) and isinstance(p.get("grape"), str) and "percent" in p for p in parts)
                and len({p["grape"] for p in parts}) == len(parts)):
            shares = {p["grape"]: p["percent"] for p in parts}
    if not isinstance(names, list) and not isinstance(shares, dict):
        return
    if not names and not shares:
        return
    full = values.get("complete_grape_list", values.get("grape_list_complete", row.get("complete_grape_list")))
    compared = supplied and row.get("finding") in ("variety_match", "variety_difference")
    if compared and full is None:
        full = True
    scope = "vintage" if year else "product" if row.get("scope") == "product" or compared else "unscoped"
    if row.get("scope") in ("release", "market", "unscoped") or any(
            data.get(k) is not None for data in (row, values)
            for k in ("market", "ml", "release", "release_scope", "value_scope", "base_year", "release_evidence")):
        scope = "release"
    observation = {
        "id": item.get("wine_item_id") or item["id"], "vintage_year": year, "scope": scope,
        "evidence_id": "prior_" + ledger.fingerprint(entry),
        "verified": (scope in ("product", "vintage") and (not row.get("review_only") or bool(compared))
                     and all(r.get("verified", True) is True for r in (row, values))),
        "complete_grape_list": full is True,
        "grape_variety_keys": names or list(shares),
    }
    for attr in ("market", "ml", "release"):
        if (limit := row.get(attr, values.get(attr))) is not None:
            observation[attr] = limit
    if row.get("shares_review") == "hold" and shares:
        yield observation
        observation = dict(observation, scope="release", verified=False,
                           evidence_id=observation["evidence_id"] + "_restricted")
    yield dict(observation, grape_shares=shares)


def release_matches(item, row, values):
    if row.get("field") == "vintage_link" and row.get("ids") != [item["id"], item.get("wine_item_id")]:
        return False
    if item["category"] != "wine":
        return True
    if row.get("parent_id") and row["parent_id"] != (item.get("wine_item_id") or item["id"]):
        return False
    years = {str(y) for record in (row, values, row.get("release_evidence") or {})
             for y in (record.get("vintage_year"), record.get("observed_vintage"), record.get("vintage"))
             if y is not None}
    if str(row.get("scope")).isdigit():
        years.add(str(row["scope"]))
    target = item.get("vintage_year")
    if years:
        return years == {str(target)} and row.get("scope") not in ("product", "published")
    if row.get("scope") in ("vintage", "archived_vintage") and target is None:
        return False
    # An unscoped positive claim cannot clear a vintage. A failed lookup by ID
    # still prevents querying the same source for that ID again.
    return target is None or (row["result"] == "deferred" and row.get("scope") not in ("product", "published"))


def add_result(history: History, item, row, entry):
    raw = row.get("findings") or row.get("value")
    values = raw if isinstance(raw, dict) else {}
    status = row["result"]
    if not release_matches(item, row, values):
        return
    key = ALIASES.get(row["field"], row["field"])
    if row.get("review_only"):
        history.pilot[key] = row.get("finding", status)
    for d in row.get("field_deferrals", []):
        history.held[ALIASES.get(d["field"], d["field"])] = (entry, d["next_evidence"])
    if status == "deferred":
        targets = [key]
        if key == "multi_field_research":
            targets = (row.get("investigated_fields")
                       or [d["field"] for d in row.get("field_deferrals", [])] or ["*"])
        # An edition missing from a tasting note does not cast doubt on every product fact.
        if (set(targets) - NON_PRODUCT_FIELDS and row.get("reason_key") in IDENTITY_REASONS):
            history.held["identity"] = (entry, row["next_evidence"])
        for target in targets:
            history.held[ALIASES.get(target, target)] = (entry, row["next_evidence"])
        return
    if status not in ("confirmed", "reused", "not_applicable"):
        raise ValueError(f"Unknown research state at {entry}")
    history.making.extend(previous_making(item, row, entry, key, raw))
    blends = list(_previous_blends(item, row, entry, key, raw, values))
    history.blends.extend(blends)
    restricted_abv = (row.get("release_evidence") is not None
                      or any(data.get(k) is not None for data in (row, values)
                             for k in ("market", "ml", "release", "release_scope", "value_scope"))
                      or values.get("abv_needs_review") or row.get("scope") in ("market", "release"))
    if key == "abv_percent" and restricted_abv:
        history.local["abv_percent"] = entry
        return
    partial = bool(blends) and not any(r["verified"] and r["complete_grape_list"] for r in blends)
    if partial:
        history.local["grape_variety_keys"] = entry
    grape_keys = ("grape_variety_keys", "grape_shares")
    if key != "multi_field_research" and raw != [] and not (partial and key in grape_keys):
        history.checked[key] = entry
    for k, v in values.items():
        if (key == "grape_shares" and "value" in row) or (
                partial and ALIASES.get(k, k) in grape_keys):
            continue
        if k in ("abv_percent", "abv_min_percent", "abv_max_percent") and restricted_abv:
            history.local["abv_percent"] = entry
            continue
        if v not in (None, "", [], {}):
            history.checked[ALIASES.get(k, k)] = entry
    if status != "confirmed" or row.get("review_only"):
        return
    if item["category"] == "sake" and any(values.get(k) for k in (
            "ingredients", "ingredient_details", "ingredient_keys", "rice_polishing_components")):
        # Unstructured rice descriptions must be checked locally before looking up this bottle again.
        history.local["rice_varieties"] = entry
    if item["category"] == "whisky" and any(values.get(k) for k in (
            "initial_cask", "finishing_cask", "process", "making_details", "maturation")):
        history.local["cask_details"] = entry
    if (values.get("abv_min_percent") is not None or values.get("abv_max_percent") is not None
            or values.get("upper_exclusive", False) is not False):
        try:
            interval = stated_strength(values)
        except ValueError:
            interval = None
        if interval is None:
            history.conflicts.add("abv_percent")
        elif restricted_abv:
            history.local["abv_percent"] = entry
            history.checked.pop("abv_percent", None)
        else:
            history.abv_ranges.add(interval)
            if interval.upper_exclusive:
                history.strength_checks.add("exclusive_upper_bound")
                history.local["abv_percent"] = entry
                history.checked.pop("abv_percent", None)
            else:
                history.checked["abv_percent"] = entry
    for k in ("abv_percent", "rice_polishing_percent"):
        v = values.get(k, raw if key == k else None)
        if type(v) in (float, int):
            if k == "abv_percent" and not 0 <= v <= ABV_MAX:
                history.conflicts.add(k)
                continue
            if (k == "abv_percent" and restricted_abv) or values.get("release") or values.get("release_scope"):
                # A market- or bottling-specific claim needs matching release identifiers.
                history.local[k] = entry
                history.checked.pop(k, None)
                continue
            history.numeric[k].add(v)
            if (k == "abv_percent" and item.get(k) is not None and item[k] != v
                    and round(v, 1) == item[k] and len(history.numeric[k]) == 1):
                history.local[k] = entry
                history.checked.pop(k, None)
            elif (item.get(k) is not None and item[k] != v) or len(history.numeric[k]) > 1:
                history.conflicts.add(k)
    # A point inside a range can be consistent with it but cannot prove the point.
    if history.abv_ranges or item.get("abv_min_percent") is not None:
        intervals = list(history.abv_ranges)
        intervals.extend(AlcoholStrength(v, v) for v in history.numeric.get("abv_percent", ()))
        if current := bounds(item):
            intervals.append(AlcoholStrength(*current))
        if separated(intervals):
            history.conflicts.add("abv_percent")
    proc = values.get("production_process_keys", raw if row["field"] == "production_process_keys" else None)
    if isinstance(proc, list):
        if any(k in making_evidence.PEAT_KEYS for k in proc if isinstance(k, str)):
            history.checked["peat_details"] = entry
        if any(map(making_evidence.is_cask, proc)):
            history.checked["cask_details"] = entry
    if item["category"] != "wine":
        return
    # Older total-only records can suggest a discrepancy but cannot prove completeness.
    shares = values.get("grape_shares", raw if key == "grape_shares" and "findings" not in row else None)
    if isinstance(shares, dict) and shares:
        if grape_problems({"grape_shares": shares, "grape_variety_keys": list(shares)}):
            history.conflicts.add("grape_shares")
            return
        minimum = sum(v[0] if isinstance(v, list) else v for v in shares.values())
        full = values.get("complete_grape_list", values.get("grape_list_complete", row.get("complete_grape_list")))
        if (abs(minimum - 100) < 1e-9 and full is not False and any(r["verified"] for r in blends)):
            catalog = {grape_key(k) for k in listed_keys(item.get("grape_variety_keys"))}
            disclosed = {grape_key(k) for k in shares}
            if full:
                history.checked["grape_variety_keys"] = entry
            if disclosed != catalog:
                history.differences = {"missing": sorted(disclosed - catalog), "extra": sorted(catalog - disclosed)}


def lead_review_matches(item, frozen, key, detail_ids, label_checks):
    """A decision about an archived lead expires with the bottle or the evidence."""
    if frozen["id"] != item["id"] or key not in frozen["fields"]:
        raise ValueError("Field review does not match its input")
    if frozen["scope"] != item["publish_status"] or frozen["detail_ids"] != detail_ids:
        return False
    if key == "abv_percent" and (frozen["label_checks"] != label_checks or
                                strength_snapshot(frozen) != strength_snapshot(item)):
        return False
    return all(frozen[k] == item[k] for k in (
        "wine_item_id", "vintage_year", "name_ko", "name_en", "producer_key",
        "country_code", "region_key", "style_key", "abv_percent",
        "grape_variety_keys", "grape_shares", "production_process_keys"))


def index_history(items, research: Path, *, wine_details: Path | None = None, wine_abv: Path | None = None):
    """Use the full research job, its older field holds and later pilot checks."""
    history = defaultdict(History)
    seen = set()
    for _, row in records(research / "work_queue.jsonl"):
        uid = row["id"]
        item = items[uid]
        if uid in seen or (row["scope"], row["parent_id"], row["vintage_year"], row["category"]) != (
                item["publish_status"], item["wine_item_id"], item["vintage_year"], item["category"]):
            raise ValueError(f"Queue scope changed or duplicated: {uid}")
        seen.add(uid)
        for old in row["previous_results"]:
            for key in old.get("fields", []):
                key = ALIASES.get(key, key)
                if key in ("ingredient_keys", "peat_details", "process", "abv_percent"):
                    history[uid].held[key] = (old["entry"], "기존 조사와 다른 해당 출시분 근거")
    if seen != items.keys():
        # A new release can postdate this research job. Verify the queue
        # against its own snapshot before treating extra IDs as unreviewed.
        original = {row[0] for path in research.glob("snapshot_*.jsonl") for _, row in records(path)}
        if not original or original != seen:
            raise ValueError("Incomplete queue snapshot")
    imported_points = set()
    if wine_abv is not None:
        seen_abv = set()
        for _, row in records(wine_abv):
            uid = row["id"]
            if uid in seen_abv or uid not in items:
                raise ValueError(f"Duplicate or unknown wine strength ID: {uid}")
            seen_abv.add(uid)
            history[uid].strength_checks.update(strength_signals(items[uid], row))
            if row.get("observations"):
                history[uid].imported_strengths.update(
                    (obs["vintage_year"], obs["abv_percent"]) for obs in row["observations"])
                imported_points.add(uid)
    archive = {}
    if wine_details is not None:
        for _, row in records(wine_details):
            if row["id"] in archive:
                raise ValueError(f"Duplicate wine detail: {row['id']}")
            archive[row["id"]] = row
    lead_inputs = {}
    reviewed = set()
    for path in research.parent.glob("*_wine_field_leads/inputs.jsonl"):
        for _, snapshot in records(path):
            lead_inputs[path.parent, snapshot["case_no"]] = snapshot
            reviewed.add(snapshot["id"])
    details, labels = {}, {}
    for _, row in records(research / "wine_archive_results.jsonl"):
        if row["id"] in reviewed:
            details[row["id"]] = row["detail_input_ids"]
        leads = set(row["fact_lead_fields"])
        for old, key in (("grape", "grape_variety_keys"), ("abv", "abv_percent"),
                         ("abv_percent", "abv_percent"), ("region", "region")):
            if old in leads:
                history[row["id"]].leads.add(key)
        if "process" in leads and not row["has_archived_process_review"]:
            history[row["id"]].leads.add("process")
        if wine_details is not None and row["detail_input_ids"]:
            uid = row["id"]
            evidence = [archive[k] for k in row["detail_input_ids"]]
            history[uid].strength_checks.update(refine_leads(items[uid], history[uid].leads, evidence))
            if uid in imported_points:
                history[uid].strength_checks.discard("midpoint_candidate")
    for _, row in records(research / "whisky_screened.jsonl"):
        if row["prior_process_candidates_missing"]:
            history[row["id"]].leads.add("cask_details")
        if any(k.endswith("_whisky_peat") for k in row["prior_reviews"]):
            history[row["id"]].held.setdefault("peat_details", ("whisky_screened.jsonl", "해당 병의 피트 사용 자료"))
    for _, row in records(research / "input_label_matches.jsonl"):
        if row["id"] in reviewed:
            labels[row["id"]] = row["evidence_checks"]
        if any(x.get("maker_match") and x.get("label_abv") is not None for x in row["evidence_checks"]):
            history[row["id"]].leads.add("abv_percent")
    paths = set()
    for pattern in ("out_*.jsonl", "wine_manual_results*.jsonl", "whisky_out_*.jsonl",
                    "rice_out_*.jsonl", "*_individual_*.jsonl"):
        paths.update(research.glob(pattern))
    for pattern in ("*_catalog_multifield", "*_abv_pilot", "*_wine_recheck_pilot*", "*_wine_field_leads"):
        paths.update(research.parent.glob(pattern + "/out_*.jsonl"))
    pilot_inputs = {}
    for path in research.parent.glob("*_wine_recheck_pilot*/inputs.jsonl"):
        for _, snapshot in records(path):
            pilot_inputs[path.parent, snapshot["case_no"]] = snapshot
    for path in sorted(paths):
        for number, row in records(path):
            # A replay points back to the original decision, whose snapshot is checked below.
            # It has no pilot case of its own and cannot renew an expired hold.
            if (path.parent == research and row.get("review_only") and row.get("previous")
                    and row.get("result") in ("deferred", "reused") and "case_no" not in row):
                continue
            uid = row.get("id") or row["ids"][0]
            if path.parent.name.endswith("_wine_field_leads"):
                frozen = lead_inputs[path.parent, row["case_no"]]
                if not row.get("review_only"):
                    raise ValueError(f"Expected a review-only result: {path}:{number}")
                if uid not in items or not lead_review_matches(
                        items[uid], frozen, row["field"], details.get(uid), labels.get(uid, [])):
                    continue
            elif row.get("review_only"):
                frozen = pilot_inputs[path.parent, row["case_no"]]
                item = items[uid]
                if frozen["id"] != uid or frozen["field"] != row["field"]:
                    raise ValueError(f"Mismatched review: {path}:{number}")
                if any(frozen.get(k) != item.get(k) for k in (
                        "publish_status", "wine_item_id", "vintage_year", "style_key", "producer_key",
                        "grape_variety_keys", "grape_shares")):
                    continue
                abv = frozen.get("abv_percent")
                if strength_snapshot(dict(frozen, abv_percent=float(abv) if abv is not None else None)) != strength_snapshot(item):
                    continue
                if row["field"] == "vintage_link":
                    parent = items.get(item["wine_item_id"], {})
                    if any(frozen.get("parent_" + k) != parent.get(k) for k in ("producer_key", "style_key")):
                        continue
            if uid in items:
                add_result(history[uid], items[uid], row, f"{path.parent.name}/{path.name}:{number}")
    _audit_holds(items, research.parent, history)
    for h in history.values():
        if h.numeric.get("abv_percent"):
            h.strength_checks.discard("midpoint_candidate")
    return history
