"""Check temporary [case, codes, title, passage] packets before source review."""

import json
import re
import unicodedata

_SECTION_HEADING = re.compile(
    r"(?:the)?(?:nose|aromas?|bouquet|palate|finish|aftertaste|tastingnotes?|"
    r"winemaking|vinification|ageing|aging|숙성|양조|코향|입안|여운)"
    r"(?:(?:&|and|/)(?:aromas?|palate|taste|finish))?[:.]?"
)


def flat(text):
    return "".join(unicodedata.normalize("NFKC", text).lower().split())


def _unique_keys(pairs):
    obj = dict(pairs)
    if len(obj) != len(pairs):
        raise ValueError("Duplicate field")
    return obj


def read_answers(lines):
    """Report all broken lines together, without logging their contents."""
    answers, invalid = [], []
    for n, line in enumerate(lines, 1):
        try:
            answers.append(json.loads(line, object_pairs_hook=_unique_keys))
        except (ValueError, RecursionError):
            invalid.append(n)
    if invalid:
        raise ValueError(f"Invalid JSON or duplicate fields on lines {invalid}")
    return answers


def _index(rows, length):
    by_case = {}
    for row in rows:
        if (
            not isinstance(row, (list, tuple))
            or len(row) != length
            or type(row[0]) is not int
            or row[0] < 1
            or row[0] in by_case
        ):
            raise ValueError("Malformed or duplicate reading case")
        by_case[row[0]] = row
    return by_case


def _issues(code, pairs, passage):
    if not isinstance(pairs, list):
        return {"format"}
    issues = set()
    for pair in pairs:
        if not (
            isinstance(pair, list)
            and len(pair) == 2
            and all(isinstance(s, str) and flat(s) for s in pair)
        ):
            issues.add("format")
            continue
        span = flat(pair[0])
        if _SECTION_HEADING.fullmatch(span):
            issues.add("heading_only")
        if not 2 <= len(span) <= (90 if code == "M" else 25):
            issues.add("span_length")
        if span not in passage:
            issues.add("absent")
    return issues


def check_readings(packets, answers):
    """Report every field error without exposing the passage or a previous answer."""
    tasks, replies = _index(packets, 4), _index(answers, 2)
    if replies.keys() - tasks.keys():
        raise ValueError("Unassigned reading case")
    errors = {}
    for n, (_, codes, title, passage) in tasks.items():
        if (
            not isinstance(codes, str)
            or not codes
            or set(codes) - set("APFM")
            or len(set(codes)) != len(codes)
            or not isinstance(passage, str)
            or not flat(passage)
            or not isinstance(title, str)
            or not title.strip()
        ):
            raise ValueError(f"Invalid reading packet {n}")
        values = replies[n][1] if n in replies else {}
        if not isinstance(values, dict):
            raise TypeError(f"Invalid answer map {n}")
        body = flat(passage)
        for code in codes:
            issues = (
                _issues(code, values[code], body) if code in values else {"missing"}
            )
            if issues:
                errors[n, code] = sorted(issues)
        for code in values.keys() - set(codes):
            errors[n, code] = ["extra"]
    return errors


def retry_packets(packets, errors):
    """Return only failed requested fields. Extra answers need no new reading."""
    return [
        [n, ask, title, passage]
        for n, codes, title, passage in packets
        if (ask := "".join(c for c in codes if (n, c) in errors))
    ]


def repair_readings(packets, answers, repairs):
    """Reassemble in request order. Reject incomplete or wider repairs and keep valid answers."""
    packets, answers, repairs = list(packets), list(answers), list(repairs)
    errors = check_readings(packets, answers)
    pending = retry_packets(packets, errors)
    if check_readings(pending, repairs):
        raise ValueError("Incomplete or invalid reading repairs")
    fixed, prior = dict(repairs), dict(answers)
    return [
        [n, {c: fixed[n][c] if (n, c) in errors else prior[n][c] for c in codes}]
        for n, codes, _, _ in packets
    ]
