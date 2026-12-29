"""Keep individual ABV observations local. Only emit unambiguous, scoped proposals."""

from __future__ import annotations

from collections import defaultdict
from itertools import chain
from pathlib import Path

from tools.catalog.field_rules import evidence as ledger
from tools.catalog.normalization.abv import (
    ABV_FIELDS,
    ABV_MAX,
    AlcoholStrength,
    bounds,
    separated,
    strength_snapshot,
)


def _observation(row, items):
    scope = ledger.observation_scope(row, items, {*ABV_FIELDS, "upper_exclusive"})
    try:
        strength = AlcoholStrength.from_fields(row)
    except ValueError as error:
        raise ValueError(f"Invalid ABV evidence {scope['evidence_id']}: {error}") from error
    low, high = strength.low, strength.high
    value = {"abv_percent": low} if low == high else {"abv_min_percent": low, "abv_max_percent": high}
    if strength.upper_exclusive:
        value["upper_exclusive"] = True
    return {**scope, **value}


def _identity(item):
    return ledger.identity(item) + list(strength_snapshot(item)) if item else None


def _basis(product, target, evidence, reasons, previous_values, history):
    key = ledger.fingerprint(
        [_identity(product), _identity(target), evidence, sorted(reasons),
         sorted(v.signature() for v in previous_values)]
    )
    if history and history.label_abv:
        return ledger.fingerprint([key, sorted(history.label_abv.items())])
    return key


def _assess(target, evidence, history, previous_values):
    """Restrictions narrow the evidence. They cannot make a common value eligible."""
    reasons = set()
    spans = {AlcoholStrength.from_fields(obs) for obs in evidence} | previous_values
    if any(span.upper_exclusive for span in spans):
        # Catalog ranges are closed. Preserve an open end for review without rounding it.
        reasons.add("exclusive_upper_bound")
    if not any(ledger.direct(obs) for obs in evidence):
        reasons.add("no_verified_common_value")
    if any(span.high > ABV_MAX for span in spans):
        reasons.add("invalid_strength")
    if target is None:
        reasons.add("no_catalog_vintage")
    else:
        current = bounds(target)
        if current:
            spans.add(AlcoholStrength(*current))
        elif any(target.get(k) is not None for k in ABV_FIELDS):
            reasons.add("invalid_strength")
        if target.get("abv_needs_review", False) is not False:
            reasons.add("needs_review")
    if history:
        reasons.update(history.strength_checks)
        if "abv_percent" in history.conflicts or "abv_percent" in history.local:
            reasons.add("existing_discrepancy")
        if {"identity", "vintage_link", "*"} & history.held.keys():
            reasons.add("identity_unresolved")
    if len(spans) > 1:
        # Even compatible intervals do not authorize picking a point or synthesizing an intersection.
        reasons.add("conflicting_values" if separated(spans) else "different_precision")
    return reasons


def _valid_confirmation(field, value):
    return isinstance(value, dict) and not value.keys() - set(ABV_FIELDS) and bounds(value) is not None


def decisions(items, observations, reviews=(), *, history=None, problems=None):
    """Recompute each scope from immutable inputs, independent of file and row ordering."""
    groups = ledger.group_observations((_observation(r, items) for r in observations), "ABV")
    for uid, _ in list(groups):
        groups.setdefault((uid, None), [])
    prior = ledger.review_index(
        reviews, {(uid, year, "abv_percent") for uid, year in groups}, "ABV", _valid_confirmation
    )
    children = {}
    annual = defaultdict(set)
    for item in items.values():
        key = (item.get("wine_item_id"), item.get("vintage_year"))
        if item["publish_status"] == "vintage" and (key[0], None) in groups and bounds(item):
            annual[key[0]].add(AlcoholStrength.from_fields(item))
        if item["publish_status"] == "vintage" and key in groups and key[1] is not None:
            if key in children:
                raise ValueError(f"Ambiguous catalog vintage {key}")
            children[key] = item
    for (uid, year), evidence in groups.items():
        if year is not None:
            annual[uid].update(AlcoholStrength.from_fields(o) for o in evidence)
    for key in sorted(groups, key=lambda k: (k[0], k[1] or 0)):
        uid, year = key
        product = items[uid]
        target = product if year is None else children.get(key)
        evidence = groups[key]
        h = history.get(target["id"]) if history and target else None
        parent_history = history.get(uid) if history else None
        previous_values = (
            {AlcoholStrength(v, v) for y, v in parent_history.imported_strengths if y == year}
            if parent_history else set()
        )
        if h:
            previous_values.update(h.abv_ranges)
            previous_values.update(AlcoholStrength(v, v) for v in h.numeric.get("abv_percent", ()))
        reasons = _assess(target, evidence, h, previous_values)
        for item in (product, target):
            if item and problems and set(problems.get(item["id"], ())) & {"I8", "I9", "C1", "G1", "C5", "N3", "N5"}:
                reasons.add("identity_unresolved")
        if year is not None and parent_history and "identity" in parent_history.held:
            reasons.add("identity_unresolved")
        if year is None:
            if not evidence and not previous_values:
                reasons.add("vintage_only_value")
            elif evidence and annual[uid] - {AlcoholStrength.from_fields(o) for o in evidence}:
                reasons.add("different_vintage_value")
        basis = _basis(product, target, evidence, reasons, previous_values, h)
        field_reviews = prior[uid, year, "abv_percent"]
        old = field_reviews.get(basis)
        if not reasons:
            # Exactly one distinct, verified value. Never select by record position.
            (agreed,) = {bounds(o) for o in evidence}
            if not old and field_reviews and bounds(target) == agreed:
                blank = {**target, **dict.fromkeys(ABV_FIELDS)}
                original = _basis(blank if year is None else product, blank, evidence, reasons, previous_values, h)
                old = ledger.confirmed_fill(field_reviews, original)
        if old and old["result"] == "deferred":
            state = "held"
        elif old and (reasons or bounds(old["value"]) != agreed):
            state = "review"
            reasons.add("unsupported_confirmation")
        elif not old and (field_reviews or (h and "abv_percent" in h.held)):
            state = "review"
            reasons.add("new_evidence")
        elif reasons:
            state = "review"
        else:
            state = "consistent" if bounds(target) else "candidate"
        result = {
            "id": uid,
            "vintage_year": year,
            "target_id": target["id"] if target else None,
            "state": state,
            "basis": basis,
            "reasons": sorted(reasons),
            "observations": evidence,
        }
        if any(obs["scope"] == "release" for obs in evidence):
            result["catalog_strength"] = {
                k: target[k] for k in ABV_FIELDS if target and target.get(k) is not None
            }
        if state == "held":
            result.update(reason_key=old["reason_key"], next_evidence=old["next_evidence"])
        if state == "candidate":
            low, high = agreed
            result["proposal"] = (
                {"abv_percent": low} if low == high else {"abv_min_percent": low, "abv_max_percent": high}
            )
        yield result


def screen(items, folder: Path, history, problems, *, filings=()):
    observations, reviews = ledger.jobs(folder, "abv")
    return list(decisions(items, chain(observations, filings), reviews, history=history, problems=problems))
