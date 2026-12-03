"""Checks the measured facts of a bottle row against the dictionary before they are written.

making_amounts must name the bottle's own making keys and grape_shares its own
grapes; amounts are [low, high] ranges. `python3 -m
tools.catalog.dictionary.item_facts rows.json` prints each problem and exits
non-zero when there is one.
"""

import json
import sys


def range_problem(value, top: float | None) -> str | None:
    """What is wrong with a [low, high] range, or None."""
    if not (isinstance(value, list) and len(value) == 2
            and all(isinstance(v, (int, float)) and not isinstance(v, bool) for v in value)):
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


def problems(rows: list[dict]) -> list[str]:
    """What is wrong with the rows' making_amounts, grape_shares, serving temperature and price."""
    out = []
    for row in rows:
        key = row.get("id")
        own = set(row.get("production_process_keys") or [])
        for made, amount in (row.get("making_amounts") or {}).items():
            if made not in own:
                out.append(f"{key}: amount for {made}, which the bottle does not state")
            out += [f"{key}: {made} {p}" for p in amount_problems(amount)]
        grapes = set(row.get("grape_variety_keys") or [])
        shares = row.get("grape_shares") or {}
        for grape, share in shares.items():
            if grape not in grapes:
                out.append(f"{key}: share for {grape}, which the bottle does not name")
            if p := range_problem(share, 100):
                out.append(f"{key}: {grape} {p}")
        if shares and sum(s[0] for s in shares.values() if isinstance(s, list) and s) > 100:
            out.append(f"{key}: grape shares add up past 100")
        low, high = row.get("serving_temp_low_c"), row.get("serving_temp_high_c")
        if (low is None) != (high is None) or (low is not None and not -5 <= low <= high <= 30):
            out.append(f"{key}: serving temperature {low}~{high}")
        if (row.get("suggested_price_won") is None) != (row.get("suggested_price_year") is None):
            out.append(f"{key}: a price needs its year")
    return out


def main(path: str) -> int:
    found = problems(json.load(open(path, encoding="utf-8")))
    for line in found:
        print(line)
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
