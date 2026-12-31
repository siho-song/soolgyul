"""Resolve archived observations for review. Never infer a detail from a stored representative."""

import json
from collections import defaultdict
from functools import lru_cache

from tools.catalog import observations
from tools.catalog.evidence_store import SECRET
from tools.catalog.field_rules import check
from tools.catalog.manage import aliases, history
from tools.catalog.normalization import labels
from tools.catalog.normalization.sensory_service_vocabulary import load_service_vocabulary
from tools.catalog.sensory import expressions as sense

PHASES = {k.removesuffix("_tags"): k for k in check.TAG_FIELDS}


def expressions(data, uid=None, *, direct=None):
    """Allow explicit observation fields inside investigations of any subject."""
    if not sense.attributable(data, uid) or (direct and not direct(data)):
        return
    group = data.get("observations")
    for obs in (data, *(group if isinstance(group, list) else [])):
        if not sense.attributable(obs, uid) or (direct and not direct(obs)):
            continue
        field = sense.section(obs.get("section"))
        if any(src.get("field") in check.TAG_FIELDS and src["field"] != field for src in (data, obs)):
            continue
        word = obs.get("expression")
        if (
            field
            and isinstance(word, str)
            and word.strip()
            and "://" not in word
            and not SECRET.search(word)
        ):
            yield field, labels.text(word)
    yield from expressions(data.get("findings"), uid, direct=direct)


def _removed_offsets(data, group, *, whole_source):
    excluded = {p for p in group.get("exclude_sense_positions", []) if type(p) is int and p > 0}
    phases = {p["position"]: p for p in group.get("phase_review", [])
              if type(p.get("position")) is int and p["position"] > 0}
    # Positions count expressions from one, including ones without a section.
    # Facts and supplemental (negative) positions do not count.
    position = 0
    for offset, obs in enumerate(data.get("observations", [])):
        if not isinstance(obs, dict) or "expression" not in obs:
            continue
        position += 1
        phase = phases.get(position, {})
        corrected = (
            phase.get("action") in ("section", "context_only")
            and phase.get("previous_section") == obs.get("section")
        )
        if whole_source or position in excluded or corrected:
            yield offset, obs


def _comparison_sources(db, archive):
    """Final reports may mark a comparison without making a phase correction."""
    result = defaultdict(list)
    for line, raw in enumerate(history.read(db, archive).splitlines(), 1):
        if b'"comparison_only"' not in raw:
            continue
        row = json.loads(raw)
        if row.get("case") != line:
            continue
        initial = row.get("source_reference", {}).get("archive")
        for group in row.get("wording", []):
            if group.get("comparison_only") is True and group.get("source_record"):
                result[row["id"], initial, line].append(group)
    return result


def reviewed_exclusions(db, item=None):
    """Read immutable corrections without changing a source or promoting a replacement."""
    sql = "select item,detail from event where kind='collection_final'"
    if item is not None:
        sql += " and item=?"
    removed, archived, comparisons = defaultdict(set), set(), {}
    for uid, raw in db.execute(sql, (item,) if item is not None else ()):
        event = json.loads(raw)
        if event.get("id") != uid:
            continue
        archive, line = event.get("initial_archive"), event.get("position")
        if type(archive) is not int or type(line) is not int or line < 1:
            continue
        groups = list(event.get("expression_review", []))
        report = event.get("archive")
        if type(report) is int:
            if report not in comparisons:
                comparisons[report] = _comparison_sources(db, report)
            groups.extend(comparisons[report].get((uid, archive, line), ()))
        for group in groups:
            rid, index = group.get("source_record"), group.get("source_index")
            if group.get("group") != "sources" or type(rid) is not int or type(index) is not int or index < 1:
                continue
            # Only the initial extraction owns these positions. A replacement
            # may have the same case, document, wording and source number.
            original = db.execute(
                """select r.payload from record r join archive_source a on a.content=?
                   where r.id=? and r.item=? and r.kind='extraction' and r.job=? and r.field=?
                     and a.origin='collect' and a.path=r.job||'/'||substr(r.origin,1,instr(r.origin,':')-1)
                     and substr(r.origin,instr(r.origin,':'))=?""",
                (archive, rid, uid, event.get("job"), event.get("field"), f":{line}/{index}"),
            ).fetchone()
            if not original:
                continue
            whole = rid == event.get("excluded_source_record") or group.get("comparison_only") is True
            for offset, obs in _removed_offsets(json.loads(original[0]), group, whole_source=whole):
                removed[rid].add(offset)
                for field, word in expressions(obs, uid):
                    archived.add((archive, line, uid, field, word))
    return dict(removed), archived


def records(db, item=None, *, exclusions=None):
    removed, archived = exclusions if exclusions is not None else reviewed_exclusions(db, item)
    sql = """select r.id,r.item,r.scope,r.year,r.parent,r.release,r.payload,r.field,
                    i.publish_status,i.vintage_year,i.wine_item_id,r.kind
             from record r join item i on i.id=r.item
             where r.kind in ('expression','history','individual','observation','candidate',
                              'extraction','reading','archived_expression')
               and (instr(r.payload,'"expression"')>0 or
                    (r.kind in ('extraction','reading') and r.field in ('aroma_tags','palate_tags','finish_tags')))"""
    if item is not None:
        sql += " and r.item=?"
    for rid, uid, scope, year, parent, release, raw, source_field, status, vintage, owner, kind in db.execute(
        sql + " order by r.id", (item,) if item is not None else ()
    ):
        data = json.loads(raw)
        if rid in removed:
            for offset in removed[rid]:
                data["observations"][offset]["withdrawn"] = True
        if kind == "reading":
            if data.get("identity_review"):
                continue
            data = data.get("answer")
        if not sense.attributable(data, uid):
            continue
        # Manual captures and the original survey answer sometimes have only a
        # term list. Never synthesize an observation from a decision or a proposal.
        if (kind in ("extraction", "reading") and source_field in check.TAG_FIELDS
                and not data.get("observations") and not data.get("expression")
                and sense.section(data.get("section", source_field)) == source_field):
            try:
                terms = observations.sensory_words(data.get("value"))
            except ValueError:
                continue
            data = dict(data, observations=[dict(expression=w, section=source_field) for w in terms])
        same = (
            kind != "reading"
            and scope == status
            and status in ("published", "vintage")
            and (year or None) == vintage
            and (parent or None) == owner
            and release == "{}"
            and data.get("result") == "confirmed"
            and not data.get("estimated")
            and data.get("grade", 1) == 1
            and not any(
                data.get(k) for k in ("market", "ml", "release", "risks", "reason_key", "next_evidence")
            )
        )
        direct = set()
        if same:
            def matches(obs):
                return sense.direct_observation(obs, uid, parent=owner, year=vintage)

            direct.update(expressions(data, uid, direct=matches))
        for field, word in expressions(data, uid):
            if source_field in check.TAG_FIELDS and source_field != field:
                continue
            if kind == "archived_expression" and (
                data.get("archive"), data.get("position"), uid, field, word
            ) in archived:
                continue
            yield uid, field, word, rid, scope, (field, word) in direct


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
    vocabulary = load_service_vocabulary()
    details = vocabulary.details

    @lru_cache(maxsize=16384)
    def resolve(category, country, field, word):
        return book.lookup(aliases.scope(category, field, word, country)).get("target")

    selected = {}
    for uid, field, word, rid, scope, same in records(db, item):
        cat, code, tags = items[uid]
        try:
            if sense.note(word):
                continue
            key = resolve(cat, code, field, word)
            if sense.impression_only(field, key):
                continue
        except ValueError:
            continue
        group = (uid, field, key)
        if key not in details or (group in selected and (selected[group]["scope_matches"] or not same)):
            continue
        stored = json.loads(tags[check.TAG_FIELDS.index(field)] or "[]") or []
        if any(vocabulary.spec["legacy_aliases"].get(tag, tag) == key for tag in stored):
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
    # SQLite otherwise walks every archived note on each single-product lookup.
    source = "record indexed by by_target" if item is not None else "record"
    sql = f"select item,field,payload from {source} where kind='archived_note'"
    if item is not None:
        sql += " and item=?"
    # An immutable reference can later acquire scope from the same archived line.
    seen = set()
    for uid, field, raw in db.execute(sql + " order by id desc", (item,) if item is not None else ()):
        data = json.loads(raw)
        marker = uid, field, data["archive"], data["position"], data["basis"]
        if marker not in seen:
            seen.add(marker)
            yield uid, field, data


def notes_for_item(db, row):
    """Surface an exact-vintage lead on its parent and unique matching child, never as a fact."""
    uid = row["id"]
    parent = row.get("wine_item_id")
    for source in (uid, parent) if parent else (uid,):
        for _, field, data in note_references(db, source):
            note = dict(data, field=field, review_only=True)
            year = data.get("source_vintage_year")
            scope = data.get("source_scope")
            if scope == "exact_vintage" and year:
                if row["publish_status"] == "vintage" and year == row["vintage_year"]:
                    note["scope_check"] = "year_matches"
                else:
                    note["scope_check"] = "different_vintage"
                if source != uid or row["publish_status"] == "published":
                    matches = db.execute("""
                        select v.id from item v join item p on p.id=v.wine_item_id
                        where p.id=? and p.publish_status='published' and v.publish_status='vintage'
                          and v.vintage_year=? and p.category='wine' and v.category='wine'
                          and p.producer_id is v.producer_id and p.style_key is v.style_key
                          and p.country_code is v.country_code limit 2""", (source, year)).fetchall()
                    if len(matches) == 1:
                        note["candidate_item"] = matches[0][0]
            elif scope == "NA_or_NV_product_general" and not year:
                note["scope_check"] = "general_only"
            else:
                note["scope_check"] = "verify_scope"
            if source != uid:
                if note.get("candidate_item") != uid:
                    continue
                note["source_item"] = source
            yield note


def interpretation(match):
    """Separate a spelling match, its source family and its optional picker label."""
    key = match.get("target")
    if not key:
        return dict(status=match["status"], candidates=match["candidates"])
    vocabulary = load_service_vocabulary()
    key = vocabulary.normalize([key])[0]
    source = vocabulary.source.get(key)
    if key in vocabulary.pending:
        status = "pending"
    elif not source:
        status = "display_only"
    elif key in vocabulary.hidden:
        status = "hidden"
    elif key in vocabulary.details:
        status = "detail"
    else:
        status = "representative"
    shown = vocabulary.targets[key]
    return dict(
        status=status,
        key=key,
        family_key=source.get("family_key") if source else None,
        display_key=shown if shown in vocabulary.groups else None,
    )


def by_item(db, uid):
    """Keep exact document links and scope on the same record, separate from stored tags."""
    result = defaultdict(list)
    scoped = set()
    for _, field, word, rid, scope, same in records(db, uid):
        result[field, word].append(rid)
        if same:
            scoped.add((field, word, rid))
    if not result:
        return []
    docs = {rid for (rid,) in db.execute(
        "select id from record where item=? and doc is not null", (uid,))}
    cat, country, *tags = db.execute("""
        select i.category,i.country_code,t.aroma_tags,t.palate_tags,t.finish_tags
        from item i left join tasting t on t.id=i.id where i.id=?""", (uid,)).fetchone()
    legacy = load_service_vocabulary().spec["legacy_aliases"]
    stored = {field: {legacy.get(tag, tag) for tag in (json.loads(raw or "[]") or [])}
              for field, raw in zip(check.TAG_FIELDS, tags)}
    book = aliases.Registry(db)
    rows = []
    for (field, word), refs in result.items():
        try:
            match = interpretation(book.lookup(aliases.scope(cat, field, word, country)))
        except ValueError:
            match = dict(status="invalid")
        key = match.get("key")
        matching = {rid for rid in refs if (field, word, rid) in scoped}
        rows.append(dict(field=field, expression=word, records=sorted(set(refs)), match=match,
                         already_in_section=key in stored[field] if key else None,
                         same_scope_records=sorted(matching),
                         same_scope_with_document=sorted(matching & docs),
                         review_only=True, **sense.meaning(word, key)))
    return rows
