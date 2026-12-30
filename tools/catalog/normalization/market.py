"""Recover listing observations for field review, separately from sale and identity decisions."""

from __future__ import annotations

from tools.catalog.dictionary.item_facts import grape_issues, grape_list_issues
from tools.catalog.normalization import labels as terms
from tools.catalog.normalization.measurements import grape_part
from tools.catalog.normalization.abv import ABV_MAX, bounds, parse_abv, strength_conflict
from tools.catalog.support import canonical_json, stable_database_uuid

CATEGORIES = {"와인": "wine", "위스키": "whisky", "사케": "sake", "우리술": "korean_traditional"}
# These are observations on the listing's scale, never bottle-level scores.
AXES = {"당도": "sweetness", "산미": "acidity", "바디": "body", "타닌": "tannin"}
FIELDS = (
    "item",
    "name_ko",
    "name_en",
    "category",
    "country",
    "abv_text",
    "abv",
    "size",
    "region",
    "grapes",
    "tastes",
    "notes",
)


def grape_candidates(labels, issues):
    """Preserve partial blends. Review unknown names and totals even if names cannot be linked."""
    if not isinstance(labels, list):
        issues.add("grape_format")
        return []
    candidates, shares, seen = [], {}, []
    for n, label in enumerate(labels):
        if not isinstance(label, str) or not label.strip():
            issues.add("grape_format")
            continue
        try:
            text, percent = grape_part(label)
        except ValueError:
            issues.add("grape_share_format")
            text, percent = label, None
        keys = terms.grape_candidates(text)
        key = None if terms.alias_review(text) else terms.grape(text)
        candidate = key if key in terms.grape_keys() else None
        if not candidate:
            issues.add("grape_identity")
        else:
            seen.append(candidate)
        entry = dict(label=label, candidates=sorted(keys), key=candidate)
        if percent is not None:
            shares[str(n)] = entry["percent"] = percent
        candidates.append(entry)
    issues.update(code for code, _ in grape_list_issues(seen, None))
    # Use positions for totals so unknown or repeated names cannot erase a percentage.
    facts = {"grape_variety_keys": [str(i) for i in range(len(labels))], "grape_shares": shares}
    issues.update(code for code, _ in grape_issues(facts, review=True))
    return candidates


def normalize(record, source):
    if (
        not record.get("top")
        or source["ref"] != f"M-{record['top']}"
        or CATEGORIES.get(record.get("category")) != source["category"]
        or not (source.get("name_ko") or source.get("name_en"))
        or any(source.get(k) != record.get(k) for k in ("name_ko", "name_en"))
    ):
        raise ValueError(f"Stale listing identity for {source['ref']}")
    raw = {k: record[k] for k in FIELDS if k in record}
    issues, proposals = set(), {}
    if raw.get("abv_text") or raw.get("abv") is not None:
        stated = parse_abv(raw.get("abv_text"))
        limits = bounds(stated or {})
        if not limits or limits[1] > ABV_MAX:
            issues.add("abv_format")
        else:
            proposals["strength"] = stated
            if raw.get("abv") is not None and strength_conflict(raw):
                issues.add("abv_derived_value")
    country = ""
    try:
        if source.get("country"):
            country = terms.country(source["country"]).lower()
        if raw.get("country"):
            stated_country = terms.country(raw["country"])
            if country and stated_country.lower() != country:
                issues.add("country_conflict")
            else:
                proposals["country_code"] = stated_country
                country = stated_country.lower()
    except ValueError:
        issues.add("country_identity")
    if raw.get("region"):
        try:
            proposals["region_key"] = terms.region(raw["region"], source["category"], country)
        except ValueError:
            issues.add("region_identity")
    if raw.get("grapes"):
        if source["category"] == "wine":
            proposals["grapes"] = grape_candidates(raw["grapes"], issues)
        else:
            issues.add("grape_scope")
    tastes = raw.get("tastes")
    if tastes and not isinstance(tastes, dict):
        issues.add("taste_format")
    elif tastes:
        for label, value in tastes.items():
            if label not in AXES or type(value) not in (float, int) or not 1 <= value <= 5:
                issues.add("taste_scale")
            else:
                proposals.setdefault("reported_levels", {})[AXES[label]] = value
    return dict(ref=source["ref"], raw=raw, proposed=proposals, issues=sorted(issues))


def review_records(records, sources, tasks, catalog):
    """Bind every archived offer to one original reference. A shortlist is never a target."""
    by_ref = {}
    for task in tasks:
        for ref in task["refs"]:
            if ref.startswith("M-"):
                if ref in by_ref:
                    raise ValueError(f"Duplicate market task {ref}")
                by_ref[ref] = task
    for record in records:
        ref = f"M-{record['top']}"
        if ref not in by_ref or ref not in sources:
            raise ValueError(f"Missing or duplicate listing {ref}")
        task = by_ref.pop(ref)
        observation = normalize(record, sources[ref])
        issues = set(observation["issues"])
        if task["route"] != "existing" or task.get("unavailable_refs"):
            issues.add("identity_review")
        ids = task["catalog_ids"]
        strength = observation["proposed"].get("strength")
        target = task.get("target_id")
        compare = target or (
            ids[0] if len(ids) == 1 and task["route"] == "review" and task["vintage_year"] is None else None
        )
        if strength and compare and strength_conflict(strength, catalog[compare]):
            issues.add("abv_conflict")
        observation.update(
            candidate_id=task["candidate_id"],
            identity_basis=task["basis"],
            compared_id=compare,
            issues=sorted(issues),
            review_only=True,
        )
        observation["basis"] = stable_database_uuid("market_facts", canonical_json(observation))
        yield observation
    if by_ref:
        raise ValueError(f"Incomplete market archive ({len(by_ref)} missing)")


def strength_reviews(folder, items):
    """Recheck high-specificity leads against current bottles. Never correct a product here."""
    from tools.catalog.discovery import key, read

    path = folder / "market_facts.jsonl"
    if not path.exists():
        return
    tasks = {
        ref: task
        for task in read([folder / "discovery.jsonl"])
        for ref in task["refs"]
        if ref.startswith("M-")
    }
    sources = {r["ref"]: r for r in read([folder / "inputs.jsonl"]) if r["ref"].startswith("M-")}
    for row in read([path]):
        ref = row["ref"]
        task = tasks.pop(ref, None)
        source = sources.get(ref)
        basis = row.pop("basis")
        if (
            not task
            or not source
            or row["identity_basis"] != task["basis"]
            or row["candidate_id"] != task["candidate_id"]
            or stable_database_uuid("market_facts", canonical_json(row)) != basis
        ):
            raise ValueError(f"Stale market facts for {ref}")
        uid = row["compared_id"]
        item = items.get(uid)
        if (
            not item
            or task.get("unavailable_refs")
            or task["vintage_year"] is not None
            or task["catalog_ids"] != [uid]
            or set(task["issues"]) - {"producer", "abv"}
            or item["publish_status"] != "published"
            or item.get("vintage_year") is not None
            or item["category"] != source["category"]
            or not source.get("country")
            or item["country_code"] != source["country"]
            or source.get("prior_ids") != [uid]
            or not all(
                key(item.get(k)) and key(item[k]) == key(source.get(k)) == key(row["raw"].get(k))
                for k in ("name_en", "name_ko")
            )
        ):
            continue
        stated = row["proposed"].get("strength")
        if stated and bounds(item) and strength_conflict(item, stated):
            yield (
                uid,
                dict(ref=ref, basis=basis, stated=stated, size=row["raw"].get("size"), review_only=True),
            )
    if tasks:
        raise ValueError("Incomplete market fact review")
