"""Read older manufacturing findings without turning free text into product facts."""

from __future__ import annotations

from tools.catalog.field_rules import evidence as ledger
from tools.catalog.field_rules import making_evidence as facts

POLISH_KEYS = (
    "rice_polishing_components",
    "rice_polishing_by_role",
    "rice_polishing_details",
    "polishing_values",
    "rice_by_use",
)
ROLES = {
    role + suffix: role for role in ("koji", "kake") for suffix in ("", "_rice", "_percent", "_rice_percent")
}


def _roles(raw):
    if isinstance(raw, dict):
        pairs = [(k, v) for k, v in raw.items() if k != "expression"]
        if len({ROLES.get(k) for k, v in pairs}) == len(pairs) and all(k in ROLES for k, v in pairs):
            return {ROLES[k]: v for k, v in pairs}
    if isinstance(raw, list) and all(isinstance(part, dict) for part in raw):
        roles = {}
        for part in raw:
            use = part.get("use", part.get("rice_role"))
            if use not in ROLES or ROLES[use] in roles:
                return None
            roles[ROLES[use]] = part.get("percent", part.get(facts.POLISH))
        return roles
    return None


def _polishing(values):
    for key in (facts.POLISH, *POLISH_KEYS, "rice_polishing_percent_lower_bound"):
        raw = values.get(key)
        if raw is None:
            continue
        if key == facts.POLISH and not isinstance(raw, (list, dict)):
            yield facts.POLISH, raw, None
        elif roles := _roles(raw):
            yield facts.POLISH, roles, None
        elif isinstance(raw, dict) and {"body_percent", "specification_table_percent"} <= raw.keys():
            yield facts.POLISH, raw, "source_disagreement"
        elif isinstance(raw, dict) and ("release" in raw or "current_percent" in raw):
            yield facts.POLISH, raw, "release_specific"
        else:
            yield facts.POLISH, raw, "polishing_scope_unknown"


def _ingredients(values):
    if values.get("conflicting_catalog_ingredients"):
        yield facts.INGREDIENTS, None, "catalog_difference"
    if keys := values.get(facts.INGREDIENTS):
        yield facts.INGREDIENTS, keys, None
    elif values.get("ingredients") or values.get("ingredient_details"):
        yield facts.INGREDIENTS, None, "text_only"
    if parts := values.get("ingredient_proportions"):
        yield facts.INGREDIENTS, parts, facts.proportion_error(parts) or "partial_proportions"


def _claims(category, values, key, status):
    processes = values.get("production_process_keys")
    if isinstance(processes, list):
        yield from ((field, value, None) for field, value in facts.process_facts(category, processes))
    if category == "whisky":
        age = values.get("age_statement_years", values.get("age_years"))
        if key in ("age_statement_years", facts.AGE) and status == "not_applicable":
            yield facts.AGE, None, "age_not_applicable"
        elif age is not None:
            yield facts.AGE, age, None
        if type(values.get("peated_malt")) is bool:
            yield facts.PEAT, "peated_malt" if values["peated_malt"] else "unpeated_malt", None
        elif values.get(facts.PEAT) or values.get("peat_composition"):
            yield facts.PEAT, None, "text_only"
        if any(values.get(k) for k in (facts.CASK, "cask", "initial_cask", "maturation", "finishing_cask")):
            yield facts.CASK, None, "text_only"
        if values.get("finishing_cask"):
            yield facts.FINISH, None, "text_only"
    elif category == "sake":
        yield from _polishing(values)
        keys = values.get(facts.INGREDIENTS)
        rice = (
            [k for k in keys if isinstance(k, str) and k in facts.sake_rice_varieties()]
            if isinstance(keys, list)
            else []
        )
        if rice:
            yield facts.RICE, rice, None
        elif any(
            values.get(k)
            for k in ("rice_grains", "rice_varieties", "rice_variety", "ingredients", "ingredient_details")
        ):
            yield facts.RICE, None, "text_only"
        count = values.get("pasteurisation_count")
        if type(count) is int and count >= 0:
            yield facts.PASTEUR, "pasteurised" if count else "unpasteurised", None
    elif category == "korean_traditional":
        yield from _ingredients(values)
    for field in facts.SWITCHES:
        if field in facts.FIELDS[category] and type(values.get(field)) is bool:
            yield field, values[field], None


def previous_making(item, row, entry, key, raw):
    category = item["category"]
    status = row["result"]
    if category not in facts.FIELDS or row.get("review_only") or row.get("id", item["id"]) != item["id"]:
        return
    if status != "confirmed" and not (
        status == "not_applicable" and key in ("age_statement_years", facts.AGE)
    ):
        return
    source_field = row["field"]
    values = raw if isinstance(raw, dict) else {source_field: raw}
    if source_field == facts.POLISH and isinstance(raw, dict) and "value" in row and source_field not in raw:
        values = {source_field: raw}
    scopes = {str(r["scope"]) for r in (row, values) if r.get("scope") is not None}
    restricted = bool(scopes - {"product", "unscoped"}) or any(
        record.get(k) is not None
        for record in (row, values)
        for k in (
            "market",
            "ml",
            "release",
            "release_id",
            "release_code",
            "release_scope",
            "release_note",
            "release_evidence",
            "cask_numbers",
            "edition",
            "batch",
            "batch_number",
            "bottling_year",
            "vintage_year",
            "vintage",
            "observed_vintage",
            "value_scope",
        )
    )
    product = not restricted and scopes == {"product"}
    flags = [r["verified"] for r in (row, values) if "verified" in r]
    verified = (
        product and status == "confirmed" and bool(flags) and all(flag is True for flag in flags)
        and all(r.get("id", item["id"]) == item["id"] and not r.get("review_only") for r in (row, values))
    )
    # Exact field/value records already use the new vocabulary. For older
    # multi-field records, extracting one list never proves it is complete.
    typed = source_field in facts.FIELDS[category] and "value" in row and not row.get("findings")
    claims = _claims(category, values, key, status)
    if typed and verified and source_field != facts.POLISH:
        claims = [(source_field, raw, None)]
    elif verified and not typed:
        # Already-normalized keys may be stored alongside the older aliases.
        # Keep both when they differ so that disagreement reaches _compare.
        exact = {
            f: values[f] for f in facts.FIELDS[category] & values.keys()
            if (f in facts.LISTS and isinstance(values[f], list)
                and all(isinstance(k, str) for k in values[f]))
            or (f in facts.METHODS and isinstance(values[f], str)) or f == facts.AGE
        }
        claims = [(f, v, error) for f, v, error in claims
                  if f not in exact or not (error == "text_only" or v == exact[f])]
        claims.extend((f, exact[f], None) for f in sorted(exact))
    for field, value, issue in claims:
        if (
            field in facts.LISTS
            and not issue
            and isinstance(value, list)
            and all(isinstance(k, str) for k in value)
        ):
            value = sorted(value)
        token = ledger.fingerprint([entry, field, value, issue, values if issue else None])
        obs = {
            "id": item["id"],
            "evidence_id": "prior_" + token,
            "previous": entry,
            "field": field,
            "scope": "release" if restricted else "product" if product else "unscoped",
            "verified": verified and not issue,
            "complete": field not in facts.LISTS,
            "value": value,
        }
        if obs["verified"]:
            obs.update(ml=None, market=None, release=None, vintage_year=None)
            if typed:
                for attr in ("role", "proportions", "complete"):
                    if attr in row:
                        obs[attr] = row[attr]
            elif any(attr in r for r in (row, values) for attr in ("role", "proportions")):
                # A role without an explicit field cannot be assigned safely.
                obs["verified"] = False
        if issue:
            obs["issue"] = issue
        yield obs
