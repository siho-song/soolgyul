"""Derive catalog gaps and routing independently of the historical import format."""

import hashlib

from tools.catalog.field_contract import PROFILE, field_name, request_name
from tools.catalog.field_rules import check, triage
from tools.catalog.sensory.bottle_observation import visible
from tools.catalog.sensory.level_source_grades import LEVELS
from tools.catalog.support import canonical_json


def gaps(item):
    primary, companion = triage.missing(item)
    primary.update(f for f in check.TAG_FIELDS if not item.get(f))
    if not item.get("production_process_keys"):
        primary.add("process")
    if not item.get("korea_sale_seen"):
        primary.add("korea_sale_seen")
    # Only request missing measures alongside an existing visit. Never infer a percentage.
    grapes = item.get("grape_variety_keys") or []
    shares = item.get("grape_shares") or {}
    if item["category"] == "wine" and len(grapes) > 1 and len(shares) < len(grapes):
        companion.add("grape_shares")
    axes = {"sweetness", "acidity", "body", "finish_length"}
    # Ask alongside an existing visit only for visible, storable palate levels.
    axes.update(visible(item["category"], item.get("style_key")).intersection(LEVELS))
    if item["category"] != "wine":
        axes.add("bitterness")
    companion.update(axis for axis in axes if item.get(axis) is None)
    estimates = set(triage.estimated_levels(item))
    fields = {key: "alongside" for key in companion}
    fields.update({key: "missing" for key in primary})
    fields.update({key: "display_only" for key in estimates})
    if item.get("legacy_price_estimate") and item.get("suggested_price_won") is None:
        fields["suggested_price_won"] = "excluded_price"
    return fields


def work_fields(item, prior, held, blocked, changes, *, base=None):
    fields = gaps(item) if base is None else base.copy()
    held = held | (fields.keys() if "*" in prior else set())
    for key in held & fields.keys():
        fields[key] = "held"
    for key in fields.keys() & prior.keys():
        routes = prior[key].keys()
        fields[key] = next(iter(routes)) if len(routes) == 1 else "review_result"
    for key in item.get("fit_review_fields") or []:
        fields[field_name(key)] = "review"
    if item.get("abv_needs_review"):
        fields["abv_percent"] = "review"
    for entry in changes:
        if entry["state"] == "proposed":
            fields[entry["field"]] = "proposed"
        if entry["state"] in ("identity_changed", "different", "readback_conflict"):
            fields[entry["field"]] = "reconcile"
    # Missing profiles cannot be patched by the update-only delivery path.
    if item.get("has_profile") is False:
        for key in fields.keys() & PROFILE:
            if fields[key] in ("missing", "alongside"):
                fields[key] = "alongside"
    eligible = [request_name(k) for k, route in fields.items() if route == "missing"]
    if (
        blocked
        or item["publish_status"] == "staging"
        or "reconcile" in fields.values()
        or "identity" in held
    ):
        eligible = []
    return fields, sorted(eligible)


def identity_stamp(item):
    keys = (
        "id",
        "category",
        "publish_status",
        "wine_item_id",
        "vintage_year",
        "producer_id",
        "style_key",
        "country_code",
        "name_ko",
        "name_en",
        "abv_percent",
        "abv_min_percent",
        "abv_max_percent",
    )
    return hashlib.sha256(canonical_json([item.get(k) for k in keys]).encode()).hexdigest()


def catalog_view(item, pending):
    return dict(
        id=item["id"],
        category=item["category"],
        scope=item["publish_status"],
        parent_id=item.get("wine_item_id"),
        vintage_year=item.get("vintage_year"),
        name_ko=item["name_ko"],
        name_en=item.get("name_en"),
        aliases=item.get("other_names") or [],
        producer_id=item.get("producer_id"),
        producer_en=item.get("producer_en"),
        producer_ko=item.get("producer_ko"),
        country=item.get("country_code"),
        abv=item.get("abv_percent"),
        abv_min_percent=item.get("abv_min_percent"),
        abv_max_percent=item.get("abv_max_percent"),
        style_key=item.get("style_key"),
        next_fields=pending,
        catalog_identity=identity_stamp(item),
    )


def routes(row, detail, findings, *, base=None):
    if base is None:
        base = gaps(row)
    current, _ = work_fields(
        row,
        detail.get("history", {}),
        set(detail.get("held", [])),
        False,
        detail.get("changes", []),
        base=base,
    )
    # One field may have several observations. Outstanding reviews always win.
    pending = {}
    for key, status, result in findings:
        if status == "review":
            if result == "confirmed":
                pending[key] = "check_evidence"
            else:
                pending.setdefault(key, "review_result")
        elif status == "applied":
            if key not in base:
                current.pop(key, None)
        elif status in ("held", "rejected"):
            current[key] = "held"
    return current | pending
