"""Conservative checks for producer tables, after splitting by wine and vintage."""

import re
from decimal import Decimal

from tools.catalog.discovery import key


def index_vintages(records):
    """Index (label, year, detail label, detail year, data) within one producer.

    Use the producer's own titles. Resolve catalog aliases before joining. Reject
    the entire ambiguous key, including a previously seen valid entry.
    """
    indexed, blocked = {}, set()
    for name, year, title, vintage, data in records:
        label = key(name)
        ident = (label, str(year))
        if (
            not label
            or not re.fullmatch(r"(?:19|20)\d\d", str(year))
            or label != key(title)
            or str(year) != str(vintage)
            or ident in indexed
        ):
            blocked.add(ident)
        else:
            indexed[ident] = data
    return {k: v for k, v in indexed.items() if k not in blocked}, blocked


# Only read a labelled analysis or a labelled barrel allocation. A number
# elsewhere may be a grape share, a temperature or the age of another wine.
_NUMBER = r"(\d{1,3}(?:[.,] *\d{1,3})?)"
_ABV = re.compile(
    rf"(?im)(?:^(?:alcohol|alc\.?|abv)\s*:?\s*|^analysis\n|\b(?:alcohol|alc\.) *: *)"
    rf"{_NUMBER} *(?:%(?: *vol\.?)?|°) *$"
)
_NEW = re.compile(
    rf"(?im)^new barrels\s*:?\s*{_NUMBER} *% *$"
    rf"|(?<![\w.,+~–-]){_NUMBER} *% +(?:(?:in|from) +)?new (?:oak|barrels|wood)\b"
)


def wine_figures(analysis, ageing):
    """Pass only a verified single release's analysis and ageing cells."""
    result = {}
    for name, pattern, cell in (("abv", _ABV, analysis), ("new_pct", _NEW, ageing)):
        hits = list(pattern.finditer(cell))
        if len(hits) != 1:
            continue
        match = hits[0]
        prefix = cell[: match.start()].rsplit("\n", 1)[-1]
        suffix = cell[match.end() :].split("\n", 1)[0]
        if re.search(
            r"(?i)\b(?:estimate[ds]?|potential|target|expected|projected|provisional|"
            r"approximately|approx|about|around|planned|up to|at least|minimum|maximum)\b",
            prefix + " " + suffix,
        ):
            continue
        if name == "new_pct" and re.search(
            r"(?i)(?:\d|\bto|[~<>+–-])\s*%?\s*$", prefix
        ):
            continue
        number = next(v for v in match.groups() if v)
        value = Decimal(number.replace(" ", "").replace(",", "."))
        if 0 < value <= 100:
            result[name] = float(value)
    return result


def share_conflicts(left, right):
    """Compare overlapping named grapes only. Missing shares stay unknown."""

    def percent(value):
        number = Decimal(str(value).strip().removesuffix("%").replace(",", "."))
        if not 0 <= number <= 100:
            raise ValueError("Invalid grape percentage")
        return number

    return sorted(
        grape
        for grape in left.keys() & right.keys()
        if percent(left[grape]) != percent(right[grape])
    )


def has_malolactic_step(vinification):
    """Require an affirmative step, not an intention or a style description."""
    text = " ".join(vinification.lower().split())
    if re.search(
        r"\b(?:no|not|without|partial(?:ly)?|avoid\w*|prevent\w*|intend\w*|intention|planned|might|would|could|will|non|senza|parzial\w*)\b[^.!?]{0,95}\b(?:malolactic|malolattica)\b",
        text,
    ):
        return False
    return bool(
        re.search(
            r"\b(?:underwent|undergone|after|following|completed|went through|put through|followed by|completion of) (?:a |the |its |their )?(?:(?:full|complete|completely natural) )?malolactic fermentation\b"
            r"|\bmalolactic fermentation (?:in (?:small )?oak barrels )?(?:was completed|took place|occurred|began|started)\b"
            r"|\bfermentazione malolattica,? (?:che è )?(?:decorsa|avvenuta)\b",
            text,
        )
    )
