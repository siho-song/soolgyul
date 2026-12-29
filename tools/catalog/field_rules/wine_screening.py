"""Prioritize wine evidence. These signals cannot establish a product fact."""
from __future__ import annotations

import math
import re
from collections import defaultdict

from tools.catalog.normalization.abv import bounds, parse_abv


BLEND = re.compile(r"(?:보르도 )?블렌드(?: 레드| 화이트)?\s*\([^)]*Blend[^)]*\)", re.I)
COLOURS = {"[레드]": "red_wine", "[화이트]": "white_wine", "[로제]": "rose_wine"}
VESSEL = re.compile(
    r"오크|참나무|배럴|바리[끄크케]|푸드르|토노|보티|캐스크|나무통|목통|우드\s*숙성|"
    r"\b(?:oak|unoaked|wooden|barrels?|barriques?|casks?|foudres?|tonneaux?|botti|chêne|rovere|roble)\b",
    re.I | re.ASCII)
BUBBLES = re.compile(
    r"(?:(?:2|이)\s*차|두\s*번째)\s*발효|병\s*(?:내|에서|안에서)?\s*발효|샤르[마망]|샤마트|"
    r"탄산\s*(?:주입|첨가)|앙세스트랄|전통\s*방식|charmat|traditional method|"
    r"secondary fermentation|bottle fermented|méthode|pét.nat", re.I)


def product_level(item):
    return (item["category"] == "wine" and item["publish_status"] == "published"
            and item["vintage_year"] is None and item["wine_item_id"] is None)


def refine_leads(item, leads, details):
    """Keep weak clues for the next shared lookup. Never remove a core requirement."""
    if not details or not product_level(item):
        return set()
    grapes = [(d.get("주요품종") or "").strip() for d in details]
    if all(not g or BLEND.fullmatch(g) for g in grapes):
        leads.discard("grape_variety_keys")
    descriptions = [d.get(k) or "" for d in details for k in ("숙성", "양조")]
    # Even an existing method can be contradicted by the linked document.
    style = item["style_key"]
    colour_conflict = style in COLOURS.values() and any(
        (d.get("title") or "").startswith(prefix) and style != colour
        for d in details for prefix, colour in COLOURS.items())
    vessel = any(VESSEL.search(text) for text in descriptions)
    bubbles = style == "sparkling_wine" and any(BUBBLES.search(text) for text in descriptions)
    if not (vessel or bubbles or colour_conflict):
        leads.discard("process")

    signals = set()
    current = bounds(item)
    statements = set()
    for d in details:
        parsed = parse_abv(d.get("알코올"))
        if parsed:
            statements.add(bounds(parsed))
    for low, high in statements:
        if current and (current[1] < low or high < current[0]):
            signals.add("outside_range" if low < high else "different_number")
    if not any(low == high for low, high in statements):
        leads.discard("abv_percent")
    # Matching the middle is only a review clue. Never turn this into a write.
    if current and current[0] == current[1] and len(statements) == 1:
        low, high = next(iter(statements))
        if low < high and math.isclose(low + high, 2 * current[0], rel_tol=0, abs_tol=1e-9):
            signals.add("midpoint_candidate")
    return signals


def strength_signals(item, record):
    """Compare the value at import with the scope of each linked observation."""
    current = item["abv_percent"]
    if (not product_level(item) or record["id"] != item["id"] or current is None
            or record["abv_percent"] != current):
        raise ValueError(f"Stale wine strength input: {item['id']}")
    signals = set()
    if record.get("prior_review"):
        # A discrepancy found while reviewing another field is still unresolved.
        signals.add("prior_difference")
        if "observations" not in record:
            return signals
    by_year = defaultdict(set)
    for observation in record["observations"]:
        year, value = observation["vintage_year"], observation["abv_percent"]
        if ((year is not None and (type(year) is not int or not 1000 <= year <= 9999))
                or type(value) not in (int, float) or not 0 <= value <= 100):
            raise ValueError(f"Invalid wine observation: {item['id']}")
        by_year[year].add(value)
    values = set().union(*by_year.values())
    if current not in values:
        raise ValueError(f"Unlinked wine strength: {item['id']}")
    if record.get("year_changed"):
        signals.add("release_year_changed")
    if current not in by_year.get(None, set()):
        signals.add("vintage_only_value")
    if len(values) > 1:
        signals.add("multiple_values")
        if any(y is not None and len(v) > 1 for y, v in by_year.items()):
            signals.add("same_year_difference")
        if len(by_year.get(None, set())) > 1:
            signals.add("unscoped_difference")
    return signals
