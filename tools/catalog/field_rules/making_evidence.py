"""Screen manufacturing facts per product and field. Never write catalog rows."""

from __future__ import annotations

from collections import defaultdict
from pathlib import Path

from tools.catalog.dictionary.item_facts import listed_keys, making_issues, sake_rice_varieties, whisky_cask_keys
from tools.catalog.field_rules import evidence as ledger
from tools.catalog.normalization.abv import strength_snapshot

AGE = "age_statement_or_nas"
CASK = "cask_details"
PEAT = "peat_details"
FINISH = "cask_finishing"
POLISH = "rice_polishing_percent"
RICE = "rice_varieties"
INGREDIENTS = "ingredient_keys"
PASTEUR = "pasteurisation"
PRESSURE = "distillation_pressure"
LISTS = {CASK, RICE, INGREDIENTS}
FERMENTATION_INPUTS = {
    "water_material",
    "yeast",
    "lactic_bacteria",
    "nuruk_starter",
    "koji_starter",
    "white_koji",
    "yellow_koji",
}
ROLES = {
    CASK: {"initial", "finish", "component"},
    RICE: {"koji", "kake"},
    INGREDIENTS: {"main", "secondary", "starter"},
}
PEAT_KEYS = {
    "unpeated_malt",
    "peated_malt",
    "lightly_peated_malt",
    "medium_peated_malt",
    "heavily_peated_malt",
}
METHODS = {
    PASTEUR: {"pasteurised", "unpasteurised"},
    PRESSURE: {"atmospheric_distillation", "vacuum_distillation"},
    PEAT: PEAT_KEYS,
}
SWITCHES = {FINISH: FINISH, "undiluted": "undiluted", "nigori": "coarse_filtered"}
SPARKLING = {"ancestral_method", "tank_secondary_fermentation", "bottle_secondary_fermentation",
             "forced_carbonation"}
FIELDS = {
    "whisky": {CASK, FINISH, PEAT, AGE},
    "sake": {RICE, POLISH, PASTEUR, "undiluted", "nigori"},
    "korean_traditional": {INGREDIENTS, PASTEUR, PRESSURE},
}


def applicable(item, field):
    if field not in FIELDS.get(item["category"], ()):
        return False
    if item["category"] == "korean_traditional":
        if field == PASTEUR:
            return item["style_key"] in ("takju", "yakju", "korean_cheongju")
        if field == PRESSURE:
            return item["style_key"] == "distilled_soju"
    return True


def is_cask(key):
    return isinstance(key, str) and key in whisky_cask_keys()


def only_fermentation_inputs(keys):
    """Water and starters alone do not identify what the beverage was made from."""
    return (
        isinstance(keys, list)
        and bool(keys)
        and all(isinstance(k, str) and k in FERMENTATION_INPUTS for k in keys)
    )


def process_facts(category, processes):
    """A generic peat tag with one strength is one fact. Multiple methods need context."""
    keys = {k for k in processes if isinstance(k, str)}
    if category == "whisky" and (casks := sorted(k for k in keys if is_cask(k))):
        yield CASK, casks
    for field, options in METHODS.items():
        found = keys & options
        if field == PEAT and found - {"unpeated_malt", "peated_malt"}:
            found.discard("peated_malt")
        if found and field in FIELDS[category]:
            yield field, next(iter(found)) if len(found) == 1 else sorted(found)
    for field, key in SWITCHES.items():
        if key in keys and field in FIELDS[category]:
            yield field, True


def invalid_amounts(item):
    """Identify only the facts affected by an invalid process measurement."""
    amounts = item.get("making_amounts")
    affected = defaultdict(dict)
    category = item["category"]
    for key, _ in making_issues(item):
        if key is None:
            fields = {CASK, *METHODS, *SWITCHES, "sparkling_method", "oak_use", "process"}
            return {field: amounts for field in fields}
        affected["process"][key] = amounts[key]
        if category == "wine":
            if key in SPARKLING:
                affected["sparkling_method"][key] = amounts[key]
            if key == "oak_wood":
                affected["oak_use"][key] = amounts[key]
        else:
            for field, _value in process_facts(category, [key]):
                affected[field][key] = amounts[key]
    return affected


def _catalog(item):
    category = item["category"]
    values = dict(process_facts(category, listed_keys(item.get("production_process_keys"))))
    ingredients = item.get("ingredient_keys") or []
    if category == "whisky":
        values[AGE] = item.get("age_statement_years")
        if values[AGE] is None and (item.get("making_details") or {}).get("age_nas") is True:
            values[AGE] = "NAS"
    elif category == "sake":
        values[POLISH] = item.get(POLISH)
        values[RICE] = sorted(k for k in listed_keys(ingredients) if k in sake_rice_varieties())
    elif isinstance(ingredients, list):
        values[INGREDIENTS] = (
            sorted(ingredients) if all(isinstance(k, str) for k in ingredients) else ingredients
        )
    return {field: v for field, v in values.items() if v is not None and v != []}


def percent(value):
    return type(value) in (int, float) and 0 < value <= 100 and round(value, 1) == value


def proportion_error(parts):
    """Relative parts have no percentage denominator. A subtotal need not reach 100."""
    if not isinstance(parts, list) or not parts or not all(isinstance(p, dict) for p in parts):
        return "invalid_proportions"
    amounts = [p["percent"] for p in parts if "percent" in p]
    ratios = [p["ratio_parts"] for p in parts if "ratio_parts" in p]
    if (
        not all(type(n) in (int, float) and n > 0 for n in [*amounts, *ratios])
        or len(amounts) + len(ratios) != len(parts)
        or (amounts and ratios)
    ):
        return "invalid_proportions"
    if sum(amounts) > 100 + 1e-9:
        return "over_total"
    return None


def _invalid(field, value, vocab):
    if field == AGE:
        if value != "NAS" and not (type(value) is int and 0 < value <= 100):
            return "invalid_age"
    elif field == POLISH:
        if isinstance(value, dict):
            if not value or value.keys() - {"koji", "kake"} or not all(map(percent, value.values())):
                return "invalid_polishing"
        elif not percent(value):
            return "invalid_polishing"
    elif field in METHODS:
        if (
            isinstance(value, list)
            and len(value) > 1
            and all(isinstance(v, str) and v in METHODS[field] for v in value)
        ):
            return "multiple_methods"
        if not isinstance(value, str) or value not in METHODS[field]:
            return "invalid_method"
    elif field in SWITCHES:
        if type(value) is not bool:
            return "invalid_flag"
    elif field in LISTS:
        if (
            not isinstance(value, list)
            or not value
            or not all(isinstance(k, str) and k.strip() for k in value)
        ):
            return "invalid_list"
        if len(set(value)) != len(value):
            return "duplicate_key"
        allowed = vocab.processes if field == CASK else vocab.ingredients
        if (
            set(value) - allowed
            or (field == CASK and not all(map(is_cask, value)))
            or (field == RICE and not set(value) <= sake_rice_varieties())
        ):
            return "unknown_key"
    else:
        return "unknown_field"
    return None


def _observation(row, items, vocab):
    scope = ledger.observation_scope(row, items, {"field", "value", "complete", "role", "proportions"})
    field = row.get("field")
    complete = row.get("complete", field not in LISTS)
    if (
        not applicable(items[scope["id"]], field)
        or type(complete) is not bool
        or "value" not in row
        or (field not in LISTS and not complete)
    ):
        raise ValueError(f"Invalid making evidence for {scope['evidence_id']}")
    value = row["value"]
    if field in LISTS and not _invalid(field, value, vocab):
        value = sorted(value)
    if "role" in row:
        if complete or row["role"] not in ROLES.get(field, ()):
            raise ValueError("A role-specific list cannot stand for the entire product")
        scope["role"] = row["role"]
    if "proportions" in row:
        if field not in (INGREDIENTS, RICE):
            raise ValueError("Ingredient proportions require an ingredient list")
        parts = row["proportions"]
        issue = proportion_error(parts)
        if not issue:
            names = [part.get("name") for part in parts]
            if (
                not isinstance(value, list)
                or any(not isinstance(k, str) or k not in value for k in names)
                or len(set(names)) != len(names)
                or any(p.keys() - {"name", "percent", "ratio_parts"} for p in parts)
            ):
                issue = "invalid_proportions"
            else:
                parts = sorted(parts, key=lambda p: p["name"])
        scope["proportions"] = parts
        if issue:
            scope["issue"] = issue
    return {**scope, "field": field, "value": value, "complete": complete}


def _compare(field, current, claims, vocab):
    """Partial lists never act as negative evidence. Role-specific values stay separate."""
    reasons = set()
    invalid_current = _invalid(field, current, vocab) if current is not None else None
    if field == POLISH and isinstance(current, dict):
        invalid_current = "invalid_polishing"
    if invalid_current:
        reasons.add(invalid_current)
    valid = []
    roles = defaultdict(set)
    for obs in claims:
        if obs.get("issue"):
            reasons.add(obs["issue"])
            continue
        value = obs["value"]
        if error := _invalid(field, value, vocab):
            reasons.add(error)
        elif field == POLISH and isinstance(value, dict):
            for role, number in value.items():
                roles[role].add(number)
        else:
            valid.append(obs)
    values = [r["value"] for r in valid]
    if current is not None and not invalid_current:
        values.append(current)
    if field in LISTS:
        if field == INGREDIENTS and (
            only_fermentation_inputs(current)
            or any(r["complete"] and only_fermentation_inputs(r["value"]) for r in valid)
        ):
            reasons.add("missing_main_ingredient")
        quantities = defaultdict(set)
        for obs in valid:
            for part in obs.get("proportions", ()):
                if "percent" in part:
                    # The same rice can have different shares in koji and kake.
                    quantities[obs.get("role"), part["name"]].add(part["percent"])
        if any(len(amounts) > 1 for amounts in quantities.values()):
            reasons.add("conflicting_proportions")
        full = [set(r["value"]) for r in valid if r["complete"]]
        if any(set(v) - whole for whole in full for v in values):
            reasons.add("conflicting_lists")
        if full and current and not invalid_current and set(current) != full[0]:
            reasons.add("catalog_difference")
        elif current and not invalid_current and any(set(r["value"]) - set(current) for r in valid):
            reasons.add("additional_keys")
        if valid and not full:
            reasons.add("partial_list")
    else:
        distinct = set(values)
        if field == PEAT and len(distinct) > 1 and "unpeated_malt" not in values:
            distinct.discard("peated_malt")
        if len(distinct) > 1:
            reasons.add("conflicting_values")
    if roles:
        if any(len(v) > 1 for v in roles.values()):
            reasons.add("same_role_conflict")
        if not values:
            reasons.add("role_specific_only")
        elif any(v != n for v in values for ns in roles.values() for n in ns):
            reasons.add("role_difference")
    direct = [r["value"] for r in valid if ledger.direct(r) and r["complete"]]
    if not direct:
        reasons.add("no_verified_product_value")
        return reasons, None
    if field == AGE and all(v == "NAS" for v in direct):
        reasons.discard("age_not_applicable")
    # Pick only an explicitly attested value. A specific peat strength includes the generic tag.
    if field == PEAT and any(v != "peated_malt" for v in direct):
        direct = [v for v in direct if v != "peated_malt"]
    return reasons, direct[0]


def _basis(item, field, current, claims, reasons):
    age = current if field == AGE else item.get("age_statement_years")
    facts = [ledger.identity(item), strength_snapshot(item), age, field, current, claims, sorted(reasons)]
    if item.get("making_details"):
        facts.append(item["making_details"])
    return ledger.fingerprint(facts)


def _state(row, prior, hold, agreed, fresh, old):
    reasons = row["reasons"]
    if old and old["result"] == "deferred":
        row.update(reason_key=old["reason_key"], next_evidence=old["next_evidence"])
        return "held"
    if old:
        value = old["value"]
        if row["field"] in LISTS:
            value = sorted(value)
        if value == agreed:
            reasons.discard("text_only")
        if reasons or value != agreed:
            reasons.add("unsupported_confirmation")
    elif prior or (hold and fresh):
        reasons.add("new_evidence")
    elif (
        hold
        and not fresh
        and not reasons.intersection(
            {
                "invalid_polishing",
                "invalid_age",
                "catalog_difference",
                "conflicting_values",
                "role_difference",
                "same_role_conflict",
                "invalid_proportions",
                "over_total",
                "duplicate_key",
                "unknown_key",
            }
        )
    ):
        row.update(reason_key="already_deferred", next_evidence=hold[1], previous=hold[0])
        return "held"
    elif not fresh and reasons <= {
        "role_specific_only",
        "partial_list",
        "no_verified_product_value",
        "text_only",
        "partial_proportions",
        "age_not_applicable",
    }:
        # Retain prior research for local comparison. It is not approval to update a product.
        return "retained"
    if reasons:
        return "review"
    if row["current"] is not None:
        return "consistent"
    if row["field"] == AGE and agreed == "NAS":
        return "not_applicable"
    row["proposal"] = {row["field"]: agreed}
    return "candidate"


def decisions(items, observations, reviews=(), *, vocab, history=None, problems=None):
    history, problems = history or {}, problems or {}
    groups = defaultdict(list)
    fresh = set()
    for group in ledger.group_observations(
        (_observation(r, items, vocab) for r in observations), "making"
    ).values():
        for obs in group:
            key = (obs["id"], obs["field"])
            groups[key].append(obs)
            fresh.add(key)
    catalog = {}
    for uid, item in items.items():
        if item["category"] not in FIELDS or item["publish_status"] != "published":
            continue
        catalog[uid] = _catalog(item)
        for field, value in catalog[uid].items():
            if applicable(item, field) and (
                _invalid(field, value, vocab) or (field == INGREDIENTS and only_fermentation_inputs(value))
            ):
                groups.setdefault((uid, field), [])
        if h := history.get(uid):
            for obs in h.making:
                if ledger.direct(obs):
                    # Apply the same vocabulary, role and proportion checks to
                    # explicitly scoped history as to a new observation.
                    data = {k: v for k, v in obs.items() if k != "previous"}
                    obs = dict(_observation(data, items, vocab), previous=obs["previous"])
                    fresh.add((uid, obs["field"]))
                groups[uid, obs["field"]].append(obs)
    reviews = list(reviews)
    scopes = {(uid, None, field) for uid, field in groups}
    # A corrected catalog-only issue can retire without removing the old deferral.
    for review in reviews:
        uid, field = review["id"], review["field"]
        if review.get("result") == "deferred" and uid in catalog and field in FIELDS[items[uid]["category"]]:
            scopes.add((uid, None, field))
    prior = ledger.review_index(reviews, scopes, "making", lambda f, v: not _invalid(f, v, vocab))
    for (uid, field), claims in sorted(groups.items()):
        item = items[uid]
        h = history.get(uid)
        current = catalog[uid].get(field)
        claims.sort(key=lambda r: r["evidence_id"])
        reasons, agreed = _compare(field, current, claims, vocab)
        hold = None
        if not applicable(item, field):
            reasons.add("check_style")
        invalid = invalid_amounts(item)
        if field in invalid:
            reasons.add("invalid_making_amounts")
        if (
            field == FINISH
            and any(o["value"] is False for o in claims)
            and any(o.get("role") == "finish" for o in groups.get((uid, CASK), ()))
        ):
            reasons.add("finishing_disagreement")
        if h:
            hold = h.held.get(field)
            if not hold and field in (RICE, AGE):
                hold = h.held.get(INGREDIENTS if field == RICE else "age_statement_years")
            if h.conflicts & {field, "identity", "producer", "abv_percent", "style_key"}:
                reasons.add("existing_discrepancy")
            if h.held.keys() & {"identity", "*", "producer", "style_key"}:
                reasons.add("identity_unresolved")
                hold = hold or h.held.get("identity") or h.held.get("*")
        if (
            set(problems.get(uid, {})) & {"I8", "I9", "C1", "G1", "C2", "C3", "N1", "N3", "N5"}
            or item.get("abv_needs_review")
            or not item.get("producer_key")
            or not item.get("style_key")
        ):
            reasons.add("identity_unresolved")
        basis = _basis(item, field, current, claims, reasons)
        if field in invalid:
            basis = ledger.fingerprint([basis, invalid[field]])
        field_reviews = prior[uid, None, field]
        old = field_reviews.get(basis)
        if not old and field_reviews and current is not None and current == agreed and reasons <= {"text_only"}:
            old = ledger.confirmed_fill(field_reviews, _basis(item, field, None, claims, reasons))
        row = {
            "id": uid,
            "target_id": uid,
            "category": item["category"],
            "vintage_year": None,
            "field": field,
            "current": current,
            "observations": claims,
            "basis": basis,
            "reasons": reasons,
        }
        row["state"] = _state(row, field_reviews, hold, agreed, (uid, field) in fresh, old)
        row["reasons"] = sorted(reasons)
        if usable := partial_evidence(row):
            row["partial_evidence_ids"] = usable
        yield row


def partial_evidence(row):
    """Keep a verified part usable even if the whole recipe remains on hold."""
    if row["state"] == "held" and row.get("reason_key") not in {
        "partial_or_scoped", "partial_or_unscoped_recipe", "role_specific_only",
    }:
        return []
    if set(row["reasons"]) - {
        "no_verified_product_value", "text_only", "partial_list", "role_specific_only", "partial_proportions",
    }:
        return []
    return [
        obs["evidence_id"] for obs in row["observations"]
        if ledger.direct(obs) and not obs.get("issue")
        and (not obs["complete"] or (row["field"] == POLISH and isinstance(obs["value"], dict)))
    ]


def historical_evidence(row, preview=None):
    """Only for an offline comparison. A preview cannot supply a new observation."""
    if row["current"] is not None or row.get("partial_evidence_ids"):
        return []
    if set(row["reasons"]) - {
        "no_verified_product_value", "partial_list", "role_specific_only", "text_only",
    }:
        return []
    claims = row["observations"]
    if any(o["scope"] != "unscoped" or o.get("market") or o.get("ml") or o.get("release") for o in claims):
        return []
    if row["state"] == "retained":
        return [o["evidence_id"] for o in claims if o.get("previous") and not o.get("issue")]
    if (row["state"] != "held" or row.get("reason_key") not in {
        "partial_or_unscoped_recipe", "role_specific_only", "no_verified_product_value",
    } or not preview or preview.get("tier") != "historical_preview"):
        return []
    # The named history must still belong to this product and field. Match
    # the interpreted value to a separately screened input, never free text.
    refs = set(preview.get("references", []))
    if not refs or refs - {o.get("previous") for o in claims}:
        return []
    known = [o for o in claims if not o.get("previous") and not o.get("issue")]
    if row["field"] == RICE:
        wanted = {(p.get("role"), p["key"]) for p in preview["parts"] if p.get("key")}
        if not wanted or wanted != {(o.get("role"), k) for o in known for k in o["value"]}:
            return []
    elif row["field"] == POLISH:
        value = preview.get("whole_polish", preview.get("by_role"))
        if not any(o.get("previous") in refs and o["value"] == value for o in claims):
            return []
        known = [o for o in known if o["value"] == value]
    else:
        return []
    return [o["evidence_id"] for o in known]


def detail_draft(item, decisions):
    """Attach only explicit, already linked roles to a local review. Never replace a recipe."""
    held = set(item.get("fit_review_fields") or ())
    if (item.get("making_details") or item.get("abv_needs_review")
            or held & {"style_key", "producer_key", "country_code", "region_key"}):
        return None
    roles = {}
    polishing = defaultdict(set)
    result = {}
    allowed = {"role_specific_only", "partial_list", "partial_proportions", "no_verified_product_value"}
    for row in decisions:
        if row["id"] != item["id"] or row["target_id"] != item["id"] or row["category"] != item["category"]:
            raise ValueError("Manufacturing observation belongs to another product")
        if row["state"] == "held" or set(row["reasons"]) - allowed:
            continue
        field = row["field"]
        if (field in held or (field in (RICE, POLISH) and INGREDIENTS in held)
                or (field == CASK and "production_process_keys" in held)):
            continue
        for obs in row["observations"]:
            if not ledger.direct(obs) or obs.get("issue"):
                continue
            value = obs["value"]
            if field == AGE and value == "NAS" and not item.get("age_statement_years"):
                result["age_nas"] = True
            if field == POLISH and isinstance(value, dict):
                for role, level in value.items():
                    polishing[role].add(level)
            role = obs.get("role")
            if not role or role not in ROLES.get(field, ()):
                continue
            keys = item["production_process_keys"] if field == CASK else item["ingredient_keys"]
            if not set(value) <= set(listed_keys(keys)) or (role == "finish" and (FINISH not in keys or FINISH in held)):
                continue
            parts = {p["name"]: p for p in obs.get("proportions", [])}
            for key in value:
                entry = roles.setdefault((field, role, key), {"key": key, "role": role})
                for unit in ("percent", "ratio_parts"):
                    if unit in parts.get(key, {}):
                        quantity = parts[key][unit]
                        if entry.get(unit, quantity) != quantity:
                            return None
                        entry[unit] = quantity
    # A role's polishing level cannot be assigned to one of several possible rices.
    for role, levels in polishing.items():
        if len(levels) != 1 or RICE in held:
            continue
        rice = [part for (f, r, _), part in roles.items() if f == RICE and r == role]
        if not rice and "rice" in listed_keys(item.get("ingredient_keys")):
            # A purpose can be stated without a variety. Even a single named
            # rice in the product list is not proof that it served this role.
            rice = [roles.setdefault((RICE, role, "rice"), {"key": "rice", "role": role})]
        if len(rice) == 1:
            rice[0]["polishing_percent"] = next(iter(levels))
    groups = defaultdict(list)
    for (field, role, key), entry in sorted(roles.items()):
        result.setdefault("casks" if field == CASK else "ingredients", []).append(entry)
        if "percent" in entry or "ratio_parts" in entry:
            groups[role if field == RICE else field].append(entry)
    if any(proportion_error(parts) or any("percent" in p and "ratio_parts" in p for p in parts)
           for parts in groups.values()):
        return None
    return result or None


def _sake_followups(items, folder):
    observations, reviews, previews = [], [], {}
    # Follow-up sheets separate the basis-bound reviews from their preview
    # and classification files. Never interpret out_*.jsonl as approvals here.
    for path in sorted(folder.glob("*_sake_fit_reuse/reviews.jsonl")):
        inputs = list(ledger._records(path.with_name("inputs.jsonl")))
        pending = defaultdict(set)
        for obs in inputs:
            if items.get(obs["id"], {}).get("category") != "sake" or obs["field"] not in (RICE, POLISH):
                raise ValueError(f"Unexpected sake follow-up input in {path.parent.name}")
            pending[obs["id"], obs["field"]].add(obs["evidence_id"])
        for row in ledger._records(path):
            expected = pending.pop((row["id"], row["field"]), None)
            if (not expected or row.get("review_only") is not True or row.get("job") != path.parent.name
                    or sorted(expected) != sorted(row.get("evidence_ids", []))):
                raise ValueError(f"Unmatched sake follow-up review in {path.parent.name}")
            reviews.append(row)
        if pending:
            raise ValueError(f"Missing sake follow-up reviews in {path.parent.name}")
        observations.extend(inputs)
        overlay = path.with_name("overlay.jsonl")
        if overlay.exists():
            for record in ledger._records(overlay):
                for field in (RICE, POLISH):
                    if field in record:
                        previews[record["id"], field] = record[field]
    return observations, reviews, previews


def screen(items, folder: Path, history, problems, vocab):
    observations, reviews = ledger.jobs(folder, "making")
    extra, logs, previews = _sake_followups(items, folder)
    results = list(decisions(items, [*observations, *extra], [*reviews, *logs],
                             vocab=vocab, history=history, problems=problems))
    for row in results:
        preview = previews.get((row["id"], row["field"]))
        if ids := historical_evidence(row, preview):
            row["comparison_only_ids"] = ids
    return results
