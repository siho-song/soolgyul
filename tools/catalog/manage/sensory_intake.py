"""Separate a cited statement into independently supported tags and review notes."""

from tools.catalog import observations
from tools.catalog.evidence_store import SECRET
from tools.catalog.manage import aliases, develop
from tools.catalog.normalization import measurements
from tools.catalog.normalization.sensory_service_vocabulary import UnreviewedSense, load_service_vocabulary
from tools.catalog.sensory import expressions as sense


def partition(book, item, raw, field):
    """Preserve the original finding. Only a human-approved preview may change a product."""
    proposed = observations.sensory_words(measurements.measure(field, raw["value"], raw.get("unit")))
    unplaced = []
    original = observations.sensory_expressions(raw, field, item, unplaced=unplaced)
    if not original and not unplaced and (raw.get("observations") or raw.get("expression")):
        raise ValueError("sensory section mismatch")
    if len(set(proposed)) != len(proposed):
        raise ValueError("duplicate sensory tag")
    source = original if original or unplaced else proposed
    if any("://" in word or SECRET.search(word) for word in source + proposed + unplaced):
        raise ValueError("invalid sensory expression")
    proposed = [word for word in proposed if word not in unplaced or word in source]
    vocabulary = load_service_vocabulary()
    resolved = {}
    impressions = {}
    notes = [dict(expression=word, status="missing_section", **sense.meaning(word)) for word in unplaced]
    for word in dict.fromkeys(source + proposed):
        match = book.lookup(aliases.scope(item["category"], field, word, item.get("country_code")))
        key = match.get("target")
        if key:
            key = vocabulary.normalize([key])[0]
        if match["status"] == "hold":
            status = "hold"
        elif sense.note(word):
            status = "note"
        elif not key:
            status = match["status"]
        elif key in vocabulary.pending:
            status = "pending"
        elif sense.impression_only(field, key):
            impressions[word] = key
            status = "note"
        else:
            resolved[word] = key
            continue
        if word in source:
            extra = {"key": key} if word in impressions else {}
            notes.append(dict(expression=word, status=status, **sense.meaning(word, key), **extra))
    tags = list(dict.fromkeys(resolved[w] for w in proposed if w in resolved))
    # The reviewer may omit non-tags, but cannot add words, silently drop a
    # recognized detail, or substitute a broader display label for a detail.
    original_impressions = {impressions[w] for w in source if w in impressions}
    if set(tags) != {resolved[w] for w in source if w in resolved} or any(
        w not in resolved and w not in source and impressions.get(w) not in original_impressions
        for w in proposed
    ):
        raise UnreviewedSense(f"{field}: proposed tags differ from observed expressions")
    if notes and tags:
        missing = develop.unavailable_details(book.db, {field: tags})
        for word in source:
            if (key := resolved.get(word)) in missing:
                notes.append(dict(expression=word, status="missing_service", key=key, **sense.meaning(word, key)))
        tags = [key for key in tags if key not in missing]
    return tags, notes
