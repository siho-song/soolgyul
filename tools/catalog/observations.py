"""Turn cited observations into supported values, never parse a number out of prose."""

import re

from tools.catalog.dictionary import project
from tools.catalog.normalization import labels, measurements
from tools.catalog.field_contract import field_name, same_value
from tools.catalog.field_rules import check, making_evidence as making
from tools.catalog.normalization.abv import ABV_FIELDS, parse_abv
from tools.catalog.normalization.sensory_service_vocabulary import UnreviewedSense, load_service_vocabulary
from tools.catalog.sensory import expressions as sense
from tools.catalog.sensory.level_source_grades import LEVELS, stored_grade, BOTTLE

_LISTS = {"ingredient_keys", "production_process_keys", "grape_variety_keys", *check.TAG_FIELDS}


def strength(value, unit=None):
    if unit is not None and labels.text(unit).replace(" ", "").casefold() not in (
        "%",
        "%vol",
        "%vol.",
        "abv",
    ):
        raise ValueError("unsupported ABV unit")
    if type(value) in (float, int):
        value = f"{value}%"
    if unit and isinstance(value, str) and not any(mark in value for mark in ("%", "％")):
        value = value.strip() + "%"
    result = parse_abv(value)
    if result is None:
        raise ValueError("ambiguous strength evidence")
    return result


def words(value):
    if isinstance(value, str):
        # Do not split a decimal comma inside a percentage.
        value = re.split(r"(?<!\d),|,(?!\d)|[，、;]", value)
    if not isinstance(value, list) or not value:
        raise ValueError("expected a nonempty term list")
    return [labels.text(part) for part in value]


def blend(value, resolve=None):
    grapes = []
    shares = {}
    for word in words(value):
        name, percent = measurements.grape_part(word)
        grape = labels.grape(resolve("grape_variety_keys", name) if resolve else name)
        if grape in grapes:
            raise ValueError("C3 duplicate grape or alias")
        grapes.append(grape)
        if percent is not None:
            shares[grape] = percent
    return grapes, shares


def proportions(value, unit=None, resolve=None):
    if not isinstance(value, dict) or not value:
        raise ValueError("expected named percentages")
    result = {}
    for label, amount in value.items():
        key = labels.grape(resolve("grape_variety_keys", label) if resolve else label)
        if key in result:
            raise ValueError("C4 duplicate share or alias")
        result[key] = measurements.percentage(amount, unit)
    return result


# Some prior surveys kept the two halves of the process list separately.
PROCESS_PARTS = {"process_keys": "process_terms", "maturation_keys": "maturation_terms"}


def process_parts(value, category, resolve):
    if not value or value.keys() - PROCESS_PARTS.keys():
        raise ValueError("unsupported process details")
    result = []
    for part, section in PROCESS_PARTS.items():
        if part not in value:
            continue
        if not isinstance(value[part], list):
            raise ValueError("expected named process keys")
        allowed = {row["term_key"] for row in project.taxonomy()["production"][section]}
        for word in value[part]:
            word = labels.text(word)
            key = labels.term(
                "production_process_keys",
                resolve("production_process_keys", word) if resolve else word,
                category,
            )
            if key not in allowed:
                raise ValueError("wrong process section")
            result.append(key)
    if not result or len(set(result)) != len(result):
        raise ValueError("missing or duplicate process term")
    return result


def sensory_words(value):
    parts = words(value)
    if isinstance(value, str) and len(parts) > 1 and re.search(
        r"없|않|아니(?!스)|대신|보다|가수|조건|느껴지지|(?:^|\s)(?:no|not|without|if)\b", value, re.I
    ):
        raise UnreviewedSense("check the scope of the sensory statement")
    return parts


def sensory_expressions(row, field, item=None, *, unplaced=None):
    """Read only direct observations of this bottle and section, never a suggested tag."""
    item = item or {}
    uid = item.get("id", row.get("id"))
    if not sense.attributable(row, uid) or sense.section(row.get("section", field)) != field:
        raise ValueError("sensory section or product mismatch")
    observed = row.get("observations", [])
    if not isinstance(observed, list):
        raise ValueError("invalid sensory observations")
    expressions = []
    for obs in observed:
        if not isinstance(obs, dict):
            raise ValueError("invalid sensory observation")
        phase = sense.section(obs.get("section"))
        if phase and phase != field:
            continue
        if obs.get("field", field) != field or not sense.direct_observation(
            obs, uid, parent=item.get("wine_item_id"), year=item.get("vintage_year")
        ):
            raise ValueError("unverified sensory observation")
        word = labels.text(obs.get("expression"))
        if phase:
            expressions.append(word)
        elif unplaced is not None and obs.get("section") in (None, ""):
            unplaced.append(word)
        else:
            raise ValueError("invalid sensory section")
    if "expression" in row:
        if sense.section(row.get("section")) != field:
            raise ValueError("sensory section mismatch")
        expressions.append(labels.text(row["expression"]))
    return list(dict.fromkeys(expressions))


def _terms(row, key, value, item, resolve):
    category = (item or {}).get("category")
    if key == "grape_variety_keys":
        return blend(value, resolve)[0]
    if key == "production_process_keys" and isinstance(value, dict):
        if field_name(row["field"]) != "process":
            raise ValueError("review detailed process observations separately")
        return process_parts(value, category, resolve)
    values = sensory_words(value) if key in check.TAG_FIELDS else words(value)
    if key in check.TAG_FIELDS and any(sense.note(word) for word in values):
        raise UnreviewedSense(f"{key}: qualitative observation requires separate review")
    if resolve:
        values = [resolve(key, word) for word in values]
    if key in check.TAG_FIELDS:
        if sense.section(row.get("section", key)) != key:
            raise ValueError("sensory section mismatch")
        if len(set(values)) != len(values):
            raise ValueError("duplicate sensory tag")
        # A proposed tag must not silently replace the original with a broader term.
        tags = list(dict.fromkeys(labels.sensory(key, word) for word in values))
        if any(sense.impression_only(key, tag) for tag in tags):
            raise UnreviewedSense("an overall impression cannot identify an aroma")
        if row.get("observations") or row.get("expression"):
            original = sensory_expressions(row, key, item)
            if not original:
                raise ValueError("sensory section mismatch")
            if any(sense.note(word) for word in original):
                raise UnreviewedSense(f"{key}: qualitative observation requires separate review")
            if resolve:
                original = [resolve(key, word) for word in original]
            vocab = load_service_vocabulary()
            observed = vocab.normalize(labels.sensory(key, word) for word in original)
            if set(observed) != set(vocab.normalize(tags)):
                raise UnreviewedSense(f"{key}: proposed tags differ from observed expressions")
        return tags
    value = [labels.term(key, word, category) for word in values]
    if len(set(value)) != len(value):
        raise ValueError("duplicate term or alias")
    question = field_name(row["field"])
    methods = making.METHODS | {"sparkling_method": making.SPARKLING, "oak_use": {"oak_wood"}}
    if question in making.SWITCHES:
        methods[question] = {making.SWITCHES[question]}
    if (
        (question in methods and not set(value) <= methods[question])
        or (question == making.CASK and not all(map(making.is_cask, value)))
        or (question == making.RICE and not set(value) <= making.sake_rice_varieties())
    ):
        raise ValueError(f"unrelated terms in {question} evidence")
    return value


def direct_scale(value):
    return (type(value) in (int, float) and value == 5) or same_value(value, [1, 5]) or value == ["1", "5"]


def reading(row, key, *, item=None, resolve=None):
    value = row.get("value")
    if value is None or value == "" or row.get("risks"):
        raise ValueError(f"missing or disputed evidence for {key}")
    if key in ABV_FIELDS or key == "abv_text":
        return strength(value, row.get("unit"))
    if key in LEVELS and not direct_scale(row.get("scale", 5)):
        raise ValueError("unsupported sensory scale")
    value = measurements.measure(key, value, row.get("unit"))
    category = (item or {}).get("category")
    if key in _LISTS:
        return _terms(row, key, value, item, resolve)
    if key == "grape_shares":
        return proportions(value, row.get("unit"), resolve)
    if key == "making_amounts":
        return measurements.amounts(value, category, resolve)
    if key == "region_key" and isinstance(value, dict):
        if (
            set(value) != {"country_code", "region_key"}
            or not item
            or labels.country(value["country_code"]) != item.get("country_code")
        ):
            raise ValueError("conflicting region evidence")
        value = value["region_key"]
    if resolve and key in {"country_code", "region_key", "style_key"}:
        value = resolve(key, value)
    if key == "country_code":
        return labels.country(value)
    if key == "region_key" and item is not None:
        return labels.region(value, category, item.get("country_code"))
    if key == "style_key":
        return labels.term(key, value, category)
    return value


def verify_values(change, citations):
    patch = change["after"]
    references = change["sources"]
    for key, rows in citations.items():
        if key == "level_sources":
            # The grade describes an observed axis. It is never an independent finding.
            axes = patch.keys() & set(LEVELS)
            if (
                not axes
                or not isinstance(patch[key], dict)
                or any(stored_grade(patch[key].get(k)) != BOTTLE for k in axes)
                or set(references[key]) != {r for k in axes for r in references[k]}
            ):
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
