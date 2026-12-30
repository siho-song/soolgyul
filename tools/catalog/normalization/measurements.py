"""Lossless unit conversions for single, explicitly named catalog fields."""

import math
import re
import unicodedata
from decimal import Decimal

from tools.catalog.dictionary.item_facts import TEMP, range_problem
from tools.catalog.normalization import labels
from tools.catalog.sensory.level_source_grades import LEVELS

UNIT = {
    "rice_polishing_percent": ("%",),
    "grape_shares": ("%",),
    "age_statement_years": ("years", "year", "년"),
    "vintage_year": ("year", "년"),
    "months": ("months", "month", "개월"),
    **{key: ("°c", "c") for key in TEMP},
    **{key: ("score",) for key in LEVELS},
}
NUMBER = r"\d+(?:[.,]\d+)?"
PERCENT = re.compile(rf"(.+?)\s*(?:\(\s*({NUMBER})\s*%\s*\)|\s+({NUMBER})\s*%)")


PREFIX_PERCENT = re.compile(rf"({NUMBER})\s*%\s+(.+)")


def grape_part(word):
    raw = labels.text(word).replace("％", "%")
    if match := PERCENT.fullmatch(raw):
        name, rate = match[1], match[2] or match[3]
    elif match := PREFIX_PERCENT.fullmatch(raw):
        name, rate = match[2], match[1]
    elif "%" not in raw:
        return raw, None
    else:
        raise ValueError("ambiguous grape percentage")
    if "%" in name:
        raise ValueError("conflicting grape percentages")
    return name, number(rate)


def number(text):
    exact = Decimal(text.replace(",", "."))
    value = float(exact)
    if not math.isfinite(value) or Decimal(str(value)) != exact:
        raise ValueError("numeric precision would change")
    return int(value) if value.is_integer() else value


def measure(key, value, unit=None):
    if unit is not None:
        unit = unicodedata.normalize("NFKC", labels.text(unit)).casefold()
        if unit not in UNIT.get(key, ()):
            raise ValueError(f"unsupported unit for {key}")
    if key not in UNIT or key == "grape_shares":
        return value
    if isinstance(value, str):
        word = unicodedata.normalize("NFC", value).strip().replace("％", "%").replace("℃", "°C")
        sign = r"-?" if key in TEMP else ""
        match = re.fullmatch(rf"({sign}{NUMBER})\s*(.*)", word)
        if not match or match[2] and (key in LEVELS or match[2].casefold() not in UNIT[key]):
            raise ValueError(f"unclear evidence units for {key}")
        value = number(match[1])
    if type(value) not in (int, float) or not math.isfinite(value):
        raise ValueError(f"expected a finite number for {key}")
    if key in {"vintage_year", "age_statement_years", *LEVELS}:
        if int(value) != value:
            raise ValueError(f"cannot round {key}")
        value = int(value)
    return value


def percentage(value, unit=None):
    if unit not in (None, "%", "％"):
        raise ValueError("unsupported percentage unit")
    if isinstance(value, str):
        word = value.strip().replace("％", "%")
        mark = r"%?" if unit else "%"
        match = re.fullmatch(rf"({NUMBER})(?:\s*%?\s*[~～–—-]\s*({NUMBER}))?\s*{mark}", word)
        if not match:
            raise ValueError("ambiguous grape percentage")
        value = number(match[1]) if not match[2] else [number(match[1]), number(match[2])]
    if range_problem(value if isinstance(value, list) else [value, value], 100):
        raise ValueError("invalid percentage")
    return value


def amounts(value, category, resolve=None):
    """Durations belong to a named process, never to a bottle's age statement."""
    if not isinstance(value, dict) or not value:
        raise ValueError("expected a process and its measurements")
    result = {}
    for label, data in value.items():
        if resolve:
            label = resolve("production_process_keys", label)
        key = labels.term("production_process_keys", label, category)
        if key in result or not isinstance(data, dict) or not data:
            raise ValueError("duplicate process or missing measurements")
        updated = dict(data)
        for field in data.keys() & {"months", "share"}:
            raw = data[field]
            if field == "months":
                val = [measure(field, v) for v in raw] if isinstance(raw, list) else measure(field, raw)
            else:
                val = percentage(raw)
            updated[field] = val if isinstance(val, list) else [val, val]
        result[key] = updated
    return result
