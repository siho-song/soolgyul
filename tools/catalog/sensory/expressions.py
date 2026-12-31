"""The section says when the observation was made, not what it describes."""

import re
from functools import cache, lru_cache

from tools.catalog.dictionary import project
from tools.catalog.field_rules import check
from tools.catalog.normalization.labels import text


def section(value):
    if not isinstance(value, str):
        return None
    field = value if value.endswith("_tags") else value + "_tags"
    return field if field in check.TAG_FIELDS else None


def attributable(row, uid):
    return (
        isinstance(row, dict)
        and not row.get("inferred")
        and not row.get("withdrawn")
        and row.get("comparison") is not True
        and row.get("comparison_only") is not True
        and not row.get("identity_review")
        and row.get("status") not in ("inferred", "withdrawn", "rejected")
        and (not uid or all(row.get(k, uid) == uid for k in ("id", "alcohol_item_id", "item_id")))
    )


def direct_observation(row, uid, *, parent=None, year=None):
    """The enclosing product cannot validate a different vintage or an estimate."""
    return (
        attributable(row, uid)
        and all(row.get(k, year) == year for k in ("year", "vintage_year"))
        and all(row.get(k, parent) == parent for k in ("parent", "parent_id"))
        and not any(row.get(k) for k in ("risks", "reason_key", "next_evidence"))
        and row.get("result", "confirmed") == "confirmed"
        and row.get("estimated", False) is False
        and all(row.get(k) is None for k in ("release", "market", "ml", "scale", "unit"))
        and type(row.get("grade", 1)) is int and row.get("grade", 1) == 1
    )


# Match a complete statement only. Never pull a positive signal out of a negation,
# a comparison, or a composite note. The wording, not a score, carries the qualifier.
_STRENGTH = r"(?:강한|약한|높은|낮은|풍부한|적당한|은은한|뚜렷한|섬세한|부드러운|강렬한|가벼운|묵직한|무거운|농후한|약간의|균형 잡힌)"
_AXES = {
    "finish_length": (
        r"(?:(?:긴|짧은|길고 긴|길게 이어지는|오래 (?:가는|지속되는|남는)) *(?:여운|피니시|피니쉬|마무리)"
        r"|(?:여운|피니시|피니쉬)(?:이|가)? *(?:길다|짧다|김|짧음|오래 남는다)"
        r"|(?:긴|짧은) 지속성|(?:long|short|lingering|long[- ]lasting) finish)"
    ),
    "body": rf"(?:{_STRENGTH} *바디감?|(?:풀|미디엄|라이트) *바디|(?:light|medium|full)[- ]bod(?:y|ied))",
    "aroma_intensity": rf"(?:{_STRENGTH} *(?:향|향기|아로마)|(?:intense|strong|faint) aromas?)",
    "acidity": rf"(?:{_STRENGTH} *(?:산미|산도)|(?:high|low|bright) acidity)",
    "sweetness": rf"{_STRENGTH} *(?:단맛|당도)",
    "carbonation": rf"{_STRENGTH} *탄산감?",
    "astringency": rf"{_STRENGTH} *떫은맛",
    "umami": rf"{_STRENGTH} *감칠맛",
    "peat": rf"{_STRENGTH} *피트감?",
    "spice": rf"{_STRENGTH} *(?:매운맛|스파이시함)",
}
_TANNIN = rf"(?:(?:{_STRENGTH}|벨벳 같은|실키한|매끄러운|거친|단단한|유연한|둥근|잘 익은) *(?:타닌|탄닌)감?|(?:soft|silky|firm|smooth|fine|velvety) tannins?)"
_GENERIC = r"(?:(?:향|향기|아로마|풍미|맛)(?:이|가)? *(?:느껴진다|느껴짐|있다|있음|난다|남)?|여운을 남긴다|(?:여운을 남기는|마무리되는) 와인이다|aromas?|flavou?rs?)"
_OVERALL = r"(?:우아함|조화로움|균형|복합적임|생동감|밸런스가 좋다|균형이 좋다|elegance|well[- ]balanced)"


_SUBJECTS = {
    "산미": "acidity", "산도": "acidity", "단맛": "sweetness", "바디": "body", "바디감": "body",
    "향 강도": "aroma_intensity", "여운 길이": "finish_length", "떫은맛": "astringency",
    "피트감": "peat", "감칠맛": "umami",
}


@lru_cache(maxsize=16384)
def note(word):
    """A subject is a review aid. It cannot authorize a tag, synonym or numeric level."""
    form = text(word).casefold().rstrip(".。")
    if re.fullmatch(_GENERIC, form):
        return "unspecified", None
    if form in _SUBJECTS:
        return "axis", _SUBJECTS[form]
    if form in ("타닌", "탄닌", "타닌감", "탄닌감") or re.fullmatch(_TANNIN, form):
        return "texture", "tannin"
    if re.fullmatch(_OVERALL, form):
        return "overall_character", None
    for axis, pattern in _AXES.items():
        if re.fullmatch(pattern, form):
            return "axis", axis
    return None


@cache
def roles():
    return {
        term["key"]: "overall_character" if family == "overall_character" else kind
        for term, kind, family, _ in project.senses(project.load())
    }


def impression_only(field, key):
    """An overall impression in the nose section does not identify an aroma."""
    return field == "aroma_tags" and roles().get(key) in ("overall_character", "texture", "finish_character")


def meaning(word, key=None):
    if cue := note(word):
        role, subject = cue
        return dict(role=role, subject=subject) if subject else dict(role=role)
    return dict(role=roles().get(key, "unresolved"))
