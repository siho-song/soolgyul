"""Turn reviewed list rows into discovery leads and a scoped work list.

Input rows are product labels, not URL slugs or technical-sheet filenames.
A possible match never implies a fact about the bottle.
"""

from __future__ import annotations

import re
from collections import defaultdict
from decimal import Decimal

from tools.catalog.discovery import YEAR, key
from tools.catalog.inventory import listings
from tools.catalog.support import canonical_json, stable_database_uuid

# Only remove a trailing logistics quantity from a single named wine.
CARTON = re.compile(r"\s+\d+\s*[x×]\s*\d+(?:[.,]\d+)?\s*(?:cl|ml|l)$", re.IGNORECASE)
EXCLUDE = re.compile(
    r"^(?:caisse\b|magnum\b)|\b(?:gift set|mixed case|coffret)\b", re.IGNORECASE
)
# A cellaring forecast can occupy the entire ageing field. A mixed passage
# still merits review, even if it mentions potential after an actual process.
CELLARING_ONLY = re.compile(
    r"(?:(?:빈티지|수확|병입)(?:로부터|부터|후))?(?:최소|최대|약)?"
    r"(?:\d+(?:년?[~–-]\d+)?년(?:이상|정도|간|의)?)?(?:추가)?숙성"
    r"(?:잠재력(?:보유|있음)?|(?:이|도)?가능(?:함|하다)?)"
    r"|(?:age?ing|cellaring)potential(?:of|:)?(?:atleast|upto)?\d+(?:[~–-]\d+)?years?(?:fromvintage)?",
    re.IGNORECASE,
)


def list_rows(spec, page):
    """Read an already fetched list. Return the link separately for temporary use."""
    if spec.get("inline"):
        raise ValueError("Product links required")
    ignore = set(spec.get("ignore_labels", [])) | {""}
    head = spec.get("item_heading")
    for url, labels, _ in listings(spec, page):
        options = set(labels) - ignore
        if len(options) != 1:
            raise ValueError("Missing or competing product labels")
        label = options.pop()
        row = {
            "ref": "P-" + stable_database_uuid("inventory", url),
            "category": spec["category"],
            "country": spec["country"],
            "producer": spec["producer"],
        }
        if head:
            headings = {
                h
                for h in page.headings[head]
                if label == h or label.startswith(h + " ")
            }
            if len(headings) != 1:
                raise ValueError("Missing or ambiguous listing heading")
            title = headings.pop()
            if title != label:
                row.update(
                    qualifier=label[len(title) :].strip(), issues=["check_qualifier"]
                )
            label = title
        yield url, dict(row, label=label)


def listing(row):
    """Prepare a catalog search. Preserve the distinction between listing and detail."""
    label = row["label"].strip()
    maker = row["producer"].strip()
    if not label or not maker or not row["ref"]:
        raise ValueError("Incomplete listing")
    kind = row["category"]
    if kind not in ("wine", "whisky") or EXCLUDE.search(label):
        return None
    issues = set(row.get("issues", []))
    year = None
    name = label
    if kind == "wine":
        name = CARTON.sub("", name)
        years = YEAR.findall(name)
        if (
            len(years) == 1
            and re.search(r"\b" + years[0] + r"\b", name)
            and not re.search(
                r"\b(?:lot|since|batch|est|bottled|founded|anniversary)\.?\s*[-#:]?\s*\d{4}|\d{4}[-./]\d|\d[-./]\d{4}",
                name,
                re.IGNORECASE,
            )
        ):
            year = int(years[0])
            name = " ".join(YEAR.sub(" ", name).split())
        elif years:
            issues.add("vintage_scope")
        if not key(name):
            raise ValueError("Missing wine name")
        if not key(name).startswith(key(maker)):
            name = maker + " " + name
    if "heading" in row and (not row["heading"] or key(row["heading"]) != key(label)):
        issues.add("detail_identity")
    item = {
        "ref": row["ref"],
        "category": kind,
        "country": row["country"],
        "producer_en": maker,
        "name_en": name,
        "listed_name": label,
        "vintage_year": year,
        "check_short_name": True,
        "fields": [],
        "issues": sorted(issues),
    }
    # A shared label can cover distinct appellations or bottlings. Keep the
    # reviewed distinction for discovery without changing the search name.
    if row.get("release"):
        item["release"] = row["release"]
    if row.get("proof") is not None:
        if (
            kind != "whisky"
            or row["country"] != "US"
            or not row.get("heading")
            or item.get("release")
            or issues
        ):
            raise ValueError("Proof needs a verified single US release")
        value = Decimal(str(row["proof"]))
        if not value.is_finite() or not 0 < value <= 200:
            raise ValueError("Invalid proof")
        item["abv"] = float(value / 2)
    return item


def index_listings(rows):
    seen = set()
    for row in rows:
        if row["ref"] in seen:
            raise ValueError("Duplicate list reference")
        seen.add(row["ref"])
        item = listing(row)
        if item is not None:
            yield item


def process_leads(
    tasks,
    details,
    producer_pages,
    *,
    conflicts=None,
    directories=None,
    include_cellaring_only=False,
):
    """Find a product-level process passage for a second, independent check.

    Inputs are the product detail tab and a separate producer page index. A
    vintage selector on the same page is never evidence for a common tasting.
    """
    conflicts = conflicts or {}
    directories = directories or {}
    seen = set()
    for row in details:
        iid = row["id"]
        task = tasks.get(iid)
        field = "no_process_keys"
        if not task or field not in task["fields"]:
            continue
        if (
            iid in seen
            or task["id"] != iid
            or task["parent"] is not None
            or task["year"] is not None
            or task["category"] != "wine"
            or task["scope"] != "published"
            or row["scope"] != task["scope"]
            or row["name"] != [task["ko"], task["name"]]
            or (row["producer"][0] or row["producer"][1]) != task["producer"]
            or row["country"] != task["country"]
            or row["abv"] != task["abv"]
        ):
            raise ValueError(f"Stale or duplicate process detail {iid}")
        seen.add(iid)
        if len(row["details"]) != 1:
            continue
        detail = row["details"][0]
        passage = " ".join(detail.get(k) or "" for k in ("making", "ageing"))
        if (
            not passage.strip()
            or YEAR.search(passage)
            or "dated_process" in detail["flags"]
            or (
                not include_cellaring_only
                and CELLARING_ONLY.fullmatch("".join(passage.split()).rstrip(".。"))
            )
        ):
            continue
        if iid in conflicts or detail["flags"]:
            route = "identity_review"
        elif iid in producer_pages:
            route = "producer_check"
        elif iid in directories:
            route = "producer_lookup"
        else:
            route = "source_needed"
        yield {
            **{
                k: task[k]
                for k in (
                    "id",
                    "category",
                    "name",
                    "ko",
                    "producer",
                    "country",
                    "abv",
                    "scope",
                )
            },
            "parent_id": task["parent"],
            "vintage_year": task["year"],
            "fields": {field: detail["ref"]},
            "producer_page": iid in producer_pages,
            "directory_record": directories.get(iid),
            "route": route,
            "flags": sorted(set(detail["flags"]) | set(conflicts.get(iid, []))),
            "review_only": True,
        }


def route_vintages(catalog, leads, previous):
    """Group explicit vintage listings by parent and year, never by parent alone.

    A ref identifies one product (or product section) and may list several years.
    A prior review is a place to attach evidence, not approval to create a row.
    """
    parents = {}
    grouped = defaultdict(set)
    for lead in leads:
        parent, year, ref = (lead[k] for k in ("parent_id", "vintage_year", "ref"))
        item = catalog.by_id.get(parent)
        if (
            not item
            or item["category"] != "wine"
            or item.get("parent_id")
            or item.get("vintage_year") is not None
            or type(year) is not int
            or not YEAR.fullmatch(str(year))
            or not isinstance(ref, str)
            or not ref.strip()
            or parents.setdefault(ref, parent) != parent
        ):
            raise ValueError("Invalid vintage lead or competing parent")
        grouped[parent, year].add(ref)
    for (parent, year), refs in sorted(grouped.items()):
        target = catalog.vintages.get((parent, year))
        prior = previous.get((parent, year))
        if target:
            action = "existing"
        elif prior:
            action = "previous_review"
        else:
            action = "identity_review"
        yield {
            "parent_id": parent,
            "vintage_year": year,
            "target_id": target,
            "action": action,
            "refs": sorted(refs),
            "previous": prior,
            "review_only": True,
        }


def group_leads(tasks, candidates, products):
    """Return every target, including misses. Separate sibling releases from exact hits."""
    by_id = defaultdict(list)
    seen = set()
    for candidate in candidates:
        cid = candidate["candidate_id"]
        if cid in seen:
            raise ValueError("Duplicate candidate")
        seen.add(cid)
        for iid in set(candidate["catalog_ids"]) | {candidate.get("target_id")}:
            if iid:
                by_id[iid].append(candidate)
    checked = set()
    for task in tasks:
        iid = task["id"]
        if iid in checked:
            raise ValueError("Duplicate target")
        checked.add(iid)
        product = products[iid]
        if any(
            task[a] != product[b]
            for a, b in (
                ("scope", "scope"),
                ("category", "category"),
                ("parent", "parent_id"),
                ("country", "country"),
                ("year", "vintage_year"),
                ("abv", "abv"),
                ("name", "name_en"),
                ("ko", "name_ko"),
            )
        ) or task["producer"] != (product["producer_en"] or product["producer_ko"]):
            raise ValueError("Stale catalog identity")
        links = {}
        for c in by_id[iid] + (by_id[task["parent"]] if task["parent"] else []):
            if c.get("unavailable_refs"):
                continue
            if task["category"] == "wine" and c.get("vintage_year") != task["year"]:
                status = "different_year"
            elif c["route"] == "existing" and c["target_id"] == iid and not c["issues"]:
                status = (
                    "prior_conflict" if task.get("prior_conflicts") else "same_scope"
                )
            else:
                status = "identity_review"
            links[c["candidate_id"]] = {"status": status, "basis": c["basis"]}
        # A batch renumbering alone is not a change of scope.
        signature = stable_database_uuid(
            "producer_lead",
            canonical_json(
                {
                    k: v
                    for k, v in task.items()
                    if k not in ("case", "batch", "source_lead")
                }
            ),
        )
        yield {"id": iid, "case": task["case"], "links": links, "basis": signature}


def changed_leads(current, previous):
    """Only additions and changed links warrant another read, not disappearance."""

    def unique(rows):
        result = {}
        for r in rows:
            if r["id"] in result:
                raise ValueError("Duplicate lead")
            result[r["id"]] = r
        return result

    old = unique(previous)
    for iid, row in unique(current).items():
        prev = old.get(iid, {})
        for cid, link in row["links"].items():
            if (
                prev.get("basis") != row["basis"]
                or prev.get("links", {}).get(cid) != link
            ):
                yield dict(id=iid, candidate_id=cid, **link)
