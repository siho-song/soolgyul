"""Resolve exact dictionary labels in their own domain. Never promote a fuzzy search hit."""

import json
import unicodedata
from collections import defaultdict
from functools import cache
from pathlib import Path

from tools.catalog.dictionary import project
from tools.catalog.dictionary.item_facts import (
    grape_key,
    grape_groups,
    grape_member_terms,
    legacy_grape_targets,
)
from tools.catalog.normalization.sensory_service_vocabulary import load_service_vocabulary
from tools.label_bench.match.fold import fold


def text(value):
    if not isinstance(value, str) or not value.strip():
        raise ValueError("expected a nonempty label")
    return unicodedata.normalize("NFC", " ".join(value.split()))


@cache
def dictionaries():
    from tools.catalog.field_rules.dictionary_queue import grape_review_candidates

    tree = project.load()
    grapes = {("wine", "grape", g["key"]): g for g in tree["drinks"]["wine"]["grapes"]}
    grapes.update(grape_member_terms())
    return grape_review_candidates(grapes), {k: project.place_names(tree, k) for k in project.DRINKS}


def grape_candidates(label):
    """Keep ambiguity and search-only matches available for dictionary review."""
    index, _ = dictionaries()
    return index.get(fold(label), {})


@cache
def alias_review(raw):
    """A compatibility key alone does not justify overwriting the original cultivar."""
    key = raw.strip().lower()
    target = legacy_grape_targets().get(key)
    if not target or key in grape_groups():
        return {}
    matches = grape_candidates(key.replace("_", " "))
    if len(matches) == 1 and "name" in matches.get(target, ()):
        return {}
    sources = {k: sorted(v) for k, v in matches.items()}
    sources.setdefault(target, []).append("also_keys")
    return sources


def unresolved_alias(raw, resolve=None):
    if not alias_review(raw):
        return False
    return (
        resolve is None or resolve("grape_variety_keys", raw) != legacy_grape_targets()[raw.strip().lower()]
    )


def require_clear_aliases(*items, resolve=None):
    for item in items:
        for field in ("grape_variety_keys", "grape_shares"):
            values = item.get(field)
            if not isinstance(values, (list, dict)):
                continue  # The field validator reports malformed input.
            for key in values:
                if isinstance(key, str) and unresolved_alias(key, resolve):
                    raise ValueError("alias_requires_review " + key)


def grape(label):
    raw = text(label)
    if alias_review(raw):
        raise ValueError("alias_requires_review " + raw)
    key = grape_key(raw)
    if key != raw.lower() or key in grape_keys():
        return key
    matches = grape_candidates(raw)
    if all(c.isalpha() or c in " _" for c in raw):
        exact = [k for k, sources in matches.items() if "name" in sources]
        if len(exact) == 1 and exact[0] in grape_groups():
            return exact[0]
    if len(matches) == 1:
        candidate, sources = next(iter(matches.items()))
        if "name" in sources and not any(c in raw for c in "%/+,;?"):
            return candidate
    # Let the common C6 validator report missing names, with original evidence intact.
    return raw


def stored_grape_needs_review(raw, resolve=None):
    """An exact name match alone cannot rename an existing catalog identifier."""
    if alias_review(raw):
        return unresolved_alias(raw, resolve)
    return grape(raw) != grape_key(raw)


@cache
def grape_keys():
    return {g["key"] for g in project.load()["drinks"]["wine"]["grapes"]} | set(grape_groups())


@cache
def country_index():
    # ISO 3166-1 code pairs from local CLDR aliases, limited to current ISO territories.
    iso = json.loads(Path(__file__).with_name("iso3166.json").read_text())
    names = defaultdict(set)
    for three, two in iso.items():
        names[three.casefold()].add(two)
        names[two.casefold()].add(two)
    for node, parent in project.places(project.load()):
        if not parent:
            for name in (node["ko"], node.get("en"), *node.get("aliases", [])):
                if name:
                    names[text(name).casefold()].add(node["key"].upper())
    return names


def country(value):
    codes = country_index().get(text(value).casefold(), ())
    if len(codes) != 1:
        raise ValueError("unknown or ambiguous country")
    return next(iter(codes))


def region(value, category, code):
    label = text(value)
    _, by_drink = dictionaries()
    places = by_drink.get(category)
    if not places or not code:
        raise ValueError("need the category and country for a region")
    root = country(code).lower()
    if label in places.above:
        if label == root or not places.inside(label, {root}):
            raise ValueError("region outside the stated country")
        return label
    matches = places.path_keys(root, label.casefold())
    if len(matches) != 1 or root in matches:
        raise ValueError("unknown or ambiguous region")
    return next(iter(matches))


@cache
def catalog_labels():
    registry = project.taxonomy()
    production = registry["production"]
    index = defaultdict(set)
    for field, column, terms in (
        ("ingredient_keys", "ingredient_key", registry["ingredients"]["terms"]),
        (
            "production_process_keys",
            "term_key",
            production["process_terms"] + production["maturation_terms"],
        ),
        ("style_key", "style_key", registry["primary_styles"]),
    ):
        for term in terms:
            name = term[column]
            scope = term["applies_to_categories"]
            for category in project.DRINKS if scope == "all" else scope:
                for word in (name, term.get("name_ko"), term.get("name_en"), *term.get("aliases", [])):
                    if word:
                        index[category, field, text(word).casefold()].add(name)
    return index


@cache
def making_hints():
    """Words printed on a label can suggest a process, but do not establish it."""
    hints = defaultdict(set)
    for category in project.DRINKS:
        for part, groups in project.load()["drinks"][category]["making"].items():
            field = "ingredient_keys" if part == "ingredients" else "production_process_keys"
            for group in groups:
                for row in group["items"]:
                    for word in (
                        row["key"],
                        row.get("ko"),
                        row.get("en"),
                        *row.get("find", []),
                        *row.get("on_labels", []),
                    ):
                        if word:
                            hints[category, field, text(word).casefold()].add(row["key"])
    return hints


def term(field, label, category):
    word = text(label)
    matches = catalog_labels().get((category, field, word.casefold()), ())
    if word in matches:
        return word
    if len(matches) == 1:
        return next(iter(matches))
    # Unknown keys must fail the category/style/phase checks, never map by similarity.
    return word


@cache
def sensory_labels():
    return sensory_index(project.load())


def sensory_index(tree):
    index = defaultdict(set)
    for term, kind, *_ in project.senses(tree):
        default = ("finish",) if kind == "finish_character" else ()
        for phase in term.get("said_of", default):
            for word in (term.get("ko"), term.get("en"), *term.get("aliases", [])):
                if word:
                    index[phase, text(word).casefold()].add(term["key"])
    return index


@cache
def sensory_conversions():
    """Historical broader terms are review hints, never approved aliases."""
    vocab = load_service_vocabulary()
    names = sensory_labels()
    index = defaultdict(set)
    for row in json.loads((project.ROOT / "catalog/sensory/aroma_conversion.json").read_text()):
        if row["key"] in vocab.targets:
            continue
        target = row["into"]
        for phase in vocab.source[target].get("phases", ["finish"]):
            for word in (row["key"], row["ko"], row.get("en"), *row.get("also_written", [])):
                if not word:
                    continue
                form = text(word).casefold()
                if form not in vocab.targets and (phase, form) not in names:
                    index[phase, form].add(target)
    return index


def sensory_match(field, label):
    raw = text(label)
    if raw in load_service_vocabulary().targets:
        return "exact", {raw}
    key = (field.removesuffix("_tags"), raw.casefold())
    if matches := sensory_labels().get(key):
        return "exact", set(matches)
    if targets := sensory_conversions().get(key):
        return "reference_only", set(targets)
    return "missing", set()


def sensory(field, label):
    status, matches = sensory_match(field, label)
    return next(iter(matches)) if status == "exact" and len(matches) == 1 else text(label)
