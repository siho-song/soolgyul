"""Checks producer house-style rows (producer_styles) against the dictionary.

The rows live in the database, so nothing there checks that an aroma or an
axis they name is one the dictionary has. Run this on rows before they are
written: `python3 -m tools.catalog.dictionary.producer_styles rows.json`
prints each problem and exits non-zero when there is one. A file of
producer_making rows (with process_key) gets the making check instead.
"""

import collections
import json
import re
import sys

from tools.catalog.dictionary import project

AROMA_ORIGINS = {"material", "ripeness", "cask", "ageing", "yeast", "process", "added", "nuruk",
                 "surroundings", "soil", "unsaid"}
LEVELS = {"low", "mid", "high", "none", "varies", None, 1, 2, 3, 4, 5}


def problems(rows: list[dict], tree: dict, sheet: dict) -> list[str]:
    """What is wrong with the rows: an unknown drink, axis, level or aroma, or one maker under two keys."""
    aromas = {w["key"] for w, t, *_ in project.senses(tree) if t == "aroma"}
    aromas |= {f["key"] for f in tree["senses"]["families"]}
    out = []
    names = collections.defaultdict(list)
    for row in rows:
        key, drink, style = row["producer_key"], row["category_key"], row.get("style", {})
        if drink not in project.DRINKS:
            out.append(f"{key}: drink {drink}")
            continue
        if not str(row.get("name_ko") or "").strip():
            out.append(f"{key}: no Korean name")
        names[drink].append((re.sub(r"\s+", "", row.get("name_ko") or ""), key))
        axes = project.drink_axes(sheet, drink)
        for axis, level in style.get("taste", {}).items():
            if axis not in axes:
                out.append(f"{key}: axis {axis} is not asked of {drink}")
            if level not in LEVELS:
                out.append(f"{key}: level {level!r} on {axis}")
        for origin, held in style.get("aromas", {}).items():
            if origin not in AROMA_ORIGINS:
                out.append(f"{key}: aroma origin {origin}")
            for aroma in set(held) - aromas:
                out.append(f"{key}: aroma {aroma}")
    for drink, pairs in names.items():
        seen = collections.defaultdict(set)
        for name, key in pairs:
            seen[name].add(key)
        out += [f"{drink}: one name {n} under {sorted(k)}" for n, k in seen.items() if len(k) > 1]
    return out


def making_problems(rows: list[dict], tree: dict) -> list[str]:
    """What is wrong with producer_making rows: a making key or a kind the
    drink's file does not have, or no page that says it."""
    out = []
    for row in rows:
        key, drink, made = row["producer_key"], row["category_key"], row["process_key"]
        if drink not in project.DRINKS:
            out.append(f"{key}: drink {drink}")
            continue
        known = {item["key"] for part in ("ingredients", "processes", "maturations")
                 for item, _ in project.name_tags(tree, part, drink)}
        if made not in known:
            out.append(f"{key}: making {made} is not of {drink}")
        kind = row.get("style_key")
        if kind is not None and kind not in {k["key"] for k in tree["drinks"][drink]["kinds"]}:
            out.append(f"{key}: kind {kind} is not of {drink}")
        if not str(row.get("source_url") or "").startswith(("http://", "https://")):
            out.append(f"{key}: {made} has no page")
    return out


def main(path: str) -> int:
    rows = json.load(open(path, encoding="utf-8"))
    tree = project.load()
    found = (making_problems(rows, tree) if rows and "process_key" in rows[0]
             else problems(rows, tree, project.gauges()))
    for line in found:
        print(line)
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
