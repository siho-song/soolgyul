"""One review per dictionary meaning, independent of bottle assignments and fit holds.

Collection and fit checks can add leads under *_dictionary_evidence/inputs.jsonl.
Use category (shared for senses), domain, key, evidence_id, issue, reason, optional item_ids.
For a review in out_N.jsonl copy category/domain/key/basis, and give result, reason
and, when deferred, next_evidence. A closed review never edits the dictionary.
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
import unicodedata
from collections import Counter, defaultdict
from dataclasses import dataclass, field
from pathlib import Path

from tools.catalog.dictionary import project
from tools.catalog.dictionary.item_facts import grape_member_terms, grape_key, grape_review_names, listed_keys
from tools.catalog.enrichment.assignments import assignment_registry
from tools.catalog.field_rules import check, evidence, making_evidence
from tools.catalog.field_rules.research_history import records
from tools.catalog.sensory import expressions as sense
from tools.label_bench.match.fold import fold

# A shared word is reviewed once. What a raw material or process does depends on the drink.
SHARED = {"sense", "expression", "axis", "trait"}
BY_DRINK = {"category", "kind", "regional_style", "label_word", "grape", "region",
            "ingredient", "process", "maturation", "producer", "age", "grain_recipe"}
ROUTES = {
    "conflict": "conflict", "scope_mismatch": "internal", "missing_term": "internal",
    "fit_mapping": "fit", "ambiguous_alias": "internal", "unconfirmed_alias": "internal", "unmatched_expression": "internal",
    "supplement": "research", "no_evidence_entry": "internal",
    "pending": "held", "outside_aroma": "excluded",
}


@dataclass
class Finding:
    ids: set = field(default_factory=set)
    issues: set = field(default_factory=set)
    sections: Counter = field(default_factory=Counter)
    candidates: set = field(default_factory=set)
    alias_collisions: dict = field(default_factory=dict)
    reports: dict = field(default_factory=dict)
    not_compared: bool = False


def reference(category, domain, key):
    valid = category == "shared" if domain in SHARED else domain in BY_DRINK and category in project.DRINKS
    if not valid or not isinstance(key, str) or not key.strip():
        raise ValueError(f"Invalid dictionary reference: {category}, {domain}, {key}")
    key = " ".join(unicodedata.normalize("NFKC", key).casefold().split())
    return category, domain, grape_key(key) if domain == "grape" else key


def terms_of(tree):
    registry = assignment_registry()
    for category, drink in tree["drinks"].items():
        yield (category, "category", category), drink
        for domain, rows in (
            ("kind", drink["kinds"]), ("regional_style", (r for r, _ in project.styles(drink))),
            ("grape", drink.get("grapes", [])), ("label_word", drink["label_words"]),
            ("region", (r for r, _ in project.places(tree, category))),
        ):
            for row in rows:
                yield (category, domain, row["key"]), row
        if category == "wine":
            yield from grape_member_terms()
        for part, domain in (("ingredients", "ingredient"), ("processes", "process"), ("maturations", "maturation")):
            for row, _ in project.name_tags(tree, part, category):
                # Terms can be useful in help without being assignable to a product.
                term = registry.terms.get((domain, row["key"]))
                if not term or category not in term["categories"] or term["target"] == "release":
                    row = dict(row, reference_only=True)
                yield (category, domain, row["key"]), row
    for part in ("axes", "traits"):
        for row in tree["senses"][part]:
            yield ("shared", "axis" if part == "axes" else "trait", row["key"]), row
    for family in tree["senses"]["families"]:
        yield ("shared", "sense", family["key"]), {"type": family["of"], **family}
    for word, kind, family, above in project.senses(tree):
        yield ("shared", "sense", word["key"]), {"type": kind, "family": family, "above": above, **word}


def tag_rows(items, profiles):
    if not profiles:
        yield from items.values()
        return
    seen = set()
    for _, row in records(profiles):
        uid = row["id"]
        if uid not in items or uid in seen or not all(key in row for key in check.TAG_FIELDS):
            raise ValueError(f"Invalid or duplicate dictionary profile: {uid}")
        seen.add(uid)
        yield row
    if len(seen) != len(items):
        raise ValueError("Incomplete dictionary profile snapshot")


def fit_links(items, tags):
    wines = [
        [uid, row.get("country_code"), row["region_key"], row["style_key"],
         check.product_name(row)]
        for uid, row in items.items()
        if row["category"] == "wine" and row.get("region_key") and row.get("style_key")
    ]
    if not tags and not wines:
        return {"unused": [], "styles": []}
    deno = ["deno"] if shutil.which("deno") else ["npx", "--offline", "--yes", "deno"]
    run = subprocess.run(
        [*deno, "run", "--cached-only", "--no-lock", "--node-modules-dir=none",
         str(Path(__file__).with_name("dictionary_fit.ts"))],
        text=True, input=json.dumps({"tags": sorted(tags), "wines": wines}, ensure_ascii=False),
        stdout=subprocess.PIPE, check=True,
    )
    return json.loads(run.stdout)


def fit_findings(items, profiles, terms, work):
    counts = defaultdict(Counter)
    for row in tag_rows(items, profiles):
        for column in check.TAG_FIELDS:
            # Malformed values belong to the product review. Still inspect valid neighbours.
            raw = row.get(column)
            for tag in raw if isinstance(raw, list) else ():
                if not isinstance(tag, str) or not 0 < len(tag.strip()) <= 120:
                    continue
                tag = unicodedata.normalize("NFC", tag).strip().lower()
                counts[tag][column] += 1
                work["shared", "sense", tag].ids.add(row["id"])
    links = fit_links(items, counts)
    for uid, key in links["styles"]:
        work["wine", "regional_style", key].ids.add(uid)
    # Only a vocabulary lead. Existing comparisons and product holds are independent.
    for tag, reasons in links.get("aroma_checks", {}).items():
        finding = work["shared", "sense", tag]
        finding.issues.add("fit_mapping")
        finding.reports[f"aroma_mapping/{tag}"] = {"issue": "fit_mapping", "reason": " / ".join(reasons)}
    unused = set(links["unused"])
    for tag, sections in counts.items():
        ref = ("shared", "sense", tag)
        term = terms.get(ref)
        finding = work[ref]
        finding.sections.update(sections)
        if not term:
            finding.issues.add("missing_term")
        if tag not in unused:
            continue
        finding.not_compared = True
        if not term:
            continue
        if term.get("pending"):
            finding.issues.add("pending")
        elif term["type"] not in ("aroma", "descriptor") or term.get("family") == "overall_character":
            finding.issues.add("outside_aroma")
        else:
            finding.issues.add("fit_mapping")


def product_findings(items, folder, terms, work):
    known = {(domain, key) for _, domain, key in terms}

    def link(uid, domain, raw):
        if not isinstance(raw, str) or not raw.strip():
            return
        category = items[uid]["category"]
        ref = reference(category, domain, raw)
        if domain == "process" and ("maturation", ref[2]) in known:
            ref = category, "maturation", ref[2]
        finding = work[ref]
        finding.ids.add(uid)
        if ref not in terms or terms[ref].get("reference_only"):
            finding.issues.add("scope_mismatch" if ref[1:] in known else "missing_term")
        return ref

    def check_alias(uid, raw):
        from tools.catalog.normalization.labels import alias_review

        if isinstance(raw, str) and (sources := alias_review(raw)):
            gap = work[("wine", "grape", raw.strip().lower())]
            gap.ids.add(uid)
            gap.issues.add("unconfirmed_alias")
            gap.candidates.update(sources)
            return True
        return False

    def link_grapes(uid, keys):
        by_term = defaultdict(set)
        for key in listed_keys(keys):
            if not check_alias(uid, key):
                by_term[link(uid, "grape", key)].add(key.strip().lower())
        for ref, names in by_term.items():
            if len(names) > 1:
                work[ref].issues.add("ambiguous_alias")
                work[ref].candidates.update(names)
                work[ref].alias_collisions.setdefault(uid, set()).update(names)

    for uid, row in items.items():
        link(uid, "kind", row.get("style_key"))
        link(uid, "region", row.get("region_key"))
        for maker in row.get("makers") or ():
            producer = maker.get("producer") or {}
            link(uid, "producer", producer.get("producer_key"))
        if row["category"] == "wine":
            link_grapes(uid, row.get("grape_variety_keys"))
            # A key can appear only in a percentage. Review its meaning
            # independently of whether it belongs in this bottle's list.
            shares = row.get("grape_shares")
            if isinstance(shares, dict):
                for key in shares:
                    if not check_alias(uid, key) and isinstance(key, str) and ("grape", grape_key(key)) not in known:
                        link(uid, "grape", key)
        for key in listed_keys(row.get("ingredient_keys")):
            link(uid, "ingredient", key)
        for key in listed_keys(row.get("production_process_keys")):
            link(uid, "process", key)
    # Collected terms may be absent from the catalog precisely because the dictionary lacks them.
    for topic in ("grape", "making"):
        observations = folder[topic] if isinstance(folder, dict) else evidence.jobs(folder, topic)[0]
        for row in observations:
            if topic == "grape":
                link_grapes(row["id"], row.get("grape_variety_keys"))
                continue
            elif row["field"] in making_evidence.LISTS:
                domain = "process" if row["field"] == making_evidence.CASK else "ingredient"
                keys = row["value"]
            else:
                continue
            for key in listed_keys(keys):
                link(row["id"], domain, key)


def expressions(folder, items, terms, work):
    rows = folder["sensory"] if isinstance(folder, dict) else (
        row for path in sorted(folder.glob("*_sensory_*/out_*.jsonl")) for _, row in records(path)
    )
    for row in rows:
        uid = row.get("id")
        if uid not in items:
            continue
        observations = [row] if "candidate_keys" in row else row.get("observations", [])
        for obs in observations:
            if not obs.get("expression"):
                continue
            keys = obs.get("candidate_keys", [obs["tag"]] if obs.get("tag") else [])
            if len(keys) == 1:
                ref = reference("shared", "sense", keys[0])
                if ref in terms:
                    continue
                issue = "missing_term"
            else:
                ref = reference("shared", "expression", obs["expression"])
                # Even one historical broader term is only a hint, not a resolved key.
                candidates = keys or obs.get("hints", [])
                issue = "ambiguous_alias" if len(candidates) > 1 else "unmatched_expression"
                work[ref].candidates.update(candidates)
                if section := sense.section(obs.get("section")):
                    work[ref].sections[section] += 1
            work[ref].ids.add(uid)
            work[ref].issues.add(issue)


def review_history(folder, items, terms, work):
    observations = folder["dictionary"] if isinstance(folder, dict) else evidence.jobs(folder, "dictionary")[0]
    seen = {}
    for row in observations:
        ref = reference(row["category"], row["domain"], row["key"])
        uid = row["evidence_id"]
        ids = row.get("item_ids", [])
        if (not isinstance(uid, str) or not uid.strip() or not row.get("reason") or row["issue"] not in
                {"conflict", "missing_term", "ambiguous_alias", "supplement", "fit_mapping"}
                or (uid in work[ref].reports and uid not in seen)
                or not isinstance(ids, list) or any(i not in items or ref[0] not in ("shared", items[i]["category"])
                                                   for i in ids) or seen.setdefault(uid, row) != row):
            raise ValueError(f"Invalid dictionary evidence: {uid}")
        if row["issue"] == "missing_term" and ref in terms:
            continue
        work[ref].reports[uid] = {"issue": row["issue"], "reason": row["reason"]}
        work[ref].issues.add(row["issue"])
        work[ref].ids.update(ids)
    prior = {}
    # An existing automatic finding may have a decision without any additional observation.
    reviews = folder["decisions"] if isinstance(folder, dict) else (
        row for path in sorted(folder.glob("*_dictionary_evidence/out_*.jsonl")) for _, row in records(path)
    )
    for row in reviews:
        ref = reference(row["category"], row["domain"], row["key"])
        if (not re.fullmatch("[a-f0-9]{64}", row.get("basis", ""))
                or row.get("result") not in ("confirmed", "not_applicable", "deferred") or not row.get("reason")
                or row["result"] == "deferred" and not row.get("next_evidence")
                or prior.setdefault((ref, row["basis"]), row) != row):
            raise ValueError(f"Invalid or conflicting dictionary review: {ref}")
    return prior


def grape_review_candidates(terms):
    """Suggest existing spellings only. Neither a name nor a search hit approves a product key."""
    matches = defaultdict(lambda: defaultdict(set))
    for (_, domain, key), grape in terms.items():
        if domain != "grape":
            continue
        names = [*grape.get("label", "").split("·"), *grape.get("ko", "").split("(")[0].split("·"),
                 *grape.get("label_aliases", []), *grape_review_names().get(key, {}).get("label_aliases", [])]
        for source, words in (("name", names), ("find", grape.get("find", [])),
                              ("on_labels", grape.get("on_labels", []))):
            for word in words:
                if normalized := fold(word):
                    matches[normalized][key].add(source)
    return matches


def build(items, folder, profiles=None):
    terms = dict(terms_of(project.load()))
    backing = json.loads(project.EVIDENCE.read_text(encoding="utf-8"))["terms"]
    work = defaultdict(Finding)
    for ref, term in terms.items():
        _, domain, key = ref
        if term.get("pending"):
            work[ref].issues.add("pending")
        # A missing entry in this index is a lead, never a finding that the taste is wrong.
        if (term.get("taste") or any(term.get("aromas", {}).values())) and not backing.get(f"{domain}:{key}"):
            work[ref].issues.add("no_evidence_entry")
    product_findings(items, folder, terms, work)
    fit_findings(items, profiles, terms, work)
    expressions(folder, items, terms, work)
    prior = review_history(folder, items, terms, work)
    grape_candidates = grape_review_candidates(terms)
    rows = []
    for ref, finding in work.items():
        if not finding.issues:
            continue
        category, domain, key = ref
        term = terms.get(ref, {})
        issues = [issue for issue in ROUTES if issue in finding.issues]
        sources = {}
        if "unconfirmed_alias" in issues:
            from tools.catalog.normalization.labels import alias_review

            sources = alias_review(key)
        elif domain == "grape" and "missing_term" in issues:
            sources = {k: sorted(v) for k, v in grape_candidates.get(fold(key), {}).items()}
            finding.candidates.update(sources)
        # Repeated sightings affect priority. Only changed meaning, candidates or evidence reopen a decision.
        own = {k: v for k, v in term.items() if not (isinstance(v, list) and v and isinstance(v[0], dict)
                                                     and k in ("places", "styles", "words"))}
        facts = [ref, own, backing.get(f"{domain}:{key}"), issues,
                 finding.not_compared, sorted(finding.candidates), finding.reports]
        if sources:
            facts.append(sources)
        basis = evidence.fingerprint(facts)
        row = {"category": category, "domain": domain, "key": key, "label": term.get("ko", key),
               "issues": issues, "route": ROUTES[issues[0]], "basis": basis, "item_ids": sorted(finding.ids),
               "product_count": len({items[i].get("wine_item_id") or i for i in finding.ids})}
        if domain == "expression" and sense.note(key):
            row.update(sense.meaning(key), tag_candidate=False)
        if finding.sections:
            row["tag_counts"] = dict(sorted(finding.sections.items()))
            row["not_compared"] = finding.not_compared
        if finding.candidates:
            row["candidate_keys"] = sorted(finding.candidates)
        if sources:
            row["candidate_sources"] = sources
        if finding.alias_collisions:
            row["alias_collisions"] = {i: sorted(keys) for i, keys in sorted(finding.alias_collisions.items())}
        if finding.reports:
            row["reports"] = dict(sorted(finding.reports.items()))
        if term.get("pending"):
            row["pending"] = term["pending"]
        if review := prior.get((ref, basis)):
            row["route"] = "held" if review["result"] == "deferred" else "previous"
            row["review"] = review
        rows.append(row)
    def priority(row):
        issue = row["issues"][0]
        # Conflicts first, then broken links and unused aromas together by reach.
        tier = {"conflict": 0, "scope_mismatch": 1, "missing_term": 1, "fit_mapping": 1,
                "no_evidence_entry": 3}.get(issue, 2)
        inactive = row["route"] in ("held", "previous", "excluded")
        return inactive, tier, -row["product_count"], row["category"], row["domain"], row["key"]

    return sorted(rows, key=priority)
