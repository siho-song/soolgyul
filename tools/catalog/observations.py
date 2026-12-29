"""Turn cited observations into supported values, never parse a number out of prose."""

import re
from functools import cache

from tools.catalog import evidence_replay
from tools.catalog.field_contract import field_name, same_value
from tools.catalog.field_rules import check, making_evidence as making
from tools.catalog.normalization.abv import ABV_FIELDS, parse_abv
from tools.catalog.sensory.level_source_grades import LEVELS, stored_grade, BOTTLE

_LISTS = {"ingredient_keys", "production_process_keys", "grape_variety_keys", *check.TAG_FIELDS}
_NUMERIC = {
    "rice_polishing_percent": r"\s*%?",
    "age_statement_years": r"\s*(?:years?|년)?",
    "vintage_year": "",
    **{name: "" for name in LEVELS},
}


def strength(value):
    if type(value) in (float, int):
        value = f"{value}%"
    result = parse_abv(value)
    if result is None:
        raise ValueError("ambiguous strength evidence")
    return result


@cache
def _labels():
    return evidence_replay.rules()[1]


def _terms(row, key, value):
    if isinstance(value, str):
        words = [part.strip() for part in re.split("[,，、]", value)]
        if key in check.TAG_FIELDS:
            phase = key.removesuffix("_tags")
            words = [_labels().get((phase, word), word) for word in words]
        value = words
    if not isinstance(value, list) or not value or not all(isinstance(k, str) and k for k in value):
        raise ValueError(f"unmapped {key} evidence")
    question = field_name(row["field"])
    methods = making.METHODS | {"sparkling_method": making.SPARKLING, "oak_use": {"oak_wood"}}
    if question in making.SWITCHES:
        methods[question] = {making.SWITCHES[question]}
    if ((question in methods and not set(value) <= methods[question])
            or (question == making.CASK and not all(map(making.is_cask, value)))
            or (question == making.RICE and not set(value) <= making.sake_rice_varieties())):
        raise ValueError(f"unrelated terms in {question} evidence")
    return value


def reading(row, key):
    value = row.get("value")
    if value is None or value == "" or row.get("risks"):
        raise ValueError(f"missing or disputed evidence for {key}")
    if key in ABV_FIELDS or key == "abv_text":
        return strength(value)
    if key in LEVELS and row.get("scale", 5) != 5:
        raise ValueError("unsupported sensory scale")
    if key in _NUMERIC and isinstance(value, str):
        match = re.fullmatch(r"(\d+(?:[.,]\d+)?)" + _NUMERIC[key], value.strip())
        if not match:
            raise ValueError(f"unclear evidence units for {key}")
        number = float(match[1].replace(",", "."))
        return int(number) if number.is_integer() else number
    if key in _LISTS:
        return _terms(row, key, value)
    if key == "grape_shares" and isinstance(value, dict):
        result = {}
        for grape, share in value.items():
            if isinstance(share, str):
                parsed = parse_abv(share)
                if not parsed:
                    raise ValueError("ambiguous grape percentage")
                share = parsed["abv_percent"]
                if share is None:
                    share = [parsed["abv_min_percent"], parsed["abv_max_percent"]]
            result[grape] = share
        return result
    return value


def verify_values(change, citations):
    patch = change["after"]
    references = change["sources"]
    for key, rows in citations.items():
        if key == "level_sources":
            # The grade describes an observed axis. It is never an independent finding.
            axes = patch.keys() & set(LEVELS)
            if (not axes or not isinstance(patch[key], dict)
                    or any(stored_grade(patch[key].get(k)) != BOTTLE for k in axes)
                    or set(references[key]) != {r for k in axes for r in references[k]}):
                raise ValueError("unrelated grade evidence")
            continue
        values = [reading(row, key) for row in rows]
        if key in ABV_FIELDS or key == "abv_text":
            if key == "abv_text":
                expected = strength(patch[key])
            else:
                expected = {k: patch.get(k) for k in ABV_FIELDS}
                if expected["abv_percent"] is None and not all(k in patch for k in ABV_FIELDS[1:]):
                    raise ValueError("both strength limits require evidence")
        elif key in {"production_process_keys", "ingredient_keys"}:
            # Several questions can add to one array. No citation permits erasing
            # prior components or adding an unobserved one.
            before = change.get("before", {}).get(key) or []
            if not isinstance(before, list) or not isinstance(patch[key], list):
                raise ValueError(f"expected list for {key}")
            supplied = {term for v in values for term in v}
            if set(patch[key]) == set(before) | supplied:
                continue
            raise ValueError(f"evidence mismatch for {key}")
        else:
            expected = patch[key]
        if not all(same_value(expected, v) for v in values):
            raise ValueError(f"evidence mismatch for {key}")
