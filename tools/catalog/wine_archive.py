"""Follow references on an already identified official wine page.

Links are temporary fetch candidates. Verify the returned product and edition
before recording a year. Never inherit an undated process from a release.
"""

import re
from collections import defaultdict
from dataclasses import dataclass
from urllib.parse import parse_qs, urldefrag, urljoin, urlsplit

from tools.catalog.discovery import YEAR
from tools.catalog.inventory import Headings
from tools.label_bench.match.fold import fold

_SHEET = re.compile(
    r"\b(?:technical (?:data )?sheet|tech sheet|data ?sheet|scheda tecnica|"
    r"fiche technique|ficha tecnica)\b"
)


@dataclass(frozen=True)
class Reference:
    url: str
    kind: str
    year: int | None = None


class _References(Headings):
    def __init__(self):
        super().__init__()
        self.languages = set()
        self.has_base = False

    def handle_starttag(self, tag, attrs):
        super().handle_starttag(tag, attrs)
        info = dict(attrs)
        if tag == "base" and info.get("href"):
            self.has_base = True
        if (
            tag == "link"
            and "alternate" in (info.get("rel") or "").lower().split()
            and info.get("hreflang")
            and info.get("href")
        ):
            self.languages.add(info["href"])


def references(page_url, markup):
    """Find language alternates, labelled technical sheets and year selectors.

    A year by itself may point to an award or a press item. Require a PDF
    or a year parameter on the same product path. Route through Site on fetch.
    """
    root = urlsplit(page_url)
    if root.scheme != "https" or not root.hostname or root.username is not None:
        raise ValueError("Expected a verified HTTPS product page")
    doc = _References()
    doc.feed(markup)
    doc.close()
    targets = defaultdict(set)
    languages = set()
    for href in sorted(doc.languages | doc.links.keys()):
        try:
            if doc.has_base and not urlsplit(href).scheme:
                continue
            url = urldefrag(urljoin(page_url, href.strip())).url
            parts = urlsplit(url)
        except ValueError:
            continue
        if (
            parts.scheme != root.scheme
            or parts.netloc != root.netloc
            or url == urldefrag(page_url).url
        ):
            continue
        targets[url].update(fold(t) for t in doc.links.get(href, ()))
        if href in doc.languages:
            languages.add(url)
    found = []
    for url, labels in targets.items():
        parts = urlsplit(url)
        query = parse_qs(parts.query, keep_blank_values=True)
        selected = query.get("wineyear")
        if selected and (len(selected) != 1 or not YEAR.fullmatch(selected[0])):
            continue
        years = {int(s) for s in labels if YEAR.fullmatch(s)}
        if selected and any(y != int(selected[0]) for y in years):
            continue
        if len(years) > 1:
            continue
        year = next(iter(years), None)
        sheet_year = int(selected[0]) if selected else year
        if parts.path.lower().endswith(".pdf"):
            if year or any(
                _SHEET.search(s) or s in {"scarica", "download"} for s in labels
            ):
                found.append(Reference(url, "sheet", sheet_year))
        elif parts.path == root.path and query.get("gen_pdf") == ["1"]:
            if any(_SHEET.search(s) for s in labels):
                found.append(Reference(url, "sheet", sheet_year))
        elif year and parts.path == root.path and query == {"wineyear": [str(year)]}:
            found.append(Reference(url, "vintage", year))
        elif url in languages:
            found.append(Reference(url, "language", sheet_year))
    return found


def check_release(ref, *, expected, heading, selected_year, harvest_year=None):
    """Compare the complete reviewed title, including its classification."""
    if (
        type(ref.year) is not int
        or not YEAR.fullmatch(str(ref.year))
        or not fold(expected)
        or YEAR.search(expected)
    ):
        raise ValueError("Expected a year link and an undated title")
    if (
        YEAR.findall(heading) != [str(ref.year)]
        or selected_year != ref.year
        or harvest_year not in (None, ref.year)
    ):
        return "year_review"
    if fold(YEAR.sub(" ", heading)) != fold(expected):
        return "label_review"
    return "release"
