"""Compare import labels already matched in the discovery job. Never import a strength."""

import json
import re
import unicodedata
from collections import defaultdict
from decimal import Decimal
from pathlib import Path

from tools.catalog.field_rules.research_history import records
from tools.catalog.normalization.abv import ABV_MAX, bounds

YEAR = re.compile(r"(?<![a-z0-9.])(?:(?:19|20)?\d{2})(?![a-z0-9.]|\s*(?:%|ml|cl|리터))", re.IGNORECASE)
STRENGTH = re.compile(r"알코올|알콜|도수|\babv\b|\balcohol\b", re.IGNORECASE)
PERCENT = re.compile(r"(?<![\d.,+-])(\d+(?:[.,]\d+)?)\s*%")
LIMIT = re.compile(
    r"\d\s*%?\s*(?:[~～–—−/-]|to\b)\s*\d|[<>±]|이상|이하|미만|초과|원료|정미|품종|당도|제품명|원재료",
    re.IGNORECASE,
)
VOLUME = re.compile(r"\b\d+(?:[.,]\d+)?\s*(?:ml|cl|l|리터)\b", re.IGNORECASE)
FILING_TYPES = {"wine": "과실주", "sake": "청주", "whisky": "위스키"}
BOTTLE_SIZE = re.compile(
    r"(?<![\d.+-])(?<!\d[.,])(\d{1,5}(?:[.,]\d{1,3})?)\s*(ml|cl|l|리터)\b", re.IGNORECASE
)


def _name(s):
    # Preserve decimal points inside numbers and all edition words.
    text = unicodedata.normalize("NFKD", s or "").casefold()
    text = "".join(c for c in text if not unicodedata.combining(c))
    return re.sub(r"(?<!\d)\.|\.(?!\d)|[\s-]+", "", text)


def _body_strength(text):
    """A number in a filing title, an ingredient percentage or a range is not a label point."""
    if not isinstance(text, str):
        return None
    values = set()
    for line in unicodedata.normalize("NFKC", text).splitlines():
        if not STRENGTH.search(line):
            continue
        line = VOLUME.sub("", line).replace(">>>", " ")
        if LIMIT.search(line):
            return None
        # Some Korean labels use a dash after the phrase directing readers to the bottle.
        line = re.sub(r"표기\s*-\s*(?=\d)", "표기 ", line)
        if re.search(r"[+−-]\s*\d+(?:[.,]\d+)?\s*%", line):
            return None
        values.update(float(v.replace(",", ".")) for v in PERCENT.findall(line))
    return values.pop() if len(values) == 1 else None


def _body_ml(text):
    """Retain only an explicit, unambiguous volume from the bottle information."""
    if not isinstance(text, str):
        return None
    volumes = set()
    for line in unicodedata.normalize("NFKC", text).splitlines():
        if not (STRENGTH.search(line) or "용량" in line or "내용량" in line):
            continue
        if re.search(r"\d\s*[/~–-]\s*[\d.,]+\s*(?:ml|cl|l|리터)\b", line, re.IGNORECASE):
            return None
        for raw, unit in BOTTLE_SIZE.findall(line):
            value = (
                Decimal(raw.replace(",", ".")) * {"ml": 1, "cl": 10, "l": 1000, "리터": 1000}[unit.lower()]
            )
            if not value or value != int(value):
                return None
            volumes.add(int(value))
    return volumes.pop() if len(volumes) == 1 else None


def _filings(folder):
    by_key = defaultdict(set)
    for path in folder.glob("*_mfds_korea_sale/in_*.json"):
        for wrapper in json.loads(path.read_text(encoding="utf-8")):
            row = wrapper.get("item", wrapper)
            key = tuple(
                row.get(k) for k in ("PRDUCT_NM", "PRDUCT_KOREAN_NM", "OVSMNFST_NM", "PROCS_DTM", "ITM_NM")
            )
            body = row.get("KORLABEL")
            by_key[key].add((_body_strength(body), _body_ml(body)))
    return by_key


def _filing_key(label):
    return tuple(label.get(k) for k in ("name_en", "name_ko", "producer_en", "observed", "filing_type"))


def _compare(item, label, filings):
    if (
        not item
        or item["publish_status"] != "published"
        or item.get("wine_item_id")
        or item.get("vintage_year") is not None
        or label.get("vintage_year") is not None
        or label.get("release")
        or label.get("market")
        or label.get("ml")
    ):
        return "scope"
    if (
        not item.get("country_code")
        or item["country_code"] != label.get("country")
        or item["category"] != label.get("category")
        or not item.get("producer_en")
        or not label.get("filing_type")
        or label["filing_type"] != FILING_TYPES.get(item["category"])
        or _name(item["producer_en"]) != _name(label.get("producer_en"))
        or not item.get("name_en")
        or _name(item["name_en"]) != _name(label.get("name_en"))
    ):
        return "identity"
    if item["category"] == "wine" and any(
        YEAR.search(unicodedata.normalize("NFKC", label.get(k) or "")) for k in ("name_ko", "name_en")
    ):
        return "scope"
    value = label.get("abv")
    current = bounds(item)
    if not current or type(value) not in (int, float) or not 0 < value <= ABV_MAX:
        return "invalid_or_missing"
    key = _filing_key(label)
    if not key[3] or {v for v, _ in filings.get(key, ())} != {value}:
        return "unverified_label"
    return "compatible" if current[0] <= value <= current[1] else "different"


def label_checks(folder: Path, items):
    """Keep ambiguous matches in discovery. Recheck even the sole match against current data."""
    labels = {}
    filings = _filings(folder.parent)
    for _, row in records(folder / "inputs.jsonl"):
        ref = row["ref"]
        if ref.startswith("L-") and labels.setdefault(ref, row) != row:
            raise ValueError(f"Conflicting import label: {ref}")
    disputed = set()
    matching = []
    for _, result in records(folder / "discovery.jsonl"):
        issues = set(result["issues"])
        refs = sorted({ref for ref in result["refs"] if ref.startswith("L-")})
        ids = result["catalog_ids"]
        conflict = "abv" in issues and result["route"] == "review"
        existing = (
            result["route"] == "existing"
            and not issues
            and len(ids) == 1
            and result.get("target_id") == ids[0]
        )
        if not refs or not (conflict or existing):
            continue
        if not set(refs) <= labels.keys():
            raise ValueError(f"Discovery result refers to a missing label: {result['candidate_id']}")
        reason = "identity"
        if (
            (issues == {"abv"} or existing)
            and len(ids) == 1
            and len(refs) == len(result["refs"])
            and not result.get("vintage_year")
            and not result.get("previous_result")
        ):
            comparisons = {ref: _compare(items.get(ids[0]), labels[ref], filings) for ref in refs}
            if existing:
                # A single discovery group can include a title-only claim and a separate body match.
                refs = [ref for ref in refs if comparisons[ref] == "compatible"]
                if not refs:
                    continue
            outcomes = {comparisons[ref] for ref in refs}
            reason = outcomes.pop() if len(outcomes) == 1 else "mixed"
        elif "vintage_scope" in issues or "release_scope" in issues:
            reason = "scope"
        check = {"candidate_id": result["candidate_id"], "catalog_ids": ids, "refs": refs, "reason": reason}
        if reason in ("different", "compatible"):
            check["label_abv"] = {ref: labels[ref]["abv"] for ref in refs}
            check["label_ml"] = {}
            for ref in refs:
                sizes = {ml for _, ml in filings[_filing_key(labels[ref])]}
                if len(sizes) == 1 and None not in sizes:
                    check["label_ml"][ref] = sizes.pop()
        if existing:
            if reason == "compatible":
                matching.append(check)
            continue
        if reason == "different":
            disputed.add(ids[0])
        yield check
    # A matching filing on its own is never a reason to open a review.
    yield from (row for row in matching if row["catalog_ids"][0] in disputed)


def observations(checks):
    """A filing is a market-specific lead. Dates and lot numbers are not vintage years."""
    checks = list(checks)
    disputed = {r["catalog_ids"][0] for r in checks if r["reason"] == "different"}
    for row in checks:
        if row["reason"] not in ("different", "compatible") or row["catalog_ids"][0] not in disputed:
            continue
        (uid,) = row["catalog_ids"]
        for ref, value in row["label_abv"].items():
            yield {
                "id": uid,
                "evidence_id": ref,
                "scope": "release",
                "market": "KR",
                "vintage_year": None,
                "abv_percent": value,
                "ml": row.get("label_ml", {}).get(ref),
                "verified": False,
            }


def link_labels(checks, history):
    """One review per catalog product even if multiple filings disagree with it."""
    filings = list(observations(checks))
    for obs in filings:
        h = history[obs["id"]]
        h.label_abv[obs["evidence_id"]] = obs["abv_percent"]
        h.strength_checks.add("label_difference")
        # Separate filings do not establish an interval, even if the catalog is exactly halfway.
        if len(set(h.label_abv.values())) > 1:
            h.strength_checks.add("multiple_values")
    return filings
