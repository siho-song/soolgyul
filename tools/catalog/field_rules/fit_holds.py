"""Non-destructive inputs for fit. Only a conflict with a stored fact warrants a hold."""

from collections import defaultdict

from tools.catalog.normalization.abv import ABV_FIELDS

# A partial disclosure, a missing source or a possible midpoint is a research
# lead. None alone contradicts the bottle. Never copy a vintage hold to a parent.
CONFLICTS = {
    "abv": {
        "conflicting_values",
        "same_year_difference",
        "invalid_strength",
        "label_difference",
        "existing_discrepancy",
        "needs_review",
    },
    "grape": {
        "catalog_list_difference",
        # A wider range or an extra disclosed share can still fit the stored blend.
        "conflicting_lists",
        "conflicting_shares",
        "existing_discrepancy",
    },
    "making": {
        "catalog_difference",
        "conflicting_values",
        "multiple_methods",
        "same_role_conflict",
        "role_difference",
        "polishing_scope_unknown",
        "invalid_age",
        "invalid_polishing",
        "existing_discrepancy",
        "source_disagreement",
    },
}


def fit_holds(items, topics, signals):
    """Emit proposed exclusions only. Never clear a previous hold or replace a product value."""
    fields = defaultdict(set)
    for topic, decisions in topics:
        for row in decisions:
            uid = row["target_id"]
            if uid is None or row["state"] not in ("review", "held"):
                continue
            if not (
                CONFLICTS[topic].intersection(row["reasons"])
                or row.get("reason_key") == "source_conflict"
            ):
                continue
            key = row.get("field", "abv_percent")
            if topic == "grape" and not row["current"].get(key):
                continue
            if topic == "making" and row["current"] is None:
                continue
            fields[uid].add(key)
    for signal in signals:
        if {
            "prior_difference",
            "outside_range",
            "different_number",
            "label_difference",
        } & set(signal["checks"]):
            fields[signal["id"]].add("abv_percent")
    for uid in sorted(fields):
        item = items[uid]
        changes = {}
        if (
            "abv_percent" in fields[uid]
            and not item.get("abv_needs_review")
            and any(item.get(k) is not None for k in ABV_FIELDS)
        ):
            changes["abv_needs_review"] = True
        existing = set(item.get("fit_review_fields") or [])
        added = fields[uid] - {"abv_percent"} - existing
        if added:
            changes["fit_review_fields"] = sorted(existing | added)
        if changes:
            yield {
                "id": uid,
                "vintage_year": item.get("vintage_year"),
                "proposal": changes,
            }
