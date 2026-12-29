"""Validate blinded catalog reviews and pool unresolved cases. No DB writes."""

import random
import re
from collections import defaultdict

from tools.catalog.normalization.abv import AlcoholStrength

_QUANTITY = re.compile(
    r"(최소|최대|약|평균)?\s*(\d+(?:[.,]\d+)?)"
    r"(?:\s*[-–—~]\s*(\d+(?:[.,]\d+)?))?"
    r"\s*([°º]\s*C|℃|%|시간|분|일|주|개월|년|kg|g|[mM]?[lL])"
)


def _quantities(value):
    for qualifier, low, high, unit in _QUANTITY.findall(value):
        unit = unit.replace(" ", "").replace("℃", "°C").replace("º", "°").lower()
        yield qualifier, low.replace(",", "."), high.replace(",", "."), unit


def _process_bindings(reading):
    """Map explicit amounts to their stages and subjects, without inferring either."""
    bindings = defaultdict(set)
    for step, subject, amount in reading.get("bindings", ()):
        if not step or not subject or not _QUANTITY.fullmatch(amount):
            raise ValueError("Expected an explicit step, subject and one quantity")
        _, low, high, unit = next(_quantities(amount))
        bindings[low, high, unit].add((step, subject))
    return bindings


def process_differences(first, second):
    """Flag discrepancies for review. Agreement does not prove stage or scope."""

    issues = []
    if set(first["facts"]) != set(second["facts"]):
        issues.append("steps")
    if list(_quantities(first["value"])) != list(_quantities(second["value"])):
        issues.append("quantities")
    left, right = _process_bindings(first), _process_bindings(second)
    if any(left[q] != right[q] for q in left.keys() & right.keys()):
        issues.append("quantity_scope")
    return issues


def sample_cases(rows, *, percent=10, seed="catalog"):
    """Draw a repeatable product sample, rounded up within each category."""
    if type(percent) is not int or not 0 <= percent <= 100:
        raise ValueError("Expected an integer sample percentage from 0 to 100")
    groups = defaultdict(list)
    for case, task in index_cases(rows).items():
        groups[task.get("category")].append(case)
    selected = set()
    for category, cases in groups.items():
        count = (len(cases) * percent + 99) // 100
        rng = random.Random(f"{seed}:{category}")
        selected.update(rng.sample(sorted(cases), count))
    return selected


def prior_checks(source, prior):
    """Compare only like-for-like metrics for an identified release."""
    issues = set()
    for record in prior:
        for key in ("sake_meter_value", "acidity"):
            if (
                source.get(key) is not None
                and record.get(key) is not None
                and source[key] != record[key]
            ):
                issues.add(key)
        current = source.get("rice_polishing_percent")
        if current is None:
            continue
        for key in ("rice_polishing_percent", "rice_by_use", "rice_polishing_by_role"):
            old = record.get(key)
            if old is None or isinstance(current, dict) != isinstance(old, dict):
                continue
            if isinstance(current, dict):
                if any(current[k] != old[k] for k in current.keys() & old.keys()):
                    issues.add("prior_polishing")
            elif current != old:
                issues.add("prior_polishing")
    return sorted(issues)


def identity_holds(source, target):
    """Keep release conflicts open even after a positive identity vote."""
    issues = set(prior_checks(source, target.get("prior", ())))
    if "variable_bottling" in source.get("flags", ()):
        issues.add("missing_bottling")
    value = target.get("abv")
    low, high = source.get("abv_min_percent"), source.get("abv_max_percent")
    if low is not None or high is not None:
        try:
            strength = AlcoholStrength.from_fields(source)
        except ValueError as error:
            raise ValueError("Invalid strength range") from error
        if strength.low <= 0:
            raise ValueError("Invalid strength range")
        if value is not None and not strength.contains(value):
            issues.add("catalog_strength")
    elif source.get("upper_exclusive", False) is not False:
        raise ValueError("Invalid exclusive ABV bound")
    elif value is not None and source.get("abv_percent") not in (None, value):
        issues.add("catalog_strength")
    return sorted(issues)


def detail_checks(source, reading, *, target=None, conflicts=()):
    """Compare a single release's independent readings before review.

    Use only product-scoped values in source. Missing evidence remains
    missing. Flags here request a second reading, never a catalog update.
    """
    issues = set(conflicts)
    issues.update(set(identity_holds(source, target or {})) - {"missing_bottling"})
    issues.update(set(source.get("flags", ())) & {"proof_review", "abv_conflict"})
    if source.get("abv_percent") != reading.get("abv"):
        issues.add("strength_reading")
    bounds = None
    if source.get("abv_min_percent") is not None:
        bounds = [source["abv_min_percent"], source["abv_max_percent"]]
    if bounds != reading.get("range"):
        issues.add("strength_range")
    if source.get("rice_polishing_percent") != reading.get("polishing"):
        issues.add("polishing_scope")
    # Check the quantity for each component, including its unit. A swap
    # between two components can preserve the total.
    if source.get("barrel_counts") != reading.get("barrel_counts"):
        issues.add("barrel_counts")
    return sorted(issues)


def index_cases(rows):
    indexed = {}
    for row in rows:
        case = row["case"]
        if type(case) is not int or case < 1 or case in indexed:
            raise ValueError(f"Invalid or duplicate review case {case!r}")
        indexed[case] = row
    return indexed


def checked(rows, expected, codes=("Y", "N")):
    answers = index_cases(rows)
    allowed = tuple(codes)
    if answers.keys() != set(expected):
        raise ValueError("Review coverage mismatch")
    for case, row in answers.items():
        if (
            row.get("decision") not in allowed
            or type(row.get("flag")) is not bool
            or not isinstance(row.get("reason"), str)
            or not row["reason"].strip()
        ):
            raise ValueError(f"Incomplete review for case {case}")
    return answers


def pool(tasks, first_pass):
    """Return only the blind inputs needed for the combined second pass."""
    inputs = index_cases(tasks)
    if any(
        t["route"] not in {"terra", "sol"}
        or not t["kind"].strip()
        or not t["prompt"].strip()
        or (t.get("required_checks") and t["route"] != "sol")
        for t in inputs.values()
    ):
        raise ValueError("Check the review route and evidence")
    initial = checked(
        first_pass, (n for n, t in inputs.items() if t["route"] == "terra")
    )
    return [
        {key: task[key] for key in ("case", "kind", "prompt")}
        for n, task in inputs.items()
        if n not in initial or initial[n]["flag"]
    ]


def reconcile(tasks, first_pass, second_pass):
    """Keep source-level conflicts open even when the second reviewer omits a flag."""
    tasks, first_pass = list(tasks), list(first_pass)
    pending = pool(tasks, first_pass)
    final = index_cases(first_pass) | checked(second_pass, (t["case"] for t in pending))
    return [
        dict(
            final[t["case"]],
            required_checks=list(t.get("required_checks", ())),
            needs_review=bool(t.get("required_checks") or final[t["case"]]["flag"]),
        )
        for t in tasks
    ]
