"""Resolve archived observations for review. Never infer a detail from a stored representative."""

import json
from collections import defaultdict
from functools import lru_cache

from tools.catalog.evidence_store import SECRET
from tools.catalog.field_rules import check
from tools.catalog.manage import aliases
from tools.catalog.normalization import labels
from tools.catalog.normalization.sensory_service_vocabulary import (
    load_service_vocabulary,
)

PHASES = {k.removesuffix("_tags"): k for k in check.TAG_FIELDS}


def expressions(data, uid=None):
    """Allow explicit observation fields inside investigations of any subject."""
    if not isinstance(data, dict) or data.get("inferred") or data.get("withdrawn"):
        return
    if uid and any(data.get(k, uid) != uid for k in ("id", "alcohol_item_id", "item_id")):
        return
    group = data.get("observations")
    for obs in (data, *(group if isinstance(group, list) else [])):
        if not isinstance(obs, dict) or obs.get("withdrawn") or obs.get("inferred"):
            continue
        if uid and any(obs.get(k, uid) != uid for k in ("id", "alcohol_item_id", "item_id")):
            continue
        field = PHASES.get(obs.get("section")) if isinstance(obs.get("section"), str) else None
        word = obs.get("expression")
        if (
            field
            and isinstance(word, str)
            and word.strip()
            and "://" not in word
            and not SECRET.search(word)
        ):
            yield field, labels.text(word)
    yield from expressions(data.get("findings"), uid)


def records(db, item=None):
    sql = """select r.id,r.item,r.scope,r.year,r.parent,r.release,r.payload,r.field,
                    i.publish_status,i.vintage_year,i.wine_item_id
             from record r join item i on i.id=r.item
             where r.kind in ('expression','history','individual','observation','candidate',
                              'extraction','archived_expression')
               and instr(r.payload,'"expression"')>0"""
    if item is not None:
        sql += " and r.item=?"
    for rid, uid, scope, year, parent, release, raw, source_field, status, vintage, owner in db.execute(
        sql + " order by r.id", (item,) if item is not None else ()
    ):
        data = json.loads(raw)
        if (
            not isinstance(data, dict)
            or data.get("id", uid) != uid
            or data.get("withdrawn")
            or data.get("inferred")
        ):
            continue
        same = (
            scope == status
            and status in ("published", "vintage")
            and (year or None) == vintage
            and (parent or None) == owner
            and release == "{}"
            and data.get("result") == "confirmed"
            and not any(
                data.get(k) for k in ("market", "ml", "release", "risks", "reason_key", "next_evidence")
            )
        )
        for field, word in expressions(data, uid):
            if source_field in check.TAG_FIELDS and source_field != field:
                continue
            yield uid, field, word, rid, scope, same


def suggestions(db, item=None):
    """Deduplicate by product, phase and meaning. Prefer a scoped reference for display."""
    query = """select i.id,i.category,i.country_code,t.aroma_tags,t.palate_tags,t.finish_tags
               from item i left join tasting t on t.id=i.id"""
    if item is not None:
        query += " where i.id=?"
    items = {
        uid: (cat, code, tags)
        for uid, cat, code, *tags in db.execute(query, (item,) if item is not None else ())
    }
    book = aliases.Registry(db)
    details = load_service_vocabulary().details

    @lru_cache(maxsize=16384)
    def resolve(category, country, field, word):
        return book.lookup(aliases.scope(category, field, word, country)).get("target")

    selected = {}
    for uid, field, word, rid, scope, same in records(db, item):
        cat, code, tags = items[uid]
        try:
            key = resolve(cat, code, field, word)
        except ValueError:
            continue
        group = (uid, field, key)
        if key not in details or (group in selected and (selected[group]["scope_matches"] or not same)):
            continue
        if key in (json.loads(tags[check.TAG_FIELDS.index(field)] or "[]") or []):
            continue
        selected[group] = dict(
            item=uid,
            field=field,
            key=key,
            expression=word,
            record=rid,
            scope=scope,
            scope_matches=same,
            review_only=True,
        )
    yield from selected.values()


def note_references(db, item=None):
    sql = "select item,field,payload from record where kind='archived_note'"
    if item is not None:
        sql += " and item=?"
    for uid, field, raw in db.execute(sql, (item,) if item is not None else ()):
        yield uid, field, json.loads(raw)


def by_item(db, uid):
    """Show all the original wordings, including ambiguous labels and conflicting references."""
    result = defaultdict(list)
    for _, field, word, rid, scope, _ in records(db, uid):
        result[field, word].append(rid)
    return [dict(field=f, expression=w, records=refs) for (f, w), refs in result.items()]
