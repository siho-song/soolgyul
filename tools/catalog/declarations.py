"""Read public import-declaration exports. Keep each distinct observation and its frequency."""

from __future__ import annotations

import json
import re
from collections import Counter, defaultdict
from datetime import date, timedelta
from io import BytesIO
from pathlib import Path
from xml.etree import ElementTree
from zipfile import ZipFile

from tools.catalog.discovery import VOLUME, key, names, one_typo
from tools.catalog.support import canonical_json, stable_database_uuid
from tools.label_bench.match.fold import fold

COLUMN_NAMES = {
    "B": "구분",
    "D": "제품명(한글)",
    "E": "제품명(영문)",
    "F": "품목(유형)",
    "G": "해외제조업소",
    "H": "처리일자",
    "J": "제조국",
    "N": "원재료",
}


# Comparison keys only. Keep the filing and all competing releases for review.
_ESTATE = re.compile(
    r"^(?:domaine|chateau|bodegas?|champagne|maison|tenuta|weingut|cantina|vina)"
    r"(?: (?:de|du|des|del))? "
)


def _filing_titles(row):
    for label in names(row):
        if not label:
            continue
        cleaned = VOLUME.sub(" ", re.sub(r"\(\s*\d+(?:[.,]\d+)?\s*%\s*\)", " ", label))
        title = fold(cleaned)
        if len(title) < 5:
            continue
        yield "full", tuple(sorted(title.split()))
        short = _ESTATE.sub("", title)
        if len(short) >= 8 and len(short.split()) >= 2:
            yield "estate", tuple(sorted(short.split()))


def _spelling_keys(mode, words):
    if mode == "full" and len(words) >= 3:
        for pos, word in enumerate(words):
            if len(word) >= 7 and word.isalpha():
                yield words[:pos] + words[pos + 1 :], word


def wine_filing_candidates(products, filings):
    """Compare whole wine titles including aliases. No scope or identity decisions.

    Index the incoming filings, then stream the complete catalog. A separate
    spelling check allows one long nonnumeric word to differ by one edit.
    """
    exact = defaultdict(set)
    variants = defaultdict(set)
    for r in filings:
        country = r.get("country")
        if not country or r["category"] != "wine" or r.get("filing_type") != "과실주":
            continue
        for mode, words in _filing_titles(r):
            exact[country, mode, words].add(r["ref"])
            for rest, word in _spelling_keys(mode, words):
                variants[country, rest].add((word, r["ref"]))
    matches = defaultdict(dict)
    for r in products:
        if r["category"] != "wine" or not r.get("country"):
            continue
        iid, country = r.get("parent_id") or r["id"], r["country"]
        for mode, words in _filing_titles(r):
            for ref in exact.get((country, mode, words), ()):
                if mode == "full" or matches[ref].get(iid) != "full":
                    matches[ref][iid] = mode
            for rest, word in _spelling_keys(mode, words):
                for alt, ref in variants.get((country, rest), ()):
                    if alt != word and one_typo(word, alt):
                        matches[ref].setdefault(iid, "spelling")
    return dict(matches)


def abbreviated_wine_matches(products, filings):
    """Yield candidates for review when a filing names the estate separately.

    Match the complete remaining title, including any release labels. Keep
    overlapping producers and competing IDs for the reviewer.
    """
    index = defaultdict(set)
    for product in products:
        if product["category"] != "wine" or product.get("parent_id"):
            continue
        country = product.get("country")
        maker = key(product.get("producer_en"))
        if not country or len(maker) < 5:
            continue
        for title in names(product):
            full = key(title)
            if full.startswith(maker) and len(full) - len(maker) >= 5:
                index[country, full[len(maker) :]].add((maker, product["id"]))
    for row in filings:
        if row["category"] != "wine" or row.get("filing_type") != "과실주":
            continue
        company = key(row.get("producer_en"))
        candidates = set()
        for title in (row.get("name_en"), row.get("name_ko")):
            for maker, iid in index.get((row.get("country"), key(title)), ()):
                if maker in company:
                    candidates.add(iid)
        if candidates:
            yield row["ref"], sorted(candidates)


def verified_parts(folder: Path, kind: str, start: date, end: date):
    """Read a complete export tree. A missing interval must never imply zero filings."""

    def visit(first, last, code=None):
        path = folder / f"{kind}_{first}_{last}.json"
        meta = json.loads(path.read_text(encoding="utf8"))
        total = meta["total"]
        if (
            first > last
            or type(total) is not int
            or total < 0
            or (meta["kind"], meta["start"], meta["end"])
            != (kind, str(first), str(last))
            or not meta["code"]
            or code is not None
            and meta["code"] != code
        ):
            raise ValueError(f"Unexpected declaration scope at {path.name}")
        if meta.get("split"):
            if first == last:
                raise ValueError("Cannot subdivide a single day")
            mid = first + (last - first) // 2
            left = yield from visit(first, mid, meta["code"])
            right = yield from visit(mid + timedelta(days=1), last, meta["code"])
            if left + right != total:
                raise ValueError(f"Split totals disagree at {path.name}")
        else:
            count = distinct = 0
            with path.with_suffix(".jsonl").open(encoding="utf8") as source:
                for row in map(json.loads, source):
                    if (
                        row["filing_type"] != kind
                        or not first <= date.fromisoformat(row["observed"]) <= last
                        or type(row["count"]) is not int
                        or row["count"] < 1
                    ):
                        raise ValueError(f"Misplaced declaration in {path.name}")
                    count += row["count"]
                    distinct += 1
                    yield row
            if count != total or distinct != meta["distinct"]:
                raise ValueError(f"Partial declaration file at {path.name}")
        return total

    yield from visit(start, end)


def sheet_rows(content):
    """Read the export's inline cells by column, including rows with omitted optional cells."""
    with (
        ZipFile(BytesIO(content)) as book,
        book.open("xl/worksheets/sheet1.xml") as stream,
    ):
        for _, element in ElementTree.iterparse(stream, events=("end",)):
            if element.tag.rsplit("}", 1)[-1] != "row":
                continue
            cells = {}
            for cell in element:
                col = re.sub(r"[0-9]+$", "", cell.get("r", ""))
                if col not in COLUMN_NAMES:
                    continue
                if col in cells or cell.get("t") != "inlineStr":
                    raise ValueError("Unexpected declaration cell format")
                cells[col] = "".join(cell.itertext()).strip()
            yield cells
            element.clear()


def declarations(content: bytes, kind: str, start: date, end: date, total: int):
    """Check the complete download and the requested category and dates before exporting."""
    if start > end or type(total) is not int or total < 0:
        raise ValueError("Invalid declaration interval or count")
    rows = sheet_rows(content)
    if next(rows, None) != COLUMN_NAMES:
        raise ValueError("Unexpected declaration header")
    counts = Counter()
    for row in rows:
        day = date.fromisoformat(row.get("H", ""))
        if (
            not start <= day <= end
            or row.get("F") != kind
            or row.get("B") != "가공식품"
        ):
            raise ValueError("Unexpected declaration scope")
        if not (row.get("D") or row.get("E")):
            raise ValueError("Missing declaration title")
        counts[tuple(row.get(k, "") for k in "DEFGHJN")] += 1
    if sum(counts.values()) != total:
        raise ValueError("Incomplete declaration export")
    for fields, count in sorted(counts.items()):
        ko, en, filing, producer, observed, country, ingredients = fields
        yield dict(
            ref="F-"
            + stable_database_uuid("import_declaration", canonical_json(fields)),
            name_ko=ko,
            name_en=en,
            filing_type=filing,
            producer_en=producer,
            observed=observed,
            country_name=country,
            ingredients=ingredients,
            count=count,
        )
