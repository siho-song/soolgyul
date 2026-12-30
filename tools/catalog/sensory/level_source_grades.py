"""Origin of a level value (docs/specs/SENSORY_LEVEL_SOURCE_GRADES.md).

Only readings about this bottle populate its sensory fields. Older inputs
can also contain readings copied from the kind (grade 4). Keep those for
the detail screen and as collection targets, never as training labels.

Usage:
  python3 -m tools.catalog.sensory.level_source_grades            # distribution + unknown names
"""

from __future__ import annotations

import json
import sys
from collections import Counter
from pathlib import Path


from tools.catalog.evidence_store import project_root

ROOT = Path(__file__).resolve().parents[3]
DB = project_root() / "manual-import/fill-work/rows.sqlite3"

LEVELS = (
    "sweetness", "acidity", "bitterness", "astringency", "body", "carbonation",
    "aroma_intensity", "finish_length", "finish_character",
)
BOTTLE, KIND = 1, 4
BOTTLE_GRADES = (BOTTLE, 2, 3)
DISPLAY = "display_level_estimates"


def valid_level(value) -> bool:
    return type(value) is int and 1 <= value <= 5


def stored_grade(value) -> int | None:
    """Read only a stored number. Source names belong to collection, never a stored profile."""
    if type(value) is not int:
        return None
    if value == KIND:
        return KIND
    return BOTTLE if value in BOTTLE_GRADES else None


def separate_estimates(row: dict, *, strict=False) -> dict:
    """Project a legacy profile without mutating the input. Invalid pairs stay auditable."""
    sources = row.get("level_sources")
    if not isinstance(sources, dict):
        return row
    copied = {k: row.get(k) for k, grade in sources.items() if stored_grade(grade) == KIND}
    if not copied:
        return row
    display = row.get(DISPLAY, {})
    if (not isinstance(display, dict) or any(
        k not in LEVELS or not valid_level(value) or (k in display and display[k] != value)
        for k, value in copied.items()
    )):
        if strict:
            raise ValueError("invalid or conflicting legacy level estimate")
        # An invalid pair must not prevent separation of other valid axes.
        if not isinstance(display, dict):
            display = {}
        copied = {k: v for k, v in copied.items() if k in LEVELS and valid_level(v)}
    return row | dict.fromkeys(copied) | {
        "level_sources": {k: v for k, v in sources.items() if k not in copied},
        DISPLAY: display | copied,
    }


def display_estimates(row: dict) -> dict:
    """Only outstanding, valid estimates qualify as replacement targets."""
    profile = separate_estimates(row)
    display = profile.get(DISPLAY)
    sources = profile.get("level_sources") or {}
    if not isinstance(display, dict) or not isinstance(sources, dict):
        return {}
    return {k: display[k] for k in LEVELS
            if valid_level(display.get(k)) and profile.get(k) is None and k not in sources}


# Source names of values that are not this bottle's own.
KIND_NAMES = {
    "table", "style_median", "category_median", "same_line", "fill", "abv", "style", "catalog",
    "thesool_ai", "fashionstore-rule", "1887", "3000",
}


def grade_of(source: str | int) -> int | None:
    """Use numeric grades for readings. A known historical estimate stays identifiable."""
    if not isinstance(source, str):
        return stored_grade(source)
    if not source.strip():
        return None
    key = source.split(":", 1)[0].strip().lower()
    # A source name alone cannot certify a bottle reading.
    return KIND if key in KIND_NAMES else None


def grade_sources(level_sources: dict[str, str | int]) -> dict[str, int]:
    """Only a bottle reading can accompany a new value. Drop ungraded axes with it."""
    out = {}
    for axis, source in level_sources.items():
        grade = grade_of(source)
        if grade == BOTTLE and axis in LEVELS:
            out[axis] = grade
    return out


def report() -> dict:
    from tools.catalog.local_rows import load_rows
    grades: Counter = Counter()
    dropped: Counter = Counter()
    for row in load_rows(DB):
        grades[KIND] += len(display_estimates(row))
        for axis, source in (row.get("level_sources") or {}).items():
            grade = grade_of(source)
            if grade is None:
                dropped[source] += 1
            else:
                grades[grade] += 1
    return {
        "grades": dict(sorted(grades.items())),
        "dropped": dict(dropped),
    }


def main() -> int:
    print(json.dumps(report(), ensure_ascii=False, indent=1))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
