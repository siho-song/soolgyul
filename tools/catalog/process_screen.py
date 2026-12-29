"""Screen single-wine producer pages for human review of an undated process.

Links are retrieval hints only. Supply pages from one verified producer at a
time. Titles and excerpts in WinePage are temporary, never catalog facts.
"""

from __future__ import annotations

import re
from collections import Counter, defaultdict
from dataclasses import dataclass
from urllib.parse import unquote, urlsplit

from tools.catalog.discovery import PACK, YEAR
from tools.catalog.inventory import Site, Unavailable, fetch
from tools.catalog.research_batch import strength_mismatch
from tools.catalog.technical_sheet import Detail
from tools.catalog.wine_evidence import ENGLISH_CONTEXT, PROCESS
from tools.catalog.wine_readings import flat
from tools.label_bench.match.fold import fold

VOLUME = re.compile(
    r"(?<!\d)(?:19|20)\d{2}\s*[-‐‑–]?\s*(?:[mh]?l|lt|lit(?:er|re|r)[si]?|리터)\b",
    re.IGNORECASE,
)
_CLASS = re.compile(r"\b(?:docg?|d o c(?: g)?|igt|i g t)\b")
_RELEASE = re.compile(
    r"\b(?:vintage|annata|harvest|growing season)\s*:?\s*((?:19|20)\d\d)\b|\b((?:19|20)\d\d)\s+(?:harvest|growing season)\b",
    re.IGNORECASE,
)
_ABV = re.compile(
    r"(?<![\d.,])(\d{1,2}(?:[.,]\d+)?)\s*%\s*(?:vol\b|abv\b)|\b(?:alcohol(?: content| by volume)?|abv|gradation)\s*:?\s*(\d{1,2}(?:[.,]\d+)?)\s*%",
    re.IGNORECASE,
)
_RANGE = re.compile(
    r"(?:(?<![\d.,])\d{1,2}(?:[.,]\d+)?\s*%?\s*[-–—~]|±|\+\s*/?\s*[-−])"
    r"\s*\d{1,2}(?:[.,]\d+)?\s*%",
)
_POTENTIAL = re.compile(
    r"(?<![\d.,])\d{1,2}(?:[.,]\d+)?\s*%\s*vol\.?\s*"
    r"(?:potential\b|,?\s*di cui(?=\s+\d{1,2}(?:[.,]\d+)?\s*%\s*vol\.?\s*già svolto\b))",
    re.IGNORECASE,
)
_STEP = re.compile(
    r"\b(?:ferment(?:s|ed|ation|ing)?|(?:cryo)?macerat\w+|press(?:ed|ing)|destemm\w+|aged|matured|ages)\b",
    re.IGNORECASE,
)
_DETAIL = re.compile(
    r"\b(?:steel|concrete|wood|vats?|casks?|oak|barriq\w+|tanks?|barrels?|lees|bottles?|months?|days?|weeks?|hours?)\b|°\s*C\b",
    re.IGNORECASE,
)
_LABEL = re.compile(
    r"^(?:vinification|wine ?making|fermentation|age?ing|maturation|maceration)\b",
    re.IGNORECASE,
)
_SKIP = re.compile(
    r"^(?:notes|vineyards?|pairings?|tasting|nose|palate|aromas?|cellaring|serving|age?ing potential)\b",
    re.IGNORECASE,
)


def _tokens(name, maker=""):
    words = fold(name)
    prefix = fold(maker)
    if prefix and words.startswith(prefix + " "):
        words = words[len(prefix) + 1 :]
    return tuple(sorted(_CLASS.sub(" ", words).split()))


def candidate_links(task, links):
    """Rank URLs in a producer's sitemap. Never use a slug to identify a wine."""
    want = set(_tokens(task["name"], task["producer"]))
    stop = {"the", "di", "d", "in", "to", "le", "la", "of", "dei", "del"}
    stop.update({"1", "2", "3", "4"})
    want -= stop
    scores = {}
    for url in links:
        path = unquote(urlsplit(url).path.rstrip("/").split("/")[-1])
        slug = set(_tokens(path)) - stop
        if not any(len(x) > 2 for x in slug & want):
            continue
        scores[url] = len(slug & want) / len(slug | want)
    best = max(scores.values(), default=0)
    return [
        u
        for u in sorted(scores, key=scores.get, reverse=True)[:3]
        if scores[u] >= max(0.28, 0.65 * best)
    ]


class _Detail(Detail):
    """Include release labels outside paragraphs, such as a vintage selector."""

    def __init__(self):
        super().__init__()
        self.visible = []
        self.options = []
        self.option = False
        self.vintage_select = False
        self.unlabelled = []

    def handle_starttag(self, tag, attrs):
        super().handle_starttag(tag, attrs)
        if tag == "select":
            self.vintage_select = bool(
                re.search(
                    "vintage|annata|harvest",
                    " ".join(value or "" for _, value in attrs),
                    re.IGNORECASE,
                )
            )
        if tag == "option":
            self.option = True

    def handle_endtag(self, tag):
        super().handle_endtag(tag)
        if tag == "select":
            self.vintage_select = False
        if tag == "option":
            self.option = False

    def handle_data(self, data):
        super().handle_data(data)
        if not self.skip:
            self.visible.append(data)
            if self.option:
                entries = self.options if self.vintage_select else self.unlabelled
                entries.extend(YEAR.findall(data))


_FORECAST = re.compile(
    r"\b(?:ideal|potential|suitable|capable|intended|planned|ready to drink|designed|expected)\b",
    re.IGNORECASE,
)


def _process(text):
    if _SKIP.search(text):
        return False
    # "No less than" qualifies a duration, not a negated process.
    for chunk in [text, *re.split(r"(?<=[.!?])\s+", text)]:
        clean = re.sub(r"\bno less th[ae]n\b", "at least", chunk, flags=re.IGNORECASE)
        if ENGLISH_CONTEXT.search(clean) or _FORECAST.search(clean):
            continue
        if _DETAIL.search(chunk) and (_STEP.search(chunk) or _LABEL.search(chunk)):
            return True
    return False


@dataclass(frozen=True)
class WinePage:
    title: str
    heading: str
    years: tuple[int, ...]
    context_years: tuple[int, ...]
    strengths: tuple[float, ...]
    passages: tuple[str, ...]
    multiple: bool
    percent_range: bool


def parse_page(markup):
    doc = _Detail()
    doc.feed(markup)
    doc.close()
    blocks = [(k, " ".join(v.split())) for k, _, v in doc.blocks if v.strip()]
    titles = [v for k, v in blocks if k == "title"]
    primary = [v for k, v in blocks if k == "h1"]
    if not primary:
        for k, v in blocks:
            if k == "h2":
                primary.append(v)
            elif primary:
                break
    title = titles[0] if titles else ""
    heading = " ".join(primary)
    visible = " ".join(" ".join(doc.visible).split())
    years = set(YEAR.findall(VOLUME.sub(" ", f"{title} {heading}"))) | set(doc.options)
    context = {a or b for a, b in _RELEASE.findall(VOLUME.sub(" ", visible))} | set(
        doc.unlabelled
    )
    passages = tuple(
        dict.fromkeys(v for k, v in blocks if k in ("p", "dd") and _process(v))
    )
    for v in passages:
        context.update(YEAR.findall(VOLUME.sub(" ", v)))
    # Potential alcohol, range endpoints and tolerances are not bottling ABVs.
    strength_text = _POTENTIAL.sub(" ", _RANGE.sub(" ", visible))
    strengths = {
        float((a or b).replace(",", ".")) for a, b in _ABV.findall(strength_text)
    }
    return WinePage(
        title,
        heading,
        tuple(sorted(map(int, years))),
        tuple(sorted(map(int, context))),
        tuple(sorted(strengths)),
        passages,
        len(titles) != 1 or sum(k == "h1" for k, _ in blocks) > 1,
        bool(_RANGE.search(visible)),
    )


def _matches(task, page):
    maker = task["producer"]
    want = _tokens(task["name"], maker)
    if (
        not want
        or page.multiple
        or PACK.search(page.title + " " + page.heading + " " + task["name"])
    ):
        return False
    title = YEAR.sub("", page.title)
    parts = re.split(r"\s+(?:[•|–—-])\s+", title)
    name = " ".join(x for x in parts if fold(x) != fold(maker))
    heading = YEAR.sub("", page.heading)
    grades = {
        v.replace(" ", "")
        for s in (task["name"], name, heading)
        for v in _CLASS.findall(fold(s))
    }
    return len(grades) <= 1 and _tokens(name, maker) == _tokens(heading, maker) == want


def screen(tasks, pages):
    """Return (route, page keys) per ID. All non-ready routes remain unassigned."""
    if (
        len({t["id"] for t in tasks}) != len(tasks)
        or len({(t["producer"], t["country"]) for t in tasks}) != 1
    ):
        raise ValueError("Expected unique IDs from one producer and country")
    if any(
        not t["producer"]
        or t["category"] != "wine"
        or t["scope"] != "published"
        or t["year"] is not None
        or t["parent"] is not None
        or PROCESS not in t["fields"]
        for t in tasks
    ):
        raise ValueError("Expected undated wine process tasks")
    owners = defaultdict(set)
    for ref, page in pages.items():
        for paragraph in page.passages:
            owners[flat(paragraph)].add(ref)
    matches = {
        t["id"]: [ref for ref, page in pages.items() if _matches(t, page)]
        for t in tasks
    }
    counts = Counter(ref for refs in matches.values() for ref in refs)
    for t in tasks:
        iid = t["id"]
        refs = matches[iid]
        if not refs:
            route = "identity" if pages else "unavailable"
        elif len(refs) != 1 or counts[refs[0]] > 1:
            route = "ambiguous"
        else:
            page = pages[refs[0]]
            if t.get("prior_conflicts") or t.get("prior"):
                route = "prior_conflict"
            elif page.years or page.context_years or YEAR.search(t["name"]):
                route = "release"
            elif page.percent_range:
                route = "range"
            elif strength_mismatch(
                t, {"evidence": [{"abv_percent": v} for v in page.strengths]}
            ):
                route = "strength"
            elif not page.passages:
                route = "no_process"
            elif any(len(owners[flat(v)]) > 1 for v in page.passages):
                route = "shared"
            else:
                route = "ready"
        yield iid, route, refs


def producer_pages(tasks, origin, links, *, get=None, whole_section=False):
    """Read a reviewed producer section once and return temporary pages and failures.

    The caller supplies product links from an official list or sitemap. For a
    bounded section, whole_section also checks for text reused by other labels.
    The inventory client declines redirects, including to an unrelated domain.
    """
    root = urlsplit(origin)
    if root.scheme != "https" or not root.hostname or root.username is not None:
        raise ValueError("Expected a trusted HTTPS producer origin")
    urls = {}
    for href in links:
        parsed = urlsplit(href)
        if parsed.scheme == root.scheme and parsed.netloc == root.netloc:
            url = parsed._replace(fragment="").geturl()
            urls[url] = None
    chosen = (
        urls
        if whole_section
        else dict.fromkeys(u for t in tasks for u in candidate_links(t, urls))
    )
    pages, failures = {}, {}
    if not chosen:
        return pages, failures
    site = Site(origin, get or fetch)
    for url in chosen:
        try:
            pages[url] = parse_page(site.markup(url))
        except Unavailable as e:
            failures[url] = str(e)
    return pages, failures


def catalog_candidates(catalog, listings):
    """Flag same-maker name variants for discovery, never auto-link them."""
    listings = list(listings)
    groups = {(row["country"], fold(row["producer_en"])) for row in listings}
    owners = defaultdict(lambda: defaultdict(set))
    for item in catalog.by_id.values():
        maker = item.get("producer_en")
        group = (item.get("country"), fold(maker))
        if item["category"] != "wine" or not maker or group not in groups:
            continue
        for name in (item.get("name_en"), *(item.get("aliases") or [])):
            if name:
                owners[group][_tokens(YEAR.sub(" ", name), maker)].add(
                    item.get("parent_id") or item["id"]
                )
    for row in listings:
        if row["category"] != "wine":
            raise ValueError("Expected wine listings")
        maker = row["producer_en"]
        group = (row["country"], fold(maker))
        names = _tokens(YEAR.sub(" ", row["name_en"]), maker)
        hits = owners[group].get(names, set()) if names else set()
        if not hits:
            # A label may omit an estate or a specific release. Require review,
            # never automatic equivalence, if two distinctive words survive.
            words = {w for w in names if len(w) > 2}
            for other, ids in owners[group].items():
                known = {w for w in other if len(w) > 2}
                if len(words & known) >= 2 and (words <= known or known <= words):
                    hits.update(ids)
        yield (
            dict(row, prior_ids=sorted(hits | set(row.get("prior_ids", []))))
            if hits
            else row
        )
