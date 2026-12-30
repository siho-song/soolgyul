"""Checks the measured facts of a bottle row against the dictionary before they are written.

making_amounts must name the bottle's own making keys and grape_shares its own
grapes. A grape percentage can be a number or [low, high]. `python3 -m
tools.catalog.dictionary.item_facts rows.json` prints each problem and exits
non-zero when there is one.
"""

import json
import math
import sys
from functools import lru_cache
from pathlib import Path

from tools.catalog.dictionary import project
from tools.catalog.enrichment.assignments import MAX_KEYS


def range_problem(value, top: float | None) -> str | None:
    """What is wrong with a [low, high] range, or None."""
    if not (isinstance(value, list) and len(value) == 2
            and all(type(v) is int or (type(v) is float and math.isfinite(v)) for v in value)):
        return f"{value!r} is not [low, high]"
    low, high = value
    if not 0 < low <= high or (top is not None and high > top):
        return f"{value!r} is out of range"
    return None


def amount_problems(amount) -> list[str]:
    """What is wrong with one making amount: {share, partial, months}."""
    if not isinstance(amount, dict):
        return [f"amount {amount!r} is not an object"]
    out = [f"unknown field {f}" for f in set(amount) - {"share", "partial", "months"}]
    if "share" in amount and (p := range_problem(amount["share"], 100)):
        out.append(f"share {p}")
    if "months" in amount and (p := range_problem(amount["months"], None)):
        out.append(f"months {p}")
    if "partial" in amount and (amount["partial"] is not True or "share" in amount):
        out.append("partial is true only without a share")
    return out


@lru_cache(maxsize=1)
def grape_review_names() -> dict:
    """Reviewed names for the offline checker. Label spellings only suggest candidates."""
    return json.loads(Path(__file__).with_name("grape_review_names.json").read_text(encoding="utf-8"))


@lru_cache(maxsize=1)
def legacy_grape_targets() -> dict[str, str]:
    """Historical connections include search hints, abbreviations and group membership."""
    wine = json.loads(project.path("wine").read_text(encoding="utf-8"))
    grapes = {g["key"]: g for g in wine["grapes"]}
    names = grape_review_names()
    if unknown := names.keys() - grapes.keys():
        raise ValueError(f"Unknown grape name targets: {sorted(unknown)}")
    aliases = {}
    for key, grape in grapes.items():
        for source in (grape, names.get(key, {})):
            for alias in source.get("also_keys", []):
                if alias in grapes or aliases.setdefault(alias, key) != key:
                    raise ValueError(f"Ambiguous grape key: {alias}")
    return aliases


@lru_cache(maxsize=1)
def grape_groups() -> dict[str, str]:
    """Exact stored names with a broader search group. Membership does not imply equal flavour."""
    targets = legacy_grape_targets()
    known = {g["key"] for g in project.load()["drinks"]["wine"]["grapes"]}
    groups = {}
    for parent, entry in grape_review_names().items():
        for key in entry.get("members", {}):
            if key in groups or key in known or targets.get(key, parent) != parent:
                raise ValueError(f"Conflicting grape group for {key}")
            groups[key] = parent
    return groups


def grape_member_terms():
    """Members have their own names but no taste or aroma inherited from the group."""
    names = grape_review_names()
    for key, group in grape_groups().items():
        yield ("wine", "grape", key), {
            "key": key, "group": group, "label": key.replace("_", " "),
            "label_aliases": names[group]["members"][key],
        }


@lru_cache(maxsize=1)
def grape_aliases() -> dict[str, str]:
    """Only globally interchangeable names may rewrite a list or percentage key."""
    from tools.catalog.normalization.labels import alias_review

    return {k: v for k, v in legacy_grape_targets().items() if k not in grape_groups() and not alias_review(k)}


def grape_key(key: str) -> str:
    normalized = key.strip().lower()
    return grape_aliases().get(normalized, normalized)


@lru_cache(maxsize=1)
def sake_rice_varieties() -> frozenset[str]:
    # The catalog registry already links the sake grains to their parent.
    return frozenset(t["ingredient_key"] for t in project.taxonomy()["ingredients"]["terms"]
                     if t.get("parent_ingredient_key") == "rice" and t["ingredient_type_key"] == "grain"
                     and "sake" in t["applies_to_categories"])


@lru_cache(maxsize=1)
def whisky_cask_keys() -> frozenset[str]:
    """The actual new or previously filled casks, excluding wood and treatments."""
    groups = json.loads(project.path("whisky").read_text(encoding="utf-8"))["making"]["maturations"]
    return frozenset(row["key"] for group in groups if group["key"] == "prior_fill"
                     for row in group["items"] if not row.get("reference_only"))


def listed_keys(value) -> list[str]:
    """Use only well-formed key lists after C2 checks the untouched input."""
    if not isinstance(value, list) or not all(isinstance(k, str) and k.strip() for k in value):
        return []
    return value


def making_problems(row: dict) -> list[str]:
    """Check each process separately. The same wine can go through several processes."""
    return [detail for _, detail in making_issues(row)]


def making_issues(row: dict) -> list[tuple[str | None, str]]:
    amounts = row.get("making_amounts")
    if amounts is None:
        return []
    if not isinstance(amounts, dict):
        return [(None, "making_amounts is not an object")]
    own = set(listed_keys(row.get("production_process_keys")))
    out = []
    for made, amount in amounts.items():
        if made not in own:
            out.append((made, f"amount for {made}, which the bottle does not state"))
        if amount == {}:
            out.append((made, f"{made} empty amount"))
        out.extend((made, f"{made} {problem}") for problem in amount_problems(amount))
    return out


def grape_list_issues(keys, known) -> list[tuple[str, str]]:
    """Check the raw list before converting aliases or collapsing duplicates."""
    if keys is None:
        return []
    if not isinstance(keys, list) or len(keys) > MAX_KEYS or not all(isinstance(k, str) and k.strip() for k in keys):
        return [("invalid_grape", "grape_variety_keys 목록 형식 오류")]
    names = [grape_key(key) for key in keys]
    issues = []
    if known is not None:
        issues.extend(("unknown_grape", f"품종 사전 미연결 {key}") for key in sorted(set(names) - known))
    listed = set(names)
    for member in sorted(listed.intersection(grape_groups())):
        parent = grape_groups()[member]
        if parent in listed:
            issues.append(("overlapping_grape", f"품종 계열과 세부 품종 동시 기재 {parent} / {member}"))
    if len(names) != len(listed):
        issues.append(("duplicate_grape", "grape_variety_keys 중복 또는 별칭 겹침"))
    return issues


def grape_problems(row: dict, *, review: bool = False) -> list[str]:
    """Review can flag a possible omission without rejecting a partial disclosure on import."""
    return [detail for _, detail in grape_issues(row, review=review)]


def review_shares(value):
    """Preserve actual precision while comparing JSON 70 and 70.0 identically."""
    if isinstance(value, dict):
        return {k: review_shares(v) for k, v in value.items()}
    if isinstance(value, list):
        return [review_shares(v) for v in value]
    if type(value) is float and value.is_integer():
        return int(value)
    return value


def grape_issues(row: dict, *, review: bool = False) -> list[tuple[str, str]]:
    """Use the same checks for human reports and field-level review decisions."""
    shares = row.get("grape_shares")
    if review:
        shares = review_shares(shares)
    if shares is None:
        return []
    key = row.get("id")
    if not isinstance(shares, dict):
        return [("invalid_shares", f"{key}: grape_shares is not an object")]
    keys = row.get("grape_variety_keys")
    grapes = {grape_key(g) for g in keys if isinstance(g, str)} if isinstance(keys, list) else set()
    out = []
    seen = set()
    minimum = maximum = 0
    for grape, share in shares.items():
        if not isinstance(grape, str) or not grape.strip():
            out.append(("invalid_grape", f"{key}: invalid grape key {grape!r}"))
            continue
        canonical = grape_key(grape)
        if canonical not in grapes:
            out.append(("unlisted_grape", f"{key}: share for {grape}, which the bottle does not name"))
        if canonical in seen:
            out.append(("duplicate_share", f"{key}: multiple shares for {canonical}"))
            continue
        seen.add(canonical)
        bounds = share if isinstance(share, list) else [share, share]
        if problem := range_problem(bounds, 100):
            out.append(("invalid_share", f"{key}: {grape} {problem}"))
        else:
            minimum += bounds[0]
            maximum += bounds[1]
    # The upper ends of independent ranges need not add up to 100.
    if minimum > 100 + 1e-9:
        if review:
            qualifier = "최소 " if minimum != maximum or grapes - seen else ""
            out.append(("over_total", f"{key}: 품종 비율 합계 {qualifier}{round(minimum, 10)}% (100% 초과)"))
        else:
            out.append(("over_total", f"{key}: grape shares add up past 100"))
    elif math.isclose(minimum, 100, rel_tol=0, abs_tol=1e-9) and grapes - seen:
        out.append(("no_room", f"{key}: 100% leaves no share for {sorted(grapes - seen)}"))
    elif review and not out and seen and seen == grapes and maximum < 100 - 1e-9:
        qualifier = "최대 " if minimum != maximum else ""
        out.append(("incomplete_total",
                    f"{key}: 기재된 모든 품종의 비율 합계 {qualifier}{round(maximum, 10)}% (누락 여부 확인)"))
    return out


PRICE = {"suggested_price_won", "suggested_price_year", "suggested_price_estimated"}
TEMP = {"serving_temp_low_c", "serving_temp_high_c"}


def price_problem(row):
    price, year = row.get("suggested_price_won"), row.get("suggested_price_year")
    estimated = row.get("suggested_price_estimated", False)
    if (price is None) != (year is None):
        return "a price needs its year"
    if type(estimated) is not bool or (price is None and estimated):
        return "invalid price estimate flag"
    if price is not None and not (type(price) is int and 0 < price <= 2147483647
                                  and type(year) is int and 2000 <= year <= 2100):
        return "invalid price or year"


def temperature_problem(row):
    low, high = row.get("serving_temp_low_c"), row.get("serving_temp_high_c")
    if low is None and high is None:
        return None
    if not (type(low) in (int, float) and type(high) in (int, float) and -5 <= low <= high <= 30):
        return f"serving temperature {low}~{high}"


def problems(rows: list[dict]) -> list[str]:
    """What is wrong with the rows' making_amounts, grape_shares, serving temperature and price."""
    out = []
    wine = json.loads(project.path("wine").read_text(encoding="utf-8"))
    known = {g["key"] for g in wine["grapes"]} | set(grape_groups())
    for row in rows:
        key = row.get("id")
        out.extend(f"{key}: {problem}" for problem in making_problems(row))
        out.extend(f"{key}: {detail}" for _, detail in grape_list_issues(row.get("grape_variety_keys"), known))
        out.extend(grape_problems(row))
        for validate in (temperature_problem, price_problem):
            if issue := validate(row):
                out.append(f"{key}: {issue}")
    return out


def main(path: str) -> int:
    with open(path, encoding="utf-8") as source:
        found = problems(json.load(source))
    for line in found:
        print(line)
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
