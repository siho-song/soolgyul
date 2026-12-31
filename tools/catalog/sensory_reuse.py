"""Find evidence for missing sensory fields without assigning product tags."""

from collections import defaultdict

from tools.catalog.research_batch import IDENTITY_RISKS
from tools.catalog.sensory import expressions as sense

SECTIONS = {"aroma", "palate", "finish"}


def unique_terms(terms):
    """Index exact labels and aliases within their permitted sections."""
    matches = defaultdict(set)
    for term in terms:
        for section in SECTIONS.intersection(term["s"]):
            for name in [term["l"], *(term.get("a") or [])]:
                if isinstance(name, str) and name.strip():
                    matches[section, name.strip()].add(term["k"])
    return {pair: next(iter(keys)) for pair, keys in matches.items() if len(keys) == 1}


def conflict_entries(checkpoint):
    """Include conflicts filed under another field. Recheck their relevance separately."""
    flags = IDENTITY_RISKS | {"conflicting_abv", "color_variant_unresolved"}
    entries = checkpoint.get("individual_results", []) + checkpoint.get(
        "previous_results", []
    )
    return [r["entry"] for r in entries if r.get("reason_key") in flags]


def observations(current, archived, record, field):
    """Compare complete snapshot rows and the narrower scope of the original answer."""
    if current != archived or not current or record.get("result") != "confirmed":
        return []
    iid, _, scope, parent, year = current[:5]
    if (not sense.attributable(record, iid) or record.get("id") != iid
            or record.get("parent_id", parent) != parent or record.get("risks")
            or any(record.get(k) for k in ("release", "market", "ml", "estimated"))):
        return []
    previous = record.get("scope")
    if scope == "vintage":
        if not parent or not year or previous not in (None, "vintage", year):
            return []
        if record.get("vintage_year", previous) != year:
            return []
    elif (
        scope not in ("published", "staging")
        or parent
        or year
        or previous not in (None, "product", scope)
        or record.get("vintage_year") is not None
    ):
        return []
    section = field.removesuffix("_tags")
    if section not in SECTIONS or field != section + "_tags":
        return []
    return [
        item
        for item in record.get("observations") or []
        if sense.direct_observation(item, iid, parent=parent, year=year)
        and sense.section(item.get("section")) == field
        and item.get("field", field) == field
        and isinstance(item.get("expression"), str)
        and item["expression"].strip()
    ]


def candidates(checkpoint, pending, current, archived, read_entry):
    """Find prior, confirmed evidence for still-open pairs. Keep separate leads separate."""
    if not current or current != archived or current[0] != checkpoint["id"]:
        return
    fields = set(pending).intersection(
        checkpoint["next_fields"], {s + "_tags" for s in SECTIONS}
    )
    if not fields:
        return
    flags = conflict_entries(checkpoint)
    seen = set()
    for row in checkpoint.get("individual_results", []) + checkpoint.get(
        "previous_results", []
    ):
        ref = row.get("entry")
        declared = (
            (row["field"],) if row.get("field") else tuple(row.get("fields") or ())
        )
        if (
            not declared
            or row.get("result") != "confirmed"
            or not ref
            or (ref, declared) in seen
        ):
            continue
        seen.add((ref, declared))
        record = read_entry(ref)
        if record.get("field") not in declared:
            continue
        for field in sorted(fields):
            items = observations(current, archived, record, field)
            if items:
                yield {
                    "id": current[0],
                    "field": field,
                    "previous": ref,
                    "observations": items,
                    "conflict_entries": flags,
                    "review_only": True,
                }
