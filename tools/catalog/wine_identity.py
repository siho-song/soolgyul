"""Recover review leads from scoped wine headings, never infer a missing edition.

A label represents one product section. Supply only the producer's own heading,
subtitle, line and appellation, excluding menus and related products. The caller
separately checks the actual release, strength and process text.
"""

from collections import Counter, defaultdict
from dataclasses import dataclass

from tools.catalog.discovery import PACK, SHORT_VINTAGE, VOLUME, YEAR
from tools.catalog.process_screen import _CLASS, _tokens
from tools.label_bench.match.fold import fold


@dataclass(frozen=True)
class WineLabel:
    ref: str
    heading: str
    line: str = ""
    appellation: str = ""
    years: tuple[int, ...] = ()
    title: str = ""


def _names(name, makers):
    """Strip only a whole, attested producer prefix. Preserve all other words."""
    name = YEAR.sub(" ", name)
    forms = {_tokens(name)}
    text = fold(name)
    for maker in makers:
        if fold(maker) and text.startswith(fold(maker) + " "):
            forms.add(_tokens(name, maker))
    return forms - {()}


def _grades(value):
    return {s.replace(" ", "") for s in _CLASS.findall(fold(value))}


def _forms(label, makers):
    # The appellation or estate can already appear in the product heading.
    # Do not split the heading itself or discard an unknown suffix.
    parts = Counter(_tokens(YEAR.sub(" ", label.line))) | Counter(
        _tokens(YEAR.sub(" ", label.appellation))
    )
    for head in _names(label.heading, makers):
        yield tuple(sorted((Counter(head) | parts).elements()))


def label_links(tasks, labels, *, maker_aliases=()):
    """Compare all same-producer siblings including non-gap items. Return leads.

    Reordered names and registered aliases may suggest candidates. A competing
    catalog ID, a changed grade, missing qualifier or vintage blocks dispatch.
    """
    tasks = list(tasks)
    if not tasks or len({(t["producer"], t["country"]) for t in tasks}) != 1:
        raise ValueError("One producer and country required")
    parents = {t["id"]: t for t in tasks}
    if len(parents) != len(tasks) or any(
        t["category"] != "wine"
        or t.get("parent") is not None
        or t.get("year") is not None
        or not t["producer"]
        or not t["country"]
        for t in tasks
    ):
        raise ValueError("Expected distinct wine parents")
    makers = (tasks[0]["producer"], *maker_aliases)
    index = defaultdict(dict)
    for task in tasks:
        name = task["name"]
        if not name or PACK.search(name) or YEAR.search(name):
            continue
        for candidate in (name, *(task.get("aliases") or ())):
            if not candidate or YEAR.search(candidate) or PACK.search(candidate):
                continue
            for form in _names(candidate, makers):
                index[form].setdefault(task["id"], set()).update(_grades(candidate))
    seen = set()
    for label in labels:
        value = f"{label.line} {label.heading} {label.appellation} {label.title}"
        if not label.ref or label.ref in seen or not label.heading.strip():
            raise ValueError("Duplicate reference or missing product heading")
        seen.add(label.ref)
        if any(type(y) is not int or not YEAR.fullmatch(str(y)) for y in label.years):
            raise ValueError("Invalid vintage")
        hits = set()
        grades = _grades(value)
        body = set(_forms(label, makers))
        titles = _names(label.title, makers)
        if not PACK.search(value):
            for form in body | titles:
                for key, found in index.get(form, {}).items():
                    hits.add(key)
                    grades.update(found)
        route = "unmatched"
        if len(hits) > 1:
            route = "ambiguous"
        elif hits:
            task = parents[next(iter(hits))]
            if len(grades | _grades(task["name"])) > 1:
                route = "grade_review"
            elif task.get("prior_conflicts") or task.get("prior"):
                route = "prior_conflict"
            elif not any(
                form in index
                and Counter(name) <= Counter(form)
                and (
                    not titles
                    or any(Counter(title) <= Counter(form) for title in titles)
                )
                for form in body
                for name in _names(task["name"], makers)
            ):
                # A short alias or browser title cannot erase a product qualifier.
                route = "detail_review"
            elif label.years or YEAR.search(value):
                route = "release"
            else:
                route = "review"
        yield {"ref": label.ref, "ids": sorted(hits), "route": route}


def missing_grade_wait(
    target, listing, *, product_refs, detail_checked, other_checks, new_evidence
):
    """Request the missing tier only after checking the entire undated detail.

    The caller checks the body, label, technical sheets and aliases for a
    connection. Never use this to discard a word to make a positive match.
    """

    ref, iid = listing.get("ref"), target.get("id")
    if (
        not ref
        or not iid
        or target.get("ref", ref) != ref
        or product_refs != {ref}
        or detail_checked is not True
        or new_evidence is not False
        or other_checks not in ([], ())
        or target.get("category") != "wine"
        or target.get("scope") != "published"
        or target.get("parent", False) is not None
        or target.get("year", False) is not None
        or target.get("prior_conflicts")
        or target.get("new_evidence")
        or listing.get("prior_ids") != [iid]
        or listing.get("years") != []
        or listing.get("issues")
        or listing.get("flags")
        or listing.get("new_evidence")
        or listing.get("prior_conflicts")
        or listing.get("related")
        or listing.get("unavailable_refs")
        or listing.get("status") not in (None, "checked", "conflict")
        or listing.get("vintage_year") is not None
        or listing.get("category", "wine") != "wine"
        or not target.get("country")
        or target["country"] != listing.get("country")
        or any(
            row.get(k) is not None
            for row in (target, listing)
            for k in (
                "market",
                "release",
                "lot",
                "volume_ml",
                "abv_min_percent",
                "abv_max_percent",
            )
        )
        or (listing.get("abv") is not None and listing["abv"] != target.get("abv"))
    ):
        return None
    names = [target.get("name"), listing.get("name_en"), listing.get("listed_name")]
    if any(
        not s or any(p.search(s) for p in (YEAR, SHORT_VINTAGE, VOLUME, PACK))
        for s in names
    ):
        return None
    maker = fold(target.get("producer")).split()
    if not maker or maker != fold(listing.get("producer_en")).split():
        return None
    registered, source, heading = (fold(s).split() for s in names)
    if registered[: len(maker)] != maker or source[: len(maker)] != maker:
        return None
    original, observed = registered[len(maker) :], source[len(maker) :]
    if len(observed) < 2 or heading not in (source, observed):
        return None
    grades = {"reserva", "riserva", "superiore", "crianza"}
    missing = [word for word in original if word in grades]
    if (
        len(missing) != 1
        or original[0] in grades
        or set(observed)
        & (grades | {"gran", "grand", "reserve", "especial", "special", "superior"})
    ):
        return None
    grade = missing[0]
    if [word for word in original if word != grade] != observed:
        return None
    return {
        "id": iid,
        "ref": ref,
        "reason_key": "identity_scope_unclear",
        "reason": f"등록명에 있는 {grade.title()} 등급을 공식 단품에서 확인하지 못해 동일 출시분인지 판단할 수 없다.",
        "next_evidence": f"{target['name']} 등급이 명시된 병 라벨 또는 두 출시명을 직접 연결하는 공식 자료",
    }
