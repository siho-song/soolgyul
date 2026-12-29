"""Prepare display names on registration candidates. Never edit observations or approve a match."""
from __future__ import annotations

from collections import defaultdict
import json
from pathlib import Path
from typing import NamedTuple
import re
import unicodedata

from tools.catalog.discovery import YEAR, key
from tools.catalog.normalization.name_order import ordered_titles, without_volume

SPELLINGS = Path(__file__).resolve().parents[1] / "field_rules/spellings.json"


class SpellingRules(NamedTuple):
    pattern: re.Pattern[str]
    names: dict[str, str]

    def variants(self, name: str):
        """Report each spelling once using the exact same matches as correction."""
        return tuple(dict.fromkeys(match[0] for match in self.pattern.finditer(name)))


def replacements(table=None) -> SpellingRules:
    if table is None:
        table = json.loads(SPELLINGS.read_text(encoding="utf-8"))
    names = {}
    for preferred, variants in table.items():
        if preferred.startswith("_"):
            continue
        for text in variants:
            if not text or names.setdefault(text, preferred) != preferred:
                raise ValueError(f"Ambiguous catalog spelling: {text!r}")
    # Match the longest phrase first, once. A replacement cannot rewrite a second term.
    words = "|".join(map(re.escape, sorted(names, key=len, reverse=True)))
    pattern = re.compile(r"(?<![가-힣])(?:" + words + r")(?![가-힣])" if words else r"(?!)")
    return SpellingRules(pattern, names)


def canonical_name(name: str, rules: SpellingRules) -> str:
    return rules.pattern.sub(lambda match: rules.names[match[0]], name)


def _clean(text):
    # NFC keeps marks such as J² and 5º intact. Never strip years, strength or edition codes.
    return unicodedata.normalize("NFC", " ".join(text.split())) if isinstance(text, str) else ""


def display_names(source, rules, reviewed=None):
    """An explicitly reviewed title wins. Keep equivalent word orders searchable."""
    approved = reviewed if reviewed and reviewed.get("result") == "confirmed" else {}
    raw_ko = without_volume(_clean(source.get("name_ko")))
    raw_en = without_volume(_clean(source.get("name_en")))
    proposed_ko, proposed_en = ordered_titles(
        source.get("category"), canonical_name(raw_ko, rules), raw_en, source.get("age_statement_years")
    )
    ko = _clean(approved.get("name_ko", proposed_ko))
    en = _clean(approved.get("name_en", proposed_en))
    aliases = []
    # Short titles and unverified search hints from discovery are not public aliases.
    others = approved.get("other_names", source.get("other_names", [])) or []
    if not isinstance(others, list) or any(not isinstance(n, str) for n in others):
        raise ValueError("Expected an array of alternate names")
    if raw_ko and raw_ko != ko and (ko == proposed_ko or proposed_ko == canonical_name(ko, rules)):
        others = [*others, raw_ko]
    if raw_en and raw_en != en and proposed_en == en:
        others = [*others, raw_en]
    for text in others:
        name = _clean(text)
        if name and name not in (ko, en) and name not in aliases:
            aliases.append(name)
    return dict(name_ko=ko or None, name_en=en or None, other_names=aliases)


def _vintage(names, year):
    def dated(text):
        return f"{text} {year}" if text else None

    # An alternate title for a particular year must not be reused for a different year.
    aliases = [dated(n) for n in names["other_names"] if not YEAR.search(n)]
    return dict(name_ko=dated(names["name_ko"]), name_en=dated(names["name_en"]),
                other_names=list(dict.fromkeys(aliases)))


def prepare_names(queue, sources, registration, titles, snapshot, distinct):
    """Check final names against all catalog scopes and both sides of in-batch collisions."""
    pending = {r["candidate_id"]: r for r in queue if r["action"] == "addition_review"}
    if not pending:
        return {}
    rules = replacements()
    owners = defaultdict(set)
    matches = defaultdict(set)
    peers = defaultdict(set)
    holds = {}

    def tokens(category, ko, en, aliases):
        # Compare both orders even for a reviewed title. The matching key
        # never overwrites the review or proves the two products are identical.
        ko, en = _clean(ko), _clean(en)
        preferred_ko = canonical_name(without_volume(ko), rules)
        for name in (ko, en, *aliases):
            name = _clean(name)
            if not name:
                continue
            yield key(name)
            if name != ko and re.search("[가-힣]", name):
                preferred = canonical_name(name, rules)
                if preferred != name:
                    yield key(preferred)
        if preferred_ko != ko:
            yield key(preferred_ko)
        if category in ("whisky", "wine", "sake"):
            before = preferred_ko, without_volume(en)
            for old, new in zip(before, ordered_titles(category, *before)):
                if old != new:
                    yield key(new)

    for cid, row in pending.items():
        year = row["vintage_year"]
        if row["route"] == "new_vintage":
            ko, en, *aliases = titles[row["parent_id"]]
            # The parent's actual spelling is authoritative for existing wine series.
            names = dict(name_ko=_clean(ko) or None, name_en=_clean(en) or None,
                         other_names=[_clean(n) for n in aliases if _clean(n)])
        else:
            source = dict(sources[row["refs"][0]], category=row["category"])
            names = display_names(source, rules, registration.get((cid, row["basis"])))
            row["product_names"] = names
            # Reviewed names can have a deliberate market order. Show the
            # alternative for review without changing approval or the title.
            before = names["name_ko"] or "", names["name_en"] or ""
            after = ordered_titles(row["category"], *before, source.get("age_statement_years"))
            if after != before:
                row["name_formatting"] = dict(name_ko=after[0] or None, name_en=after[1] or None)
        if year and row["category"] == "wine":
            # Do not infer the base name from a year printed on a single release.
            if any(re.search(r"(?<!\d)(?:19|20)\d{2}$", names[k] or "") for k in ("name_ko", "name_en")):
                holds[cid] = "check_vintage_name"
            else:
                row["vintage_names"] = _vintage(names, year)
        for field in ("product_names", "vintage_names"):
            if field not in row:
                continue
            names = row[field]
            for token in tokens(row["category"], names["name_ko"], names["name_en"], names["other_names"]):
                if token:
                    owners[token].add(cid)

    for group in owners.values():
        if len(group) > 1:
            for cid in group:
                peers[cid].update(group - {cid})
    for item in snapshot:
        # Read the original snapshot, including unpublished items and names in other scripts.
        iid = item[0]
        for token in tokens(item[1], item[5], item[6], item[9] or []):
            for cid in owners.get(token, ()):
                if iid == pending[cid]["parent_id"] or iid in distinct.get(cid, ()):
                    continue
                matches[cid].add(iid)

    for cid, row in pending.items():
        names = row.get("product_names") or row.get("vintage_names")
        if names and not (names["name_ko"] or names["name_en"]):
            holds[cid] = "missing_name"
        elif matches[cid] or peers[cid]:
            holds[cid] = "name_conflict"
            row["name_conflicts"] = dict(catalog_ids=sorted(matches[cid]), candidate_ids=sorted(peers[cid]))
        if cid in holds:
            row.update(action="identity_review", registration_hold=holds[cid])
    return holds
