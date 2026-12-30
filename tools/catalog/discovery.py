"""Compare incoming product listings to the whole catalog, independently of gaps.

Use the saved identity snapshot and work queue from the same collection. Results
route evidence to reviewers. No row here is an insert, a merge or a sale flag.
"""
from __future__ import annotations

import argparse
import json
import re
from collections import Counter, defaultdict
from functools import lru_cache
from pathlib import Path

from tools.catalog.merge_history import read_merges, successor
from tools.catalog.normalization.abv import listing_strength_key, strength_conflict
from tools.catalog.support import read_json, canonical_json, stable_database_uuid
from tools.label_bench.match.fold import fold

YEAR = re.compile(r"(?<!\d)(?:19|20)\d{2}(?!\d)")
# A short vintage option is a review cue, never proof of a particular century.
SHORT_VINTAGE = re.compile(r"(?<!\d)\d{2}\s*빈(?:티지|(?=$|[\s,./&~\]\)]))")
VOLUME = re.compile(r"(?<![\d.])\d+(?:[.,]\d+)?\s*(?:ml|㎖|cl|l|리터)(?![a-z])", re.I)
# A transliterated cuvée may end in 세트 (e.g. 마르세트). Require a word
# boundary or an explicit packing expression for the Korean suffix.
PACK = re.compile(
    r"\b(?:pack|package|box|gift|set|bundle|magnum|vial)\b|전용잔|패키지|묶음|미니어처|바이알|[+＋]"
    r"|(?:(?<![가-힣])|선물|기획|한정|잔|하이볼|크리스마스|버번|풀|\d+\s*(?:병|종|개|본입))세트"
    r"|\d+\s*병\s*(?:구성|팩)", re.I,
)
KINDS = {"wine", "whisky", "sake", "korean_traditional"}


@lru_cache(maxsize=32768)
def key(text):
    return fold(VOLUME.sub(" ", text or "")).replace(" ", "")


def names(row):
    return [row.get("name_en"), row.get("name_ko"), *(row.get("aliases") or ())]


def makers(row):
    return {x for x in (key(row.get("producer_en")), key(row.get("producer_ko"))) if x}


def maker_conflict(left, right):
    """Compare both supplied names. Never treat a missing translation as disagreement."""
    if not makers(left) or not makers(right):
        return False
    if not makers(left) & makers(right):
        return True
    for lang in ("producer_en", "producer_ko"):
        a, b = key(left.get(lang)), key(right.get(lang))
        if a and b and a != b:
            return True
    return False


def release_markers(text, category):
    """Compare distinguishing qualifiers without treating translation as identity proof."""
    text = VOLUME.sub(" ", text or "")
    if category == "wine":
        text = re.sub(r"(?<!\d)1\s*(?:er|등급)|프[리르]미에\s*크[뤼루]", " ", text, flags=re.I)
        text = re.sub(r"\(\s*\d+(?:[.,]\d+)?\s*%\s*\)|\[\s*L\d+\s*\]", " ", text, flags=re.I)
        text = text.replace("브륏", "브뤼")
        words = r"레드|화이트|로제|브뤼|리저브"
    elif category == "whisky":
        text = text.replace("쉐리", "셰리")
        words = r"셰리|버번|더블|트리플|피티드|배치|싱글\s*캐스크"
    elif category == "sake":
        words = r"준마이|다이긴죠|긴죠|나마|니고리"
    else:
        words = r"생막걸리|살균|오크"
    numbers = re.findall(r"\d+(?:[.,]\d+)?", text)
    return sorted(numbers), sorted(key(word) for word in re.findall(words, text))


def release_conflict(left, right, category):
    a, words_a = release_markers(left, category)
    b, words_b = release_markers(right, category)
    if category == "wine":
        # One translated name can omit a colour or spell a number out.
        return bool((a and b and a != b) or (words_a and words_b and words_a != words_b))
    return a != b or words_a != words_b


def wine_lead(text):
    return re.sub(r"\b(1er|st|ste)\b", lambda m: {"1er": "premier", "st": "saint", "ste": "sainte"}[m[0]], text)


def keys(row):
    """Loose forms find possible duplicates only. Keep numbers and edition words."""
    exact, loose = set(), set()
    producers = makers(row)
    for text in names(row):
        if not text:
            continue
        folded = fold(VOLUME.sub(" ", text))
        name = folded.replace(" ", "")
        if name:
            exact.add(name)
        if row["category"] == "wine":
            folded = YEAR.sub(" ", folded)
            expanded = wine_lead(folded)
            if expanded != folded:
                loose.update(("".join(expanded.split()), "".join(sorted(expanded.split()))))
        words = folded.split()
        loose.update(("".join(words), "".join(sorted(words))))
        loose.add("".join(w for w in words if w not in ("wine", "whisky", "whiskey", "sake", "위스키")))
    for producer in producers:
        for name in exact:
            if name.startswith(producer):
                loose.add(name[len(producer):])
            else:
                loose.add(producer + name)
    return exact, {s for s in loose - exact if len(s) >= 5}


def one_typo(a, b):
    """One substitution, insertion or deletion can block a proposed addition."""
    if len(a) < len(b):
        a, b = b, a
    if len(a) - len(b) > 1 or min(len(a), len(b)) < 7:
        return False
    for i, (left, right) in enumerate(zip(a, b)):
        if left != right:
            return a[i + 1:] == (b[i + 1:] if len(a) == len(b) else b[i:])
    return True


class Catalog:
    def __init__(self, products, merges=None):
        self.merges = merges or {}
        self.by_id = {}
        self.exact = defaultdict(set)
        self.loose = defaultdict(set)
        self.edges = defaultdict(set)
        self.by_maker = defaultdict(set)
        self.vintages = {}
        for row in products:
            iid = row["id"]
            if iid in self.by_id:
                raise ValueError(f"Duplicate catalog ID {iid}")
            self.by_id[iid] = row
            parent = row.get("parent_id") or iid
            if iid == parent:
                for maker in makers(row):
                    self.by_maker[row["category"], row.get("country"), maker].add(iid)
            if row.get("parent_id"):
                slot = parent, row["vintage_year"]
                if row["category"] != "wine" or not slot[1] or slot in self.vintages:
                    raise ValueError(f"Invalid vintage {slot}")
                self.vintages[slot] = iid
            exact, loose = keys(row)
            for name in exact:
                self.exact[name].add(parent)
                if len(name) >= 7:
                    self.edges[name[:4], len(name)].add(name)
                    self.edges[name[-4:], len(name)].add(name)
            for name in loose:
                self.loose[name].add(parent)
        for parent, _ in self.vintages:
            row = self.by_id.get(parent)
            if not row or row.get("parent_id") or row["category"] != "wine":
                raise ValueError(f"Invalid parent {parent}")

    def short_matches(self, row, exact):
        """An abbreviated listing can block creation but cannot identify a release."""
        for maker in makers(row):
            for iid in self.by_maker.get((row["category"], row.get("country"), maker), ()):
                for name in exact:
                    if not name.startswith(maker) or name == maker:
                        continue
                    for full in names(self.by_id[iid]):
                        a, b = sorted((name, key(full)), key=len)
                        if (len(a) > len(maker) and b.startswith(a) and len(b) > len(a)
                                and not (a[-1].isdigit() and b[len(a)].isdigit())):
                            yield iid
                            break

    def listed_matches(self, title):
        # A group may trade under a brand that differs from its legal producer.
        # Require all words, including region, without stripping the producer.
        words = sorted(fold(title).split())
        signature = "".join(words)
        candidates = set(self.exact.get(signature, ())) | self.loose.get(signature, set())
        return {iid for iid in candidates if any(
            sorted(fold(name).split()) == words for name in names(self.by_id[iid]) if name
        )}

    def resolve_prior(self, row):
        resolved = {}
        for old in row.get("prior_ids", ()):
            if old in self.by_id:
                continue
            current = successor(old, self.merges, self.by_id)
            if not current:
                continue
            product = self.by_id[current]
            if (product["category"] == row["category"]
                    and (not row.get("country") or row["country"] == product.get("country"))
                    and (not product.get("parent_id") or product["vintage_year"] == row.get("vintage_year"))):
                resolved[old] = current
        return resolved

    def classify(self, row, exact, loose, *, check_vintage_review=False):
        kind, year = row["category"], row.get("vintage_year")
        country = row.get("country")
        hits = set().union(*(self.exact.get(k, ()) for k in exact))
        issues = set(row.get("issues", ()))
        full = self.listed_matches(row["listed_name"]) if row.get("listed_name") else set()
        if hits and full - hits:
            hits.update(full)
            issues.add("possible_duplicate")
        resolved = self.resolve_prior(row)
        for old in row.get("prior_ids", ()):
            old_id = resolved.get(old, old)
            if old_id not in self.by_id:
                issues.add("retired_id")
            else:
                parent = self.by_id[old_id].get("parent_id") or old_id
                if parent not in hits:
                    issues.add("prior_link")
                    hits.add(parent)
        if not hits:
            for name in exact | loose:
                hits.update(self.exact.get(name, ()))
                hits.update(self.loose.get(name, ()))
            if row.get("check_short_name"):
                # Dropping the maker from a grape name can match hundreds of unrelated wines.
                related = full | set(self.short_matches(row, exact))
                if related:
                    hits = related | {iid for iid in hits if makers(self.by_id[iid]) & makers(row)}
            if not hits and makers(row) and kind in KINDS:
                for name in exact:
                    if len(name) < 7:
                        continue
                    for edge in (name[:4], name[-4:]):
                        for size in range(len(name) - 1, len(name) + 2):
                            for other in self.edges.get((edge, size), ()):
                                if one_typo(name, other):
                                    hits.update(self.exact[other])
            # A native-script list can have zero words in common with
            # the Korean/English catalog. Compare the maker's releases,
            # including different strengths, before declaring a new one.
            if (not hits and kind == "sake" and country == "JP"
                    and any(re.search(r"[ぁ-ヿ㐀-鿿]", name) for name in exact)):
                for maker in makers(row):
                    hits.update(self.by_maker.get((kind, country, maker), ()))
                if hits:
                    issues.add("native_name")
            if hits:
                issues.add("possible_duplicate")
        if kind not in KINDS or (not hits and row.get("category_needs_confirmation")):
            issues.add("category")
        if not country:
            issues.add("country")
        producers = makers(row)
        if not producers:
            issues.add("producer")
        if not exact or exact <= producers:
            issues.add("product_name")
        if row.get("release"):
            issues.add("release_scope")
        if strength_conflict(row):
            issues.add("abv")
        if any(PACK.search(s or "") for s in [*names(row), row.get("listed_name")]):
            issues.add("packaging")
        if kind == "wine":
            years = {int(y) for s in names(row) for y in YEAR.findall(s or "")}
            if (years - {year} or (year is not None and (type(year) is not int or not 1000 <= year <= 9999))
                    or (year is not None and any(SHORT_VINTAGE.search(s or "")
                                                for s in [*names(row), row.get("listed_name")]))):
                issues.add("vintage_scope")
        elif year is not None:
            issues.add("release_scope")

        route, target, parent = "new_product", None, None
        if len(hits) > 1:
            issues.add("multiple_products")
        elif hits:
            parent = next(iter(hits))
            product = self.by_id[parent]
            if product["category"] != kind:
                issues.add("category")
            if product.get("country") != country:
                issues.add("country")
            # A previously reviewed vintage may use a different Korean rendering of
            # the same English maker. Check its complete review after grouping.
            translation = (check_vintage_review and kind == "wine" and year
                           and (parent, year) not in self.vintages
                           and key(row.get("producer_en"))
                           and key(row.get("producer_en")) == key(product.get("producer_en")))
            if (row.get("name_ko") and product.get("name_ko")
                    and key(row["name_ko"]) not in {key(s) for s in names(product)}
                    and release_conflict(row["name_ko"], product["name_ko"], kind)):
                issues.add("product_name")
            if row.get("name_en") and product.get("name_en") and (
                key(row["name_en"]) not in {key(s) for s in names(product)}
            ):
                issues.add("product_name")
            if (kind == "wine" and not issues.intersection(("possible_duplicate", "prior_link"))
                    and not exact.intersection(key(s) for s in names(product))):
                issues.add("vintage_scope")
            if (row.get("style_key") and product.get("style_key")
                    and row["style_key"] != product["style_key"]):
                issues.add("style")
            if kind == "wine" and product.get("vintage_year"):
                issues.add("vintage_scope")
            target = self.vintages.get((parent, year)) if year and kind == "wine" else parent
            route = "existing" if target else "new_vintage"
            if target and strength_conflict(row, self.by_id[target]):
                issues.add("abv")
            if (issues or not translation) and (
                    not makers(product).intersection(producers) or maker_conflict(row, product)):
                issues.add("producer")
        if issues:
            return "review", None, None, sorted(hits), sorted(issues)
        return route, target, parent if route == "new_vintage" else None, sorted(hits), []


def group_key(row, route, target, parent):
    if route in ("existing", "new_vintage"):
        return [route, target or parent, row.get("vintage_year")]
    en, ko = key(row.get("name_en")), key(row.get("name_ko"))
    group = [route, row["category"], row.get("country"), sorted(makers(row)),
             en, ko, row.get("vintage_year"), row.get("style_key"), row.get("abv"), row.get("release")]
    if strength := listing_strength_key(row):
        group.append(strength)
    if not en and not ko:
        # Preserve native spelling, including marks that fuzzy matching removes.
        label = " ".join((row.get("listed_name") or "").split())
        group.append(["listed", label] if label else ["ref", row["ref"]])
    return group


def review_basis(result, members, identities, legacy_ids, known_bases):
    # Unrelated changes to the gap queue do not invalidate an identity review.
    basis = [{k: v for k, v in result.items() if k != "pending_fields"}, [m[0] for m in members], identities]
    current = stable_database_uuid("discovery_review", canonical_json(basis))
    known = (known_bases or {}).get(result["candidate_id"])
    # Old snapshots included scope but the original review hash did not.
    if known and current not in known and legacy_ids and identities and all(i["id"] in legacy_ids for i in identities):
        original = [{k: v for k, v in i.items() if k != "scope"} for i in identities]
        old = stable_database_uuid("discovery_review", canonical_json([*basis[:2], original]))
        if old in known:
            return old
    return current


def discover(catalog, observations, *, legacy_ids=None, known_bases=None, reviewed=None):
    groups, seen = {}, {}
    peers = defaultdict(set)
    for row in observations:
        ref = row["ref"]
        if ref in seen:
            if row != seen[ref]:
                raise ValueError(f"Conflicting observation {ref}")
            continue
        seen[ref] = row
        exact, loose = keys(row)
        route, target, parent, hits, issues = catalog.classify(row, exact, loose, check_vintage_review=True)
        group = group_key(row, route, target, parent)
        cid = stable_database_uuid("discovery", canonical_json(group))
        groups.setdefault(cid, []).append((row, route, target, parent, hits, issues))
        for name in exact:
            peers[row["category"], row.get("country"), name].add(cid)
    for cid, members in sorted(groups.items()):
        members.sort(key=lambda m: m[0]["ref"])
        row, route, target, parent, _, _ = members[0]
        ids = sorted({i for m in members for i in m[4]})
        issues = {s for m in members for s in m[5]}
        if len({m[0]["style_key"] for m in members if m[0].get("style_key") is not None}) > 1:
            issues.add("style_key")
        if strength_conflict(*(m[0] for m in members)):
            issues.add("abv")
        if issues:
            route, target, parent = "review", None, None
        others = set()
        if route == "new_product":
            for name in keys(row)[0]:
                others.update(peers[row["category"], row.get("country"), name] - {cid})
            if others:
                issues.add("other_listing")
                route = "review"
        fields = sorted({f for m in members for f in m[0].get("fields", ())})
        pending = catalog.by_id[target].get("next_fields", []) if target else []
        result = dict(candidate_id=cid, route=route, category=row["category"],
                      refs=[m[0]["ref"] for m in members], catalog_ids=ids,
                      target_id=target, parent_id=parent, vintage_year=row.get("vintage_year"),
                      issues=sorted(issues), related=sorted(others), fields=fields,
                      pending_fields=[f for f in pending if f in fields])
        resolved = {old: current for m in members for old, current in catalog.resolve_prior(m[0]).items()}
        if resolved:
            result["merged_ids"] = resolved
        identities = [{k: v for k, v in catalog.by_id[i].items() if k != "next_fields"}
                      for i in sorted(set(ids) | ({target} if target else set()))]
        basis = review_basis(result, members, identities, legacy_ids, known_bases)
        if route == "new_vintage" and any(maker_conflict(m[0], catalog.by_id[parent]) for m in members):
            prior = (reviewed or {}).get((cid, basis), {})
            if not (len(members) == 1 and prior.get("result") == "confirmed"
                    and prior.get("action") == "new_vintage" and prior.get("parent_id") == parent
                    and prior.get("vintage_year") == result["vintage_year"]
                    and prior.get("identity_evidence") == "inputs.jsonl#" + row["ref"]):
                result.update(route="review", parent_id=None, issues=["producer"])
                basis = review_basis(result, members, identities, legacy_ids, known_bases)
        result["basis"] = basis
        yield result


def read(paths):
    for path in paths:
        with path.open(encoding="utf-8") as stream:
            for line in stream:
                if line.strip():
                    yield read_json(line)


def load_catalog(research, styles=None):
    if research.name=="rows.sqlite3":
        from tools.catalog.manage import store, work
        if styles is not None:
            raise ValueError("style comes from the same product row")
        with store.connect(research) as db:
            yield from work.targets(db,all_items=True)
        return
    if (research / "manifest.json").is_file() and (research / "state.jsonl").is_file():
        from tools.catalog.state import verified_view
        verified_view(research)
        for item in read([research / "state.jsonl"]):
            if styles is not None and styles[item["id"]] != item["style_key"]:
                raise ValueError("Conflicting catalog style")
            yield item
        return
    queue = {}
    checkpoint = research / "work_queue.jsonl"
    for task in read([checkpoint] if checkpoint.exists() else []):
        if task["id"] in queue:
            raise ValueError("Duplicate checkpoint ID")
        queue[task["id"]] = (task["category"], task["scope"], task["parent_id"],
                             task["vintage_year"], task["next_fields"])
    snapshots = sorted(research.glob("snapshot_*.jsonl"))
    if not snapshots:
        raise ValueError("Missing catalog snapshot")
    with_queue = checkpoint.exists()
    for iid, category, scope, parent, year, ko, en, country, abv, aliases, _, pen, pko in read(snapshots):
        # Unpublished additions also own their names and parent/year pairs.
        if scope not in ("published", "staging", "vintage") or (scope == "vintage") != bool(parent):
            raise ValueError(f"Invalid scope for {iid}")
        pending = []
        if with_queue:
            *identity, pending = queue.pop(iid)
            if identity != [category, scope, parent, year]:
                raise ValueError(f"Stale checkpoint for {iid}")
        yield dict(id=iid, category=category, scope=scope, parent_id=parent, vintage_year=year,
                   name_ko=ko, name_en=en, aliases=aliases, country=country, abv=abv,
                   producer_en=pen, producer_ko=pko, next_fields=pending,
                   style_key=styles[iid] if styles is not None else None)
    if queue:
        raise ValueError("Incomplete catalog snapshot")


def observations_with_history(path, research):
    """A prior registration or a reviewed filing blocks duplicates without proving a new listing."""
    def links(filename):
        if research.name=="rows.sqlite3":
            from tools.catalog.manage import store
            with store.connect(research) as db:
                for raw, in db.execute("select detail from event where kind=?", (filename,)):
                    yield json.loads(raw)
        elif (research / filename).is_file():
            yield from read([research / filename])
    linked = {}
    for link in links("registered.jsonl"):
        if link["ref"] in linked or not link["id"]:
            raise ValueError("Invalid registration link")
        linked[link["ref"]] = link["id"]
    filings = defaultdict(set)
    for link in links("reviewed_links.jsonl"):
        ref = link["ref"]
        if (not ref.startswith(("F-", "L-")) or not link.get("id") or
                not link.get("entry") or link["id"] in filings[ref]):
            raise ValueError("Invalid filing review link")
        filings[ref].add(link["id"])
    for row in read([path]):
        ref = row["ref"]
        prior = set(row.get("prior_ids", ()))
        ids = prior | filings.get(ref, set())
        if ref in linked:
            ids.add(linked[ref])
        if ids != prior:
            row = dict(row, prior_ids=sorted(ids))
        yield row


def run(job, research, previous=(), styles=None, *, legacy_research=None, merge_maps=(), market_records=None):
    catalog = Catalog(load_catalog(research, styles), read_merges(merge_maps))
    legacy_ids = set()
    known = defaultdict(set)
    if legacy_research:
        for old in load_catalog(legacy_research):
            item = catalog.by_id.get(old["id"])
            if item and all(item[k] == old[k] for k in ("category", "scope", "parent_id", "vintage_year")):
                legacy_ids.add(old["id"])
    if not catalog.by_id or (styles is not None and catalog.by_id.keys() != styles.keys()):
        raise ValueError("Missing catalog or incompatible style snapshot")
    reviewed, prior, prior_candidates = {}, {}, set()
    for folder in previous:
        if folder.resolve() == job.resolve():
            raise ValueError("Use a separate job for the new collection")
        for old in read([folder / "discovery.jsonl"]):
            prior_candidates.add(old["candidate_id"])
            known[old["candidate_id"]].add(old["basis"])
            for ref in old["refs"]:
                prior[ref] = old["basis"]
    for folder in [*previous, job]:
        for r in read(sorted(folder.glob("out_*.jsonl"))):
            if r["field"] != "catalog_identity" or not r.get("reason"):
                raise ValueError("Invalid identity decision")
            if r["result"] == "deferred" and not (r.get("reason_key") and r.get("next_evidence")):
                raise ValueError("Deferral needs a reason and next evidence")
            if r["result"] not in ("confirmed", "deferred", "not_applicable", "reused"):
                raise ValueError("Unknown review result")
            if r["result"] == "reused" and not r.get("previous"):
                raise ValueError("Missing decision reference")
            k = r["candidate_id"], r["basis"]
            if k in reviewed and reviewed[k] != r:
                raise ValueError(f"Conflicting reviews for {k[0]}")
            reviewed[k] = r
            known[r["candidate_id"]].add(r["basis"])
    counts = Counter()
    unavailable = set()
    if (job / "inventory.jsonl").exists():
        sections = {s["section"] for s in read([job / "sections.jsonl"]) if not s.get("failure")}
        unavailable = {r["ref"] for r in read([job / "inventory.jsonl"])
                       if r["section"] not in sections or r["status"] not in ("read", "reused")}
    dest = job / "discovery.jsonl"
    temp = dest.with_suffix(".tmp")
    with temp.open("w", encoding="utf-8") as stream:
        observations = observations_with_history(job / "inputs.jsonl", research)
        for task in discover(catalog, observations, legacy_ids=legacy_ids, known_bases=known, reviewed=reviewed):
            existing = {prior[ref] for ref in task["refs"] if ref in prior}
            if existing == {task["basis"]}:
                task["change"] = "unchanged"
            elif existing or task["candidate_id"] in prior_candidates:
                task["change"] = "changed"
            else:
                task["change"] = "new"
            decision = reviewed.get((task["candidate_id"], task["basis"]), {})
            task["previous_result"] = decision.get("result")
            if unavailable.intersection(task["refs"]):
                task["unavailable_refs"] = sorted(unavailable.intersection(task["refs"]))
            product = decision.get("product_review", {})
            if decision.get("distinct_from"):
                checked = decision["distinct_from"]
                if (task["route"] != "new_product" or checked != sorted(set(checked))
                        or any(i not in catalog.by_id for i in checked) or decision.get("possible_ids")
                        or not decision.get("distinct_reason")):
                    raise ValueError("Invalid duplicate review")
                task["distinct_from"] = checked
            if product.get("result") == "confirmed":
                if (task["route"] != "new_product" or task["category"] != "wine"
                        or not task["vintage_year"] or task["catalog_ids"] or task["issues"]
                        or decision.get("possible_ids") or decision.get("parent_id") or decision.get("target_id")
                        or decision.get("vintage_year") != task["vintage_year"]
                        or len(task["refs"]) != 1 or product.get("vintage_year") is not None
                        or product.get("identity_evidence") != "inputs.jsonl#" + task["refs"][0]
                        or not product.get("reason") or product.get("possible_ids")):
                    raise ValueError("Invalid product identity for a dated wine")
                if not task.get("unavailable_refs"):
                    task["product_identity"] = product["identity_evidence"]
            if (
                not task.get("unavailable_refs") and task["route"] in ("new_product", "new_vintage")
                and decision.get("result") == "confirmed" and decision.get("action") == task["route"]
                and isinstance(decision.get("identity_evidence"), str) and decision["identity_evidence"].strip()
                and decision.get("parent_id") == task["parent_id"]
                and decision.get("vintage_year") == task["vintage_year"]
            ):
                task["identity_evidence"] = decision["identity_evidence"]
            task["addition_review"] = bool(
                task.get("identity_evidence") and isinstance(decision.get("domestic_evidence"), str)
                and decision["domestic_evidence"].strip()
            )
            counts[task["category"], task["route"], task["change"], bool(task["previous_result"])] += 1
            stream.write(canonical_json(task) + "\n")
    if not market_records and (job / "market_facts.jsonl").exists():
        raise ValueError("Refresh the matching market records with discovery or use a new job")
    if market_records:
        from tools.catalog.inventory import index, save
        from tools.catalog.normalization.market import review_records

        sources = index(row for row in read([job / "inputs.jsonl"]) if row["ref"].startswith("M-"))
        facts = review_records(read([market_records]), sources, read([temp]), catalog.by_id)
        save(job / "market_facts.jsonl", facts)
    temp.replace(dest)
    for label, number in sorted(counts.items()):
        print(*label, number)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--job", type=Path, required=True)
    from tools.catalog.manage.store import DATABASE
    parser.add_argument("--state", type=Path, default=DATABASE)
    parser.add_argument("--previous", type=Path, action="append", default=[])
    parser.add_argument("--styles", type=Path, help="Optional same-snapshot style evidence")
    parser.add_argument("--legacy-research", type=Path, help="Original snapshot for reviews predating scope hashes")
    parser.add_argument("--merge-map", type=Path, action="append", default=[], help="Directed dropped → kept CSV/JSON")
    parser.add_argument("--market-records", type=Path, help="Matching raw M- listings for field review")
    args = parser.parse_args()
    styles = {r["id"]: r["style_key"] for r in read([args.styles])} if args.styles else None
    from tools.catalog.state import verified_view
    if args.state.name!="rows.sqlite3":
        verified_view(args.state, current=True)
    run(args.job, args.state, args.previous, styles, legacy_research=args.legacy_research,
        merge_maps=args.merge_map, market_records=args.market_records)
