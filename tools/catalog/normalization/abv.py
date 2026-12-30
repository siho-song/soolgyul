"""Compare stated strengths without rounding, inferring midpoints or closing open ends."""

from __future__ import annotations

import re
from dataclasses import dataclass
from decimal import Decimal

# Catalog review threshold (N1). Storage permits physical values up to 100.
ABV_MAX = 80
ABV_FIELDS = ("abv_percent", "abv_min_percent", "abv_max_percent")
_NUMBER = r"(\d{1,3}(?:[.,]\d+)?)"
_STATEMENT = re.compile(rf"{_NUMBER}\s*(?:%?\s*[~～–—-]\s*{_NUMBER}\s*)?%")


def parse_abv(text: str) -> dict | None:
    """Parse an entire percentage field. Leave prose, releases and ambiguous units for review."""
    if not isinstance(text, str):
        return None
    text = text.strip().replace("％", "%")
    text = re.sub(r"(?<=%)\s*(?:vol\.?|abv)$", "", text, flags=re.I)
    match = _STATEMENT.fullmatch(text)
    if not match:
        return None
    low = float(match[1].replace(",", "."))
    if Decimal(str(low)) != Decimal(match[1].replace(",", ".")):
        return None
    if match[2] is None:
        if low > 100:
            return None
        return {"abv_percent": low, "abv_min_percent": None, "abv_max_percent": None}
    high = float(match[2].replace(",", "."))
    if Decimal(str(high)) != Decimal(match[2].replace(",", ".")) or not low < high <= 100:
        return None
    return {"abv_percent": None, "abv_min_percent": low, "abv_max_percent": high}


def bounds(item: dict) -> tuple[float, float] | None:
    """Return the stated limits for comparison, including legacy numeric point strings."""
    point, low, high = (item.get(k) for k in ABV_FIELDS)
    if point is not None:
        if low is not None or high is not None or isinstance(point, bool):
            return None
        try:
            value = float(point)
        except (TypeError, ValueError, OverflowError):
            return None
        return (value, value) if 0 <= value <= 100 else None
    if type(low) in (int, float) and type(high) in (int, float) and 0 <= low < high <= 100:
        return low, high
    return None


@dataclass(frozen=True)
class AlcoholStrength:
    low: float
    high: float
    upper_exclusive: bool = False

    def __post_init__(self):
        if (
            type(self.low) not in (int, float)
            or type(self.high) not in (int, float)
            or not 0 <= self.low <= self.high <= 100
        ):
            raise ValueError("Invalid ABV bounds")
        if type(self.upper_exclusive) is not bool or (self.upper_exclusive and self.low == self.high):
            raise ValueError("Invalid exclusive ABV bound")

    @classmethod
    def from_fields(cls, row):
        limits = bounds(row)
        if limits is None:
            raise ValueError("Invalid ABV fields")
        return cls(*limits, row.get("upper_exclusive", False))

    def contains(self, point):
        return self.low <= point <= self.high and not (self.upper_exclusive and point == self.high)

    def signature(self):
        # Preserve existing review fingerprints for closed ranges.
        return (self.low, self.high, True) if self.upper_exclusive else (self.low, self.high)


def separated(spans):
    """The largest lower bound must belong to every interval for a common value to exist."""
    if not spans:
        return False
    lower = max(span.low for span in spans)
    return any(not span.contains(lower) for span in spans)


def listing_strength_key(row):
    values = [row.get(k) for k in (*ABV_FIELDS, "abv_text")]
    if row.get("upper_exclusive", False) is not False:
        return [*values, row["upper_exclusive"]]
    return values if any(v is not None for v in values) else []


def strength_snapshot(item: dict):
    return (*(item.get(k) for k in ABV_FIELDS), item.get("abv_needs_review", False))


def stated_strength(row):
    """Accept a legacy listing or structured fields. Absence and invalid data differ."""
    limits = []
    if any(row.get(k) is not None for k in ABV_FIELDS):
        limits.append(bounds(row))
    if (raw := row.get("abv")) is not None:
        if isinstance(raw, str) and "%" in raw:
            limits.append(bounds(parse_abv(raw) or {}))
        else:
            limits.append(bounds({"abv_percent": raw}))
    if row.get("abv_text"):
        limits.append(bounds(parse_abv(row["abv_text"]) or {}))
    if not limits:
        if row.get("upper_exclusive", False) is not False:
            raise ValueError("Exclusive ABV bound without a range")
        return None
    if None in limits or len(set(limits)) != 1 or limits[0][1] > ABV_MAX:
        raise ValueError("Unclear or conflicting ABV fields")
    return AlcoholStrength(*limits[0], row.get("upper_exclusive", False))


def strength_conflict(*rows):
    """Overlap is compatible, never independent identity evidence."""
    try:
        ranges = [value for row in rows if (value := stated_strength(row)) is not None]
    except ValueError:
        return True
    return separated(ranges)
