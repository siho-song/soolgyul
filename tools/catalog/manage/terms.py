"""Dictionary issues are keyed by meaning and evidence, separately from bottle reviews."""

import json
from collections import Counter, defaultdict
from pathlib import PurePosixPath

from tools.catalog.evidence_import import history_payload, lines
from tools.catalog.evidence_store import digest
from tools.catalog.field_rules import check, dictionary_queue
from tools.catalog.manage import alias_queue, aliases, grape_names, history, review, store
from tools.catalog.sensory import expressions as sense
from tools.catalog.support import canonical_json as encode


def sensory_rows(row):
    uid = row.get("id")
    if not uid or not sense.attributable(row, uid):
        return
    for obs in ([row] if "candidate_keys" in row else row.get("observations", [])):
        if not sense.attributable(obs, uid) or not isinstance(obs.get("expression"), str) or not obs["expression"].strip():
            continue
        keep = {k: obs[k] for k in ("expression", "tag", "candidate_keys") if k in obs}
        field = sense.section(obs.get("section"))
        if field and all(r.get("field") not in aliases.TAGS or r["field"] == field for r in (row, obs)):
            keep["section"] = field
        yield dict(id=uid, observations=[keep])


def sensory_events(db):
    """Recover section counts only on an exact replay of the old, lossy projection.

    Events are immutable. Never join on expression alone or assign an individual
    event a guessed phase. The queue consumes the multiset, independent of order.
    """
    missing = Counter()
    explicit = Counter()
    for raw, in db.execute("select detail from event where kind='term_sensory' order by seq"):
        row = json.loads(raw)
        if any("section" in obs for obs in row["observations"]):
            explicit[encode(row)] += 1
            yield row
        else:
            missing[encode(row)] += 1
    if not missing:
        return
    phases = defaultdict(list)
    for path, content in db.execute("select path,content from archive_source where origin='collect'"):
        if not PurePosixPath(path).match("*_sensory_*/out_*.jsonl"):
            continue
        for line in history.read(db, content).splitlines():
            if not line.strip():
                continue
            for row in sensory_rows(json.loads(line)):
                if explicit and explicit[full := encode(row)]:
                    explicit[full] -= 1
                    continue
                field = row["observations"][0].pop("section", None)
                key = encode(row)
                if key in missing:
                    phases[key].append(field)
    for key, count in missing.items():
        fields = phases[key] if len(phases[key]) == count else [None] * count
        for field in fields:
            row = json.loads(key)
            if field:
                row["observations"][0]["section"] = field
            yield row


def seed(db, collect):
    for filename in ("registered.jsonl", "reviewed_links.jsonl"):
        for path in sorted(collect.glob("*/" + filename)):
            for _, row in lines(path):
                review.log(db, row["id"], filename, row)
    # Freeze only the observation fields needed to re-evaluate the term, never raw source text.
    for topic, keys in {
        "grape": ("id", "grape_variety_keys"),
        "making": ("id", "field", "value"),
        "dictionary": ("category", "domain", "key", "evidence_id", "item_ids", "issue", "reason"),
    }.items():
        for path in sorted(collect.glob(f"*_{topic}_evidence/inputs.jsonl")):
            for _, row in lines(path):
                review.log(db, None, "term_" + topic, {k: row[k] for k in keys if k in row})
    for path in sorted(collect.glob("*_sensory_*/out_*.jsonl")):
        for _, row in lines(path):
            for detail in sensory_rows(row):
                review.log(db, None, "term_sensory", detail)
    for path in sorted(collect.glob("*_dictionary_evidence/out_*.jsonl")):
        for _, row in lines(path):
            data, _ = history_payload(db, path.parent.name, row, Counter())
            review.log(db, None, "term_decisions", data)


def missing_grapes(db, uid, findings):
    """A vocabulary gap must remain reviewable even though the product write was rejected."""
    from tools.catalog.observations import reading

    new = False
    item = store.flat(store.product(db, uid))
    resolve = aliases.Registry(db).for_item(item)
    for entry in findings:
        if entry["field"] != "grape_variety_keys":
            continue
        if db.execute(
            "select 1 from event where kind='term_grape' and item=? and json_extract(detail,'$.finding')=?",
            (uid, entry["id"]),
        ).fetchone():
            continue
        keys = reading(json.loads(entry["reading"]), "grape_variety_keys", item=item, resolve=resolve)
        review.log(db, uid, "term_grape", dict(id=uid, finding=entry["id"], grape_variety_keys=keys))
        new = True
    if new:
        refresh(db)


def open_expressions(db, items):
    """Derive gaps from the original findings, so a later dictionary/alias can resolve them."""
    book = aliases.Registry(db)
    for uid, field, raw in db.execute(
        "select item,field,reading from finding where status in ('review','held')"
    ):
        if uid not in items or field not in aliases.TAGS:
            continue
        item = items[uid]
        try:
            words = set(alias_queue.tokens(field, json.loads(raw), finding=True))
        except (TypeError, ValueError):
            # Malformed observations are checked on the product.
            continue
        for word in words:
            if not isinstance(word, str) or not word.strip() or "://" in word or sense.note(word):
                continue
            try:
                result = book.lookup(aliases.scope(item["category"], field, word, item.get("country_code")))
            except ValueError:
                continue
            if result["status"] in ("missing", "reference_only", "conflict"):
                yield dict(
                    id=uid,
                    observations=[dict(expression=word, section=field, hints=result["candidates"])],
                )


def entries(db, items):
    def inputs(kind):
        if kind == "sensory":
            yield from sensory_events(db)
            yield from open_expressions(db, items)
            return
        for (raw,) in db.execute("select detail from event where kind=? order by seq", ("term_" + kind,)):
            yield json.loads(raw)

    sources = {key: inputs(key) for key in ("grape", "making", "dictionary", "sensory", "decisions")}
    rows = dictionary_queue.build(items, sources)
    grape_names.attach(db, rows)
    decisions = {}
    for (raw,) in db.execute("select detail from event where kind='term_review' order by seq"):
        decisions[json.loads(raw)["basis"]] = raw
    for row in rows:
        basis = row.pop("basis")
        route = row.pop("route")
        decision = decisions.get(basis)
        if decision:
            route = json.loads(decision)["route"]
        yield basis, (route, encode(row), decision)


def refresh(db):
    items = {uid: store.flat(json.loads(raw)) for uid, raw in db.execute("select id,current from products")}
    rows = dict(entries(db, aliases.audit_items(db, items)))
    db.execute("delete from term_review")
    db.executemany("insert into term_review values(?,?,?,?)", ((k, *v) for k, v in rows.items()))
    return len(rows)


def decide(db, basis, route, owner, reason, next_check):
    if not owner.strip() or not reason.strip() or (route == "held" and not next_check.strip()):
        raise ValueError("supply reviewer, reason and a next check for holds")
    if route not in ("held", "previous", "internal", "research", "excluded"):
        raise ValueError("unsupported dictionary decision")
    decision = dict(basis=basis, route=route, owner=owner, reason=reason, next_check=next_check)
    if (
        db.execute(
            "update term_review set route=?,decision=? where basis=? and decision is null",
            (route, encode(decision), basis),
        ).rowcount
        != 1
    ):
        raise ValueError("stale or already reviewed term")
    review.log(db, None, "term_review", decision)


def release(db, expected):
    """Admit a reviewed dictionary release only after rechecking products with those validators."""
    current = dict(db.execute("select path,body from dictionary"))
    change = store.books()
    if current.keys() != change.keys():
        raise ValueError("dictionary package incomplete")
    changed = [k for k in sorted(change) if change[k] != current[k]]
    stamp = digest(encode([current, change]).encode())
    if expected is None or not changed:
        return dict(changed=changed, basis=stamp)
    if (
        stamp != expected
        or db.execute(
            "select 1 from claim union all select 1 from delivery where receipt is null"
        ).fetchone()
    ):
        raise ValueError("dictionary changed or work pending")
    import datetime

    from tools.catalog.evidence_replay import replay
    from tools.catalog.field_rules import triage

    items = {uid: store.flat(json.loads(raw)) for uid, raw in db.execute("select id,current from products")}
    report = triage.inspection(aliases.audit_items(db, items), check.Vocab.load(), datetime.date.today().year)
    problems = report.review_items(include_gaps=True)
    store.backup(db, "dictionary release " + stamp[:12])
    for uid, reasons in problems.items():
        if reasons:
            review.flag(db, uid, *reasons)
    db.executemany("update dictionary set body=? where path=?", ((change[k], k) for k in changed))
    review.log(db, None, "dictionary_release", dict(changed=changed, basis=stamp))
    replay(db)
    count = refresh(db)
    store.check_books(db)
    return dict(changed=changed, terms=count)
