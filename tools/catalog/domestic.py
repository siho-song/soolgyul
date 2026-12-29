"""Link archived Korea-market evidence to discovery tasks, without database writes.

Links are leads. A domestic review is tied to its own evidence version and never
substitutes for an identity decision or proof of current stock.
"""
from __future__ import annotations

import argparse
import re
import unicodedata
from collections import Counter, defaultdict
from pathlib import Path

from tools.catalog.discovery import PACK, SHORT_VINTAGE, VOLUME, YEAR, key, maker_conflict, makers, read
from tools.catalog.inventory import index, save
from tools.catalog.normalization.abv import listing_strength_key, strength_conflict
from tools.catalog.normalization.names import prepare_names
from tools.catalog.support import canonical_json, stable_database_uuid
from tools.catalog.wine_scope import VintageIndex
from tools.label_bench.match.fold import fold

CHANNELS = {"M": "market", "D": "market", "L": "import_label", "F": "import_declaration"}
LISTS = {"market", "domestic_list", "importer_named", "import_label", "import_declaration", "importer_table"}
STRENGTH = re.compile(r"\(\s*\d+(?:[.,]\d+)?\s*%\s*\)")
# Only names count. Dates, label codes and multi-year listings require a reviewer.
AMBIGUOUS = re.compile(r"(?:\b(?:lot|l|batch|bottled|est|since)\s*[-.#:]?\s*|[A-Za-z]\s*[-#])"
                       r"(?:19|20)\d\d|(?:19|20)\d{2}[-./]\d|\d[-./](?:19|20)\d\d"
                       r"|(?:19|20)\d\d(?:년)?\s*(?:기념|설립|출시|병입|년산 외)", re.I)
AGE = re.compile(r"\b(\d+)\s*(?:years?(?: old)?|yo|yrs? old)\b", re.I)
GRADE = re.compile(r"junmai(?:dai)?ginj(?:y)?o|준마이(?:다이)?긴죠", re.I)
ORDER = ("same_scope", "parent_only", "other_vintage", "review")

# Narrow grammar for a Korean filing's strength field, including combined volume fields.
_VOLUME = r"\d+(?:[.,]\d+)?m?l"
_FIELD = r"(?:알(?:코올|콜)(?:분|도수|함량)?|에탄올(?:함량)?|주도|도수)"
_HEADING = re.compile(
    rf"^(?:\d+[.)])?(?:(?:내)?용량(?:및|/)(?:{_FIELD}|주정)|"
    rf"{_FIELD}(?:(?:및|/)(?:내)?용량)?|(?:내)?용량:+{_VOLUME}/?{_FIELD})(?=[:(현\d]|$):*"
)
# The label notice can appear before or after the volume. Calories belong to
# the volume, never to the percentage, even when both are parenthesized.
_NOTICE = (r"(?:(?:(?:현품|제품|상표)에?)?별도표[기시]|"
           r"(?:현품|상표|라벨)(?:에?표기)?참조|상표에표기)(?:[:,-]|>>>?)?")
_SERVING = rf"{_VOLUME}(?:\(\d+(?:[.,]\d+)?kcal\))?"
_SINGLE = re.compile(
    rf"(?:{_NOTICE})?\(?(?:{_SERVING}[/,]?(?:{_NOTICE})?\(?)?"
    rf"(\d{{1,2}}(?:[.,]\d{{1,2}})?)(?:%(?:vol)?|도|°)\)?(?:(?:[/,]|및){_SERVING})?\)?"
)
_MORE_STRENGTH = re.compile(
    rf"^[,/~(]*(?:{_SERVING}[/,]?)?(?:{_NOTICE})?\(?\d+(?:[.,]\d+)?(?:%|도|°)"
)


def label_strength(body: str | None) -> float | None:
    """Read a single explicit ABV on a Korean import label for release-level review."""
    values = set()
    volume_only = continued_strength = False
    for raw in unicodedata.normalize("NFKC", body or "").splitlines():
        line = "".join(raw.lower().split())
        if volume_only:
            line = line.removeprefix("및")
        volume_only = bool(re.fullmatch(rf"(?:내)?용량:+{_VOLUME}", line))
        heading = _HEADING.match(line)
        if heading:
            value_text = line[heading.end():]
            if "용량" in heading[0] and re.fullmatch(_SERVING, value_text):
                continued_strength = True
                continue
        elif continued_strength:
            value_text = line
        elif values and _MORE_STRENGTH.search(line):
            # A later size or release may carry a different strength on its own line.
            return None
        else:
            continue
        continued_strength = False
        match = _SINGLE.fullmatch(value_text)
        if not match or re.search(r"\d\s+\d", raw) or line.count("(") != line.count(")"):
            return None
        values.add(float(match[1].replace(",", ".")))
    if continued_strength or len(values) != 1:
        return None
    value = values.pop()
    return value if 0 < value < 100 else None


def evidence_rows(observations, extras, excluded=()):
    for ref, row in observations.items():
        source = CHANNELS.get(ref.split("-", 1)[0])
        if (source and "korea_sale_seen" in row.get("fields", ())
                and ref not in excluded and row.get("is_cross_border_shopping") is not True):
            yield dict(row, channel=source)
    for row in extras:
        if row["channel"] not in LISTS:
            raise ValueError("Unknown domestic evidence channel")
        if row["ref"] in observations:
            original = observations[row["ref"]]
            if row["channel"] != "importer_named" or not row["ref"].startswith("I-") or any(
                original.get(k) != row.get(k) for k in ("name_ko", "name_en", "category", "country")
            ):
                raise ValueError("Evidence reference conflicts with discovery")
        if row["ref"] not in excluded and row.get("is_cross_border_shopping") is not True:
            yield row


def excluded_market_refs(folder, sources, previous=()):
    """Bind an overseas-only finding to the observed offer, not every bottle with this name."""
    checks = {}
    for part in [*previous, folder]:
        path = part / "market_checks.jsonl"
        if not path.is_file():
            continue
        for ref, check in index(read([path])).items():
            if part == folder or ref in sources:
                checks[ref] = check
    blocked = set()
    for ref, check in checks.items():
        if not ref.startswith("M-") or ref not in sources or check.get("identity") != detail_identity(sources[ref]):
            raise ValueError("Market offer changed, refresh its domestic status")
        if type(check.get("is_cross_border_shopping")) is not bool:
            raise ValueError("Invalid market channel")
        if check["is_cross_border_shopping"]:
            blocked.add(ref)
    return blocked


def labels(row):
    return [row.get(k) for k in ("name_en", "name_ko", "listed_name") if row.get(k)]


def scope(row):
    year = row.get("vintage_year")
    if row.get("channel") == "importer_named":
        return None, False
    if row["category"] != "wine":
        return None, bool(year)
    years = {int(y) for s in labels(row) for y in YEAR.findall(s)}
    if year is not None:
        if type(year) is not int or not YEAR.fullmatch(str(year)):
            return None, True
        years.add(year)
    # A short option cannot establish a vintage or override the only full year.
    if len(years) > 1 or any(AMBIGUOUS.search(s) or (years and SHORT_VINTAGE.search(s)) for s in labels(row)):
        return None, True
    # A declaration may end with a bottling code such as (LOT:PL2022).
    # Do not promote a year embedded in a code to a dated release.
    if (row.get("filing_type") or row.get("channel") in {"import_label", "import_declaration"}):
        if any(re.search(r"[A-Za-z](?:19|20)\d{2}(?!\d)", s) for s in labels(row)):
            return None, True
    if year and not any(str(year) in s for s in labels(row)) and row.get("channel") == "domestic_list":
        return None, True
    return next(iter(years), None), False


def vintage_title_match(source, listing):
    """Return the languages showing the vintage on an otherwise exact pair of titles.

    This checks only the listing. Producer, parent, appellation and cuvée still
    need separate checks. Keep edition numbers and other product qualifiers.
    """
    year = source.get("vintage_year")
    if (not year or source["category"] != "wine" or listing["category"] != "wine"
            or listing.get("channel") not in {"market", "domestic_list"}
            or scope(listing) != (year, False) or scope(source) != (year, False)
            or source.get("issues") or listing.get("issues") or listing.get("is_cross_border_shopping") is True):
        return []
    marked = []
    for lang, script in (("en", "[a-z]"), ("ko", "[가-힣]")):
        original = (source.get("name_" + lang) or "").strip()
        title = (listing.get("name_" + lang) or "").strip()
        if (not re.search(script, fold(original)) or YEAR.search(original)
                or PACK.search(title) or PACK.search(original)):
            return []
        if YEAR.search(title):
            # An interior number, lot, date or release name requires review.
            if len(YEAR.findall(title)) != 1:
                return []
            cleaned = re.sub(rf"^{year}\s+|\s+{year}$", "", title)
            if cleaned == title:
                return []
            title = cleaned.strip()
            marked.append(lang)
        volumes = list(VOLUME.finditer(title))
        if volumes:
            if len(volumes) != 1 or volumes[0].end() != len(title):
                return []
            title = title[:volumes[0].start()].strip()
        if (VOLUME.search(original) or key(title) != key(original)
                or original.count("%") != title.count("%")
                or re.findall(r"\d+", title) != re.findall(r"\d+", original)):
            return []
    return marked


def token(text, kind):
    text = STRENGTH.sub(" ", VOLUME.sub(" ", text or ""))
    if kind == "wine":
        text = YEAR.sub(" ", text)
    if kind == "whisky":
        text = AGE.sub(r"\1 yo", fold(text))
        text = re.sub(r"\bcask strength\b", "cs", text)
    return key(text)


def tokens(row):
    return {t for text in labels(row) if len(t := token(text, row["category"])) >= 3}


def numbers(row):
    return {n for s in labels(row) for n in re.findall(r"\d+", token(s, row["category"]))}


def lookup_keys(row):
    for t in tokens(row):
        yield t
        if row["category"] == "sake":
            # Grade omissions may find a possible release, never confirm it.
            short = GRADE.sub("", t)
            if len(short) >= 5:
                yield short


def duplicate_index(snapshot, candidates):
    """Retrieve possible abbreviated catalog names. Never infer an ID from missing words."""
    # Index one distinctive word per incoming name, not every word of the entire catalog.
    by_word = defaultdict(list)
    hits = defaultdict(set)
    for row in candidates:
        parts = set(AGE.sub(r"\1 yo", fold(row.get("name_en"))).split())
        if len(parts) >= 2 and any(len(w) >= 4 for w in parts):
            word = max(parts, key=lambda w: (len(w), w))
            by_word[row["category"], row.get("country"), word].append((row["ref"], parts))
    for r in snapshot:
        if r[3]:
            continue
        for text in [r[6], *(r[9] or [])]:
            parts = set(AGE.sub(r"\1 yo", fold(text)).split())
            for word in parts:
                for ref, short in by_word.get((r[1], r[7], word), ()):
                    if short <= parts and len(parts) - len(short) <= 4:
                        hits[ref].add(r[0])
    return hits


def assess(source, evidence, task, catalog):
    issues = set(source.get("issues", [])) | set(evidence.get("issues", []))
    if evidence.get("channel") == "importer_table" and (
        task["route"] != "new_vintage" or not task.get("parent_id")
        or evidence.get("prior_ids") != [task["parent_id"]]
        or not evidence.get("table_basis")
    ):
        issues.add("prior_link")
    if source["category"] != evidence["category"] or source["category"] == "unclassified":
        issues.add("category")
    if source.get("country") and evidence.get("country") and source["country"] != evidence["country"]:
        issues.add("country")
    if any(PACK.search(s) for s in labels(source) + labels(evidence)):
        issues.add("packaging")
    if not (tokens(source) & tokens(evidence)):
        issues.add("grade_or_release")
    for lang in ("name_en", "name_ko"):
        a, b = source.get(lang), evidence.get(lang)
        if a and b and token(a, source["category"]) != token(b, evidence["category"]):
            issues.add("name_conflict")
    if maker_conflict(source, evidence):
        issues.add("producer")
    if strength_conflict(source, evidence):
        issues.add("abv")
    for field in ("style_key", "release"):
        a, b = source.get(field), evidence.get(field)
        if a is not None and b is not None and a != b:
            issues.add(field)
    resolved = task.get("merged_ids", {})
    ids = (resolved.get(i, i) for i in evidence.get("prior_ids", []))
    prior = {catalog.get(i, {}).get("parent_id") or i for i in ids}
    if prior and prior != set(task["catalog_ids"]):
        issues.add("prior_link")
    if task["route"] == "review" or task.get("unavailable_refs"):
        issues.add("identity")
    year, ambiguous = scope(evidence)
    if scope(source) != (task["vintage_year"], False) or ambiguous:
        issues.add("ambiguous_year")
    if source["category"] != "wine" and numbers(source) != numbers(evidence):
        issues.add("release_numbers")
    if issues:
        return "review", sorted(issues)
    if task["vintage_year"] is not None and year != task["vintage_year"]:
        return ("parent_only" if year is None else "other_vintage"), []
    return "same_scope", []


def feed(ref):
    # An import label and the corresponding declaration can describe the same filing.
    prefix = ref.partition("-")[0]
    return "L" if prefix == "F" else prefix


def same_feed(sources, listing):
    # A re-import may have a different reference prefix from the original list.
    origin = listing.get("feed_id")
    return any(feed(s["ref"]) == feed(listing["ref"]) or
               (origin and origin == s.get("feed_id")) for s in sources)


def connect(task, observations, evidence, by_name, catalog, possible):
    sources = [observations[ref] for ref in task["refs"]]
    duplicates = sorted({iid for ref in task["refs"] for iid in possible.get(ref, ())})
    matches = defaultdict(list)
    for source in sources:
        for ref in set().union(*(by_name.get(k, ()) for k in lookup_keys(source))):
            item = evidence[ref]
            if item.get("channel") == "importer_table" and (
                task["route"] != "new_vintage" or item["vintage_year"] != task["vintage_year"]
                or item["prior_ids"] != [task.get("parent_id")]
            ):
                continue
            matches[ref].append(source)
    links = []
    for ref in sorted(set(matches) | (set(task["refs"]) & evidence.keys())):
        row = evidence[ref]
        own = ref in task["refs"]
        # A second row in the same list is not independent corroboration.
        shared = same_feed(sources, row)
        checks = [assess(s, row, task, catalog) for s in matches[ref] if not own or s["ref"] == ref]
        bucket, issues = min(checks, key=lambda c: (ORDER.index(c[0]), c[1])) if checks else (
            "review", ["missing_key"])
        links.append(dict(ref=ref, channel=row["channel"], scope=bucket, issues=issues,
                          evidence_year=scope(row)[0],
                          origin="self" if own else "same_feed" if shared else "other"))
    target = catalog.get(task.get("target_id"), {})
    parent = catalog.get(task.get("parent_id") or target.get("parent_id"), {})
    direct = [x for x in links if x["scope"] == "same_scope"]
    if task["route"] == "review" or task.get("unavailable_refs") or duplicates:
        state = "identity_review"
    elif target.get("seen"):
        state = "already_seen"
    elif any(x["origin"] == "other" for x in direct):
        state = "independent"
    elif direct:
        state = "source_only"
    elif any(x["scope"] == "review" for x in links):
        state = "review"
    elif links or parent.get("seen"):
        state = "other_scope"
    else:
        state = "unknown"
    basis = stable_database_uuid("domestic_review", canonical_json([
        task["basis"], sources, task.get("unavailable_refs", []), duplicates, target, parent, links,
        [evidence[x["ref"]] for x in links],
    ]))
    return dict(candidate_id=task["candidate_id"], basis=basis, identity_basis=task["basis"],
                category=task["category"], route=task["route"], target_id=task["target_id"],
                parent_id=task["parent_id"], vintage_year=task["vintage_year"],
                parent_seen=bool(parent.get("seen")), possible_ids=duplicates, state=state, links=links)


def alternate_titles(row, task, sources, evidence, catalog, titles, year_index):
    """Recheck same-year listings, keeping the original parent-only evidence intact."""
    year = row["vintage_year"]
    if (row["state"] != "other_scope" or row["category"] != "wine" or not year
            or row["route"] not in ("new_product", "new_vintage")):
        return
    original = [sources[ref] for ref in task["refs"]]
    names = [name for source in original for name in labels(source)]
    names.extend(titles.get(row["parent_id"], ()))
    hits = year_index.find(year, names)
    hits.difference_update(link["ref"] for link in row["links"])
    if not hits:
        return
    for ref in sorted(hits):
        listing = evidence[ref]
        if listing.get("channel") == "importer_table":
            continue
        checks = [assess(source, listing, task, catalog) for source in original]
        _, issues = min(checks, key=lambda check: (len(check[1]), check[1]))
        shared = same_feed(original, listing)
        row["links"].append(dict(ref=ref, channel=listing["channel"], scope="review",
                                 issues=issues, evidence_year=scope(listing)[0], alternate=True,
                                 origin="same_feed" if shared else "other"))
    row["basis"] = stable_database_uuid("wine_scope", canonical_json([
        row["basis"], row["links"], [evidence[ref] for ref in sorted(hits)],
    ]))


def scope_hold(row, task):
    """Summarize a search with no same-year lead. A changed source invalidates the hold."""
    year = row["vintage_year"]
    if (row["state"] != "other_scope" or row["route"] != "new_vintage" or not year
            or row["category"] != "wine" or not row["parent_seen"]
            or any(link["scope"] not in ("other_vintage", "parent_only") for link in row["links"])):
        return None
    years = sorted({link["evidence_year"] for link in row["links"] if link["scope"] == "other_vintage"})
    if years:
        reason, note = "other_vintage", f"국내 명칭에서 확인한 연도는 {', '.join(map(str, years))}년이다."
    elif row["links"]:
        reason, note = "undated_listing", "국내 자료는 연도가 없는 상품까지만 확인된다."
    else:
        reason, note = "parent_history_only", "부모 상품의 기존 국내 이력만 확인된다."
    return dict(candidate_id=row["candidate_id"], basis=row["basis"], field="korea_sale_seen",
                parent_id=row["parent_id"], target_id=None, vintage_year=year,
                input_ref=task["refs"][0], checked_refs=[link["ref"] for link in row["links"]],
                method="scope_hold", result="deferred", reason_key=reason,
                reason=f"{note} {year}년 출시분의 국내 이력은 미확인이다.",
                next_evidence=f"같은 생산자·와인·{year}년을 함께 명시한 국내 단품명 또는 수입 라벨")


def reviews(folders):
    decisions = {}
    for folder in folders:
        for r in read(sorted(folder.glob("out_*.jsonl"))):
            if r["field"] != "korea_sale_seen" or not r.get("reason") or r["result"] not in ("confirmed", "deferred"):
                raise ValueError("Invalid domestic decision")
            if r["result"] == "deferred" and not (r.get("reason_key") and r.get("next_evidence")):
                raise ValueError("Missing deferral reason or next evidence")
            k = r["candidate_id"], r["basis"]
            if decisions.setdefault(k, r) != r:
                raise ValueError("Conflicting domestic decisions")
    return decisions


def reviewed_title(row, decision, link, listing):
    if (decision.get("method") != "vintage_review" or link["origin"] != "other"
            or decision.get("resolved_issues") != link["issues"] or listing.get("issues")
            or row["state"] not in ("other_scope", "review", "identity_review", "unknown")
            or not row["vintage_year"]
            or link["evidence_year"] != row["vintage_year"]
            or scope(listing) != (row["vintage_year"], False)
            or not any(str(row["vintage_year"]) in s for s in labels(listing))):
        return False
    permitted = {"name_conflict", "grade_or_release"}
    if link["channel"] == "import_label":
        permitted.add("producer")
    # A size or outer carton may accompany a reviewed single bottle.
    unit = r"\bmagnum\b|\(deluxe box\)"
    if any(re.search(unit, s, re.I) for s in labels(listing)) and not any(
            PACK.search(re.sub(unit, "", s, flags=re.I)) for s in labels(listing)):
        permitted.add("packaging")
    return set(link["issues"]) <= permitted


def detail_identity(source):
    fields = ("category", "country", "name_en", "name_ko", "producer_en", "producer_ko",
              "style_key", "vintage_year", "abv", "release")
    values = [source.get(k) for k in fields] + listing_strength_key(source)
    return stable_database_uuid("detail_identity", canonical_json(values))


def importer_table_rows(originals, evidence, pages, candidates):
    """Expand only explicit importer table years for the same reviewed parent.

    The original record may display a different vintage. Do not transfer its
    strength, blend or other release-specific attributes to the year rows.
    """
    wanted = defaultdict(set)
    for task in candidates:
        if (task["route"] == "new_vintage" and task["category"] == "wine"
                and task.get("parent_id") and not task.get("issues") and not task.get("unavailable_refs")):
            wanted[task["parent_id"]].add(task["vintage_year"])
    for ref, page in pages.items():
        source, record = originals.get(ref), evidence.get(ref)
        if (not source or not record or not ref.startswith("I-") or page.get("ref") != ref
                or source.get("ref") != ref or record.get("ref") != ref
                or record.get("channel") != "importer_named" or page.get("status") != "read"
                or page.get("importer_named") is not True or source.get("category") != "wine"
                or not source.get("country") or not source.get("name_en") or not source.get("name_ko")
                or not makers(source) or source.get("issues") or record.get("issues")
                or len(source.get("prior_ids", [])) != 1 or source["prior_ids"] != record.get("prior_ids")
                or page.get("identity") != detail_identity(source)
                or detail_identity(record) != detail_identity(dict(source, vintage_year=None))):
            continue
        parent = source["prior_ids"][0]
        for year in sorted(wanted.get(parent, set())):
            if (type(year) is not int or not YEAR.fullmatch(str(year))
                    or year not in page.get("listed_vintages", [])):
                continue
            item = {k: source.get(k) for k in ("category", "country", "producer_en", "producer_ko",
                                                "name_en", "name_ko", "style_key", "prior_ids")}
            item.update(ref=f"{ref}#{year}", channel="importer_table", vintage_year=year,
                        table_basis=stable_database_uuid("importer_table", canonical_json([page, year])))
            if scope(item) == (year, False):
                yield item


def importer_year_review(row, task, sources, pages):
    """Confirm a listed vintage in the domestic feed, leaving bottle identity for review."""
    year = row["vintage_year"]
    if (task["route"] != "new_vintage" or not year or task["category"] != "wine"
            or task.get("issues") or task.get("unavailable_refs")):
        return None
    hits = []
    for ref in task["refs"]:
        source, page = sources[ref], pages.get(ref)
        if (page and page.get("status") == "read" and page.get("importer_named") is True
                and ref.startswith("I-") and source.get("category") == "wine"
                and source.get("country") and makers(source) and not source.get("issues")
                and source.get("name_en") and source.get("name_ko")
                and page["ref"] == ref and page.get("identity") == detail_identity(source)
                and year in page.get("listed_vintages", []) and scope(source) == (year, False)):
            hits.append(ref)
    if not hits:
        return None
    ref = sorted(hits)[0]
    basis = stable_database_uuid("domestic_importer_year", canonical_json([
        row["basis"], [pages[k] for k in sorted(hits)]]))
    return dict(candidate_id=row["candidate_id"], basis=basis, input_ref=ref, evidence_ref=ref,
                checked_refs=sorted(hits), field="korea_sale_seen", method="importer_vintage",
                result="confirmed", target_id=None, parent_id=row["parent_id"], vintage_year=year,
                registration_approved=False,
                reason=f"한영명·생산자·국가·색상 일치. 수입사 기재와 {year}년 유통 표의 해당 행 확인. "
                       "같은 자료의 단품 이력이며 카탈로그 부모와 출시 구분은 별도 검수한다.")


def extend_search(row, task, sources, evidence, catalog, titles, search, details):
    """Recheck an unresolved candidate without treating a similar title as a match."""
    original = [sources[ref] for ref in task["refs"]]
    extra = []
    for source in original:
        detail = details.get(source["ref"])
        if detail and detail.get("identity") == detail_identity(source):
            # Identity is already represented in the discovery basis.
            extra.append({k: v for k, v in detail.items() if k != "identity"})
    linked = {m["ref"] for m in row["links"]}
    hits = set()
    if row["category"] == "wine":
        names = [s for source in original for s in labels(source)]
        names.extend(titles.get(row["parent_id"], ()))
        hits = search.find(row["vintage_year"] or -1, names) - linked
        for ref in sorted(hits):
            listing = evidence[ref]
            checks = [assess(source, listing, task, catalog) for source in original]
            _, issues = min(checks, key=lambda item: (len(item[1]), item[1]))
            row["links"].append(dict(ref=ref, channel=listing["channel"], scope="review",
                                     issues=issues, alternate=True, evidence_year=scope(listing)[0],
                                     origin="same_feed" if same_feed(original, listing) else "other"))
        for detail in extra:
            ref = detail["ref"]
            if detail["status"] == "read" and detail.get("importer_named") and ref not in linked:
                row["links"].append(dict(ref=ref, channel="importer_named", issues=[], origin="self",
                                         evidence_year=None, scope="parent_only" if row["vintage_year"]
                                         else "same_scope"))
    for source in original:
        if (source["ref"].startswith("T-") and source["category"] == "korean_traditional"
                and source.get("country") == "KR" and source.get("producer_ko") and source.get("filing_type")
                and source.get("name_ko") and not source.get("issues") and not row["vintage_year"]):
            row["links"].append(dict(ref=source["ref"], channel="domestic_registry", scope="same_scope",
                                     issues=[], origin="self", evidence_year=None))
    row["basis"] = stable_database_uuid("domestic_followup", canonical_json([
        row["basis"], extra, row["links"], [evidence[k] for k in sorted(hits)],
    ]))


def cleared_duplicates(row, task, decision):
    return (not row.get("possible_ids") or
            (decision.get("checked_ids") == row["possible_ids"] and
             task.get("distinct_from") == row["possible_ids"]))


def reviewed_product(row, decision, link, listing):
    if (row["route"] != "new_product" or row["category"] != "wine"
            or link["origin"] != "other" or decision.get("method") != "product_review"
            or decision.get("resolved_issues") != link["issues"] or listing.get("prior_ids")
            or listing.get("issues") or scope(listing)[1]):
        return False
    return set(link["issues"]) <= {"name_conflict", "grade_or_release"}


def product_listing(row, task):
    if (row["route"] == "new_product" and row["state"] in ("other_scope", "review", "unknown", "identity_review")
            and row["category"] == "wine" and row["vintage_year"] and len(task["refs"]) == 1):
        for link in row["links"]:
            if (link["ref"] == task["refs"][0] and link["scope"] == "parent_only"
                    and link["origin"] == "self" and link["channel"] == "importer_named"):
                return link["ref"]
    return None


def apply_review(row, task, decisions, evidence=None):
    decision = decisions.get((row["candidate_id"], row["basis"]), {})
    row["result"] = decision.get("result")
    row["addition_review"] = False
    if decision.get("method") == "scope_hold" and decision != scope_hold(row, task):
        raise ValueError("Cannot replay a vintage hold against different evidence")
    product = decision.get("product_review")
    distinct = cleared_duplicates(row, task, decision)
    if product and product["result"] == "confirmed":
        ref = product["evidence_ref"]
        link = next((m for m in row["links"] if m["ref"] == ref), None)
        own = ref and ref == product_listing(row, task) and decision.get("input_ref") == ref
        separate = (row["vintage_year"] and link and evidence and ref in evidence
                    and reviewed_product(row, decision, link, evidence[ref]))
        if (not (own or separate) or product.get("vintage_year") is not None
                or decision.get("input_ref") not in task["refs"] or not product.get("reason")
                or any(decision.get(k) != row[k] for k in ("parent_id", "vintage_year", "target_id"))):
            raise ValueError("Product review needs its own undated importer evidence")
        row["product_evidence"] = ref
        if (distinct and task.get("product_identity") == "inputs.jsonl#" + decision["input_ref"]
                and row["result"] == "deferred" and not task.get("unavailable_refs")):
            row["product_addition_review"] = True
    if row["result"] != "confirmed":
        return
    ref = decision.get("evidence_ref")
    link = next((x for x in row["links"] if x["ref"] == ref), None)
    # A reviewer can resolve name/transliteration and legal-entity differences.
    resolved = bool(link and link["channel"] == "import_label" and link["scope"] == "review"
                    and set(link["issues"]) <= {"producer", "name_conflict"}
                    and link["evidence_year"] == row["vintage_year"]
                    and decision.get("resolved_issues") == link["issues"])
    if link and (link.get("alternate") or decision.get("method") in ("product_review", "vintage_review")):
        resolved = evidence and ref in evidence and (
            reviewed_title(row, decision, link, evidence[ref]) if row["vintage_year"]
            else reviewed_product(row, decision, link, evidence[ref]))
    if (not link or (link["scope"] != "same_scope" and not resolved)
            or (row["state"] == "identity_review" and not (
                row["route"] == "new_product" and row["possible_ids"]
                and decision.get("checked_ids") == row["possible_ids"] and not task.get("unavailable_refs")))
            or decision.get("input_ref") not in task["refs"]
            or any(decision.get(k) != row[k] for k in ("parent_id", "vintage_year", "target_id"))):
        raise ValueError("Domestic review needs a matching release and evidence")
    row["domestic_evidence"] = ref
    if (distinct and task.get("identity_evidence") and task["previous_result"] == "confirmed"
            and task["route"] in ("new_product", "new_vintage") and not task.get("unavailable_refs")):
        row["identity_evidence"] = task["identity_evidence"]
        row["addition_review"] = True


def run(job, discovery, research, previous=(), wine_scope=False, scope_holds=None, *, extras=None):
    if scope_holds and (not re.fullmatch(r"out_[0-9]+\.jsonl", scope_holds) or (job / scope_holds).exists()):
        raise ValueError("Choose an unused out_N.jsonl for scope holds")
    sources = index(read([discovery / "inputs.jsonl"]))
    excluded = excluded_market_refs(job, sources, previous)
    if extras is None:
        extras = read([job / "inputs.jsonl"])
    evidence = index(evidence_rows(sources, extras, excluded))
    by_name = defaultdict(set)
    for ref, row in evidence.items():
        for token_key in lookup_keys(row):
            by_name[token_key].add(ref)
    catalog, titles = {}, {}
    snapshots = sorted(research.glob("snapshot_*.jsonl"))
    candidates = (sources[ref] for t in read([discovery / "discovery.jsonl"])
                  if t["route"] == "new_product" for ref in t["refs"])
    possible = duplicate_index(read(snapshots), candidates)
    vintages = set()
    for r in read(snapshots):
        if r[0] in catalog:
            raise ValueError("Duplicate catalog ID")
        catalog[r[0]] = dict(id=r[0], parent_id=r[3], year=r[4], seen=r[10], category=r[1])
        if r[3]:
            vintages.add((r[3], r[4]))
        elif r[1] == "wine":
            titles[r[0]] = [r[5], r[6], *(r[9] or [])]
    if not catalog:
        raise ValueError("Missing catalog snapshot")
    decisions = reviews([*previous, job])
    followup, details, registration, pages = set(), {}, {}, {}
    for folder in [*previous, job]:
        if (folder / "followup.jsonl").is_file():
            followup.update(r["candidate_id"] for r in read([folder / "followup.jsonl"]))
        if (folder / "details.jsonl").is_file():
            details.update(index(read([folder / "details.jsonl"])))
        if (folder / "vintage_rows.jsonl").is_file():
            pages.update(index(read([folder / "vintage_rows.jsonl"])))
        if (folder / "registration.jsonl").is_file():
            for check in read([folder / "registration.jsonl"]):
                if check["result"] not in ("confirmed", "deferred") or not check.get("reason"):
                    raise ValueError("Invalid registration check")
                if check["result"] == "deferred" and not (check.get("reason_key") and check.get("next_evidence")):
                    raise ValueError("Missing registration hold reason")
                registration[check["candidate_id"], check["basis"]] = check
    if followup:
        search = VintageIndex((scope(e)[0] or -1, ref, labels(e)) for ref, e in evidence.items()
                              if e["category"] == "wine" and e["channel"] != "importer_named" and not scope(e)[1])
    wine_scope = scope_holds or wine_scope or any(r.get("method") in ("scope_hold", "vintage_review")
                                                  for r in decisions.values())
    if wine_scope:
        year_index = VintageIndex((scope(e)[0], ref, labels(e)) for ref, e in evidence.items()
                                  if e["category"] == "wine")
    counts = Counter()
    seen, refs = set(), set()
    holds = []
    confirmed = {}

    def tasks():
        for task in read([discovery / "discovery.jsonl"]):
            cid = task["candidate_id"]
            if (cid in seen or refs.intersection(task["refs"]) or not task["refs"]
                    or len(set(task["refs"])) != len(task["refs"])):
                raise ValueError("Duplicate or missing discovery record")
            seen.add(cid)
            refs.update(task["refs"])
            for iid in task["catalog_ids"] + [task.get("target_id"), task.get("parent_id")]:
                if iid and iid not in catalog:
                    raise ValueError("Incompatible snapshot")
            target = catalog.get(task.get("target_id"))
            if target and (target["year"] != task["vintage_year"] or target["category"] != task["category"]):
                raise ValueError("Incompatible target")
            if task["route"] == "new_vintage":
                parent = catalog[task["parent_id"]]
                if (parent["category"] != "wine" or parent["parent_id"] or not task["vintage_year"]
                        or (parent["id"], task["vintage_year"]) in vintages):
                    raise ValueError("Rebuild discovery against this vintage snapshot")
            row = connect(task, sources, evidence, by_name, catalog, possible)
            if wine_scope:
                alternate_titles(row, task, sources, evidence, catalog, titles, year_index)
            if cid in followup and row["route"].startswith("new_"):
                extend_search(row, task, sources, evidence, catalog, titles, search, details)
            if scope_holds and (cid, row["basis"]) not in decisions and (hold := scope_hold(row, task)):
                holds.append(hold)
                decisions[cid, row["basis"]] = hold
            prior = decisions.get((cid, row["basis"]), {})
            listing = importer_year_review(row, task, sources, pages) if pages else None
            if listing and prior.get("result") != "confirmed":
                row.update(basis=listing["basis"], result="confirmed", addition_review=False,
                           domestic_evidence=listing["evidence_ref"], importer_review=listing)
                if prior:
                    row["previous_basis"] = prior["basis"]
                reviewed = decisions.get((cid, listing["basis"]))
                if reviewed:
                    if reviewed["result"] == "deferred":
                        row.update(result="deferred")
                        row.pop("domestic_evidence")
                    else:
                        apply_review(row, task, decisions, evidence)
            else:
                apply_review(row, task, decisions, evidence)
            check = registration.get((cid, row["basis"]))
            if check and check["result"] == "deferred":
                row["registration_hold"] = check["reason_key"]
                row["addition_review"] = False
                row.pop("product_addition_review", None)
            decision = decisions.get((cid, row["basis"]), {})
            if row.get("domestic_evidence") and row["vintage_year"]:
                ref = row["domestic_evidence"]
                if confirmed.setdefault(ref, cid) != cid:
                    raise ValueError("One listing cannot confirm multiple vintage candidates")
            if decision.get("method") == "vintage_title_match":
                listing = row.get("domestic_evidence")
                source = decision.get("input_ref")
                if (row["route"] != "new_vintage" or row["state"] != "independent"
                        or task["refs"] != [source] or not listing
                        or not any(m["ref"] == listing and m["origin"] == "other" for m in row["links"])
                        or any(m["scope"] == "review" for m in row["links"])
                        or not vintage_title_match(sources[source], evidence[listing])):
                    raise ValueError("Cannot replay automatic vintage match")
            counts[row["route"], row["state"]] += 1
            yield row
        if sources.keys() != refs:
            raise ValueError("Incomplete discovery inputs")

    save(job / "domestic.jsonl", tasks())
    if scope_holds:
        save(job / scope_holds, holds)
    # Keep the short work list separate from all unchanged and unresolved evidence.
    priority = {"independent": 1, "source_only": 2}
    # A newly detected identity conflict must not make an open identity review
    # disappear from a resumed domestic queue. Prior evidence is a pointer only.
    open_identity = {}
    for folder in previous:
        if (folder / "queue.jsonl").is_file():
            open_identity = {entry["candidate_id"]: entry for entry in read([folder / "queue.jsonl"])
                             if entry["action"] == "identity_review"}
    queue = []
    distinct = {}
    for row, task in zip(read([job / "domestic.jsonl"]), read([discovery / "discovery.jsonl"]), strict=True):
        if row["candidate_id"] != task["candidate_id"]:
            raise ValueError("Discovery changed during matching")
        # Domestic confirmation can survive a change in the identity review.
        # Do not lose the candidate when only the domestic work was replayed.
        pending_identity = (row["result"] == "confirmed" and row["route"].startswith("new_")
                            and not row.get("registration_hold")
                            and not row["addition_review"] and (not task.get("previous_result")
                                                               or "importer_review" in row))
        old = open_identity.get(row["candidate_id"])
        if (old and task["route"] == "review" and task["issues"] and old["refs"] == task["refs"]
                and old["category"] == task["category"] and old["vintage_year"] == task["vintage_year"]
                and old.get("parent_id") in task["catalog_ids"] and not row["result"]):
            source = sources[task["refs"][0]]
            queue.append(dict(old, basis=row["basis"], name=source.get("name_en") or source.get("name_ko"),
                              route="review", target_id=None, evidence=[], issues=task["issues"],
                              previous_basis=old.get("previous_basis", old["basis"])))
            continue
        product_only = row.get("product_addition_review")
        if (product_only or row["addition_review"]) and task.get("distinct_from"):
            decision = decisions.get((row["candidate_id"], row["basis"]), {})
            distinct[row["candidate_id"]] = set(task["distinct_from"]).intersection(decision.get("checked_ids", []))
        alternate = not row["result"] and any(link.get("alternate") for link in row["links"])
        product_ref = product_listing(row, task) if wine_scope and not row["result"] else None
        recheck = row["candidate_id"] in followup and not row["result"]
        if product_only or alternate or product_ref or recheck or row["addition_review"] or pending_identity or (
                row["result"] is None and row["state"] in priority):
            source = sources[task["refs"][0]]
            # Archived runs without feed IDs keep their original evidence lists.
            independent_only = row["state"] == "independent" and any(
                sources[ref].get("feed_id") for ref in task["refs"])
            if product_only:
                queue.append(dict(candidate_id=row["candidate_id"], basis=row["basis"], route="new_product",
                                  category="wine", refs=task["refs"], vintage_year=None, parent_id=None,
                                  target_id=None, action="addition_review", scope="product",
                                  name=source.get("name_en") or source.get("name_ko"),
                                  evidence=[row["product_evidence"]]))
                continue
            queue.append(dict(candidate_id=row["candidate_id"], basis=row["basis"],
                              route=row["route"], category=row["category"],
                              refs=task["refs"], vintage_year=row["vintage_year"],
                              name=source.get("name_en") or source.get("name_ko"),
                              parent_id=row["parent_id"], target_id=row["target_id"],
                              action=("addition_review" if row["addition_review"] else
                                      "identity_review" if pending_identity else
                                      "vintage_review" if alternate else
                                      "product_review" if product_ref else row["state"]),
                              evidence=[row["domestic_evidence"]] if row["result"] == "confirmed" else
                              [m["ref"] for m in row["links"]
                               if (not independent_only or m["origin"] == "other")
                               and (m["scope"] == "same_scope" or m.get("alternate") or m["ref"] == product_ref)]))
    name_holds = prepare_names(queue, sources, registration, titles, read(snapshots), distinct)
    if name_holds:
        # Preserve the domestic result and evidence. Only the proposed registration needs rechecking.
        def with_holds():
            for row in read([job / "domestic.jsonl"]):
                if reason := name_holds.get(row["candidate_id"]):
                    row.update(registration_hold=reason, addition_review=False)
                    row.pop("product_addition_review", None)
                yield row
        save(job / "domestic.jsonl", with_holds())
    save(job / "queue.jsonl", sorted(queue, key=lambda r: (
        -1 if r["action"] == "addition_review" else priority.get(r["action"], 0),
        r["route"] == "existing", r["category"], r["candidate_id"])))
    for label, n in sorted(counts.items()):
        print(*label, n)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("job", "discovery", "research"):
        parser.add_argument("--" + name, type=Path, required=True)
    parser.add_argument("--previous", type=Path, action="append", default=[])
    parser.add_argument("--wine-scope", action="store_true", help="Search same-year alternate titles with RapidFuzz")
    parser.add_argument("--scope-holds", metavar="out_N.jsonl", help="Record new missing-year holds after title search")
    run(**vars(parser.parse_args()))
