"""Local catalog operations. The only remote reader is develop. SQL is never executed here."""

import argparse
import json
from pathlib import Path

from tools.catalog.manage import (
    alias_queue,
    aliases,
    bootstrap,
    changes,
    develop,
    field_scope,
    grape_names,
    grape_service,
    history,
    normalize,
    quality,
    reference,
    review,
    sensory_archive,
    sensory_history,
    standardize,
    store,
    terms,
    work,
)
from tools.catalog.support import canonical_json as encode


def status(db):
    pending = db.execute("select count(*) from delivery where receipt is null").fetchone()[0]
    return dict(
        development_drift=dict(db.execute("select kind,count(*) from incoming group by 1")),
        identity_holds=db.execute("select count(*) from inspection where identity_hold").fetchone()[0],
        scope_changed=db.execute("select count(*) from inspection where scope_changed").fetchone()[0],
        products=dict(db.execute("select publish_status,count(*) from item group by 1")),
        dictionary=dict(db.execute("select route,count(*) from term_review group by 1")),
        review=dict(db.execute("select status,count(*) from review group by 1")),
        fields=dict(db.execute("select route,count(*) from field_work group by 1")),
        available=dict(db.execute("select field,count(*) from available group by 1")),
        assignments=dict(db.execute("select status,count(*) from assignment group by 1")),
        findings=dict(db.execute("select status,count(*) from finding group by 1")),
        development_pending_count=pending,
        development_pending_truncated=pending > 10,
        development_pending=[
            r[0]
            for r in db.execute(
                "select batch from delivery where receipt is null order by created,batch limit 10"
            )
        ],
        references=dict(db.execute("select kind,count(*) from reference group by 1")),
    )


def show(db, uid):
    from tools.catalog.manage.work import identity
    from tools.catalog.sensory.bottle_observation import current_values

    current = store.flat(store.product(db, uid))
    scope = field_scope.decisions(db, {uid: current})[uid]
    detail = json.loads(db.execute("select detail from inspection where item=?", (uid,)).fetchone()[0])
    _, _, notes, other = field_scope.plan(current, detail, [], scope)
    return dict(
        product=current,
        field_scope=notes,
        unrelated_holds=sorted(other),
        grape_names=grape_names.for_item(db, current, aliases=aliases.Registry(db)),
        strength_clues=[detail for _, _, detail in quality.strength_clues(db, uid)],
        observed_values=current_values(db, uid),
        sensory_expressions=sensory_history.by_item(db, uid),
        archived_notes=list(sensory_history.notes_for_item(db, current)),
        sensory_clues=list(sensory_history.suggestions(db, uid)),
        historical_sources=db.execute(
            "select count(distinct content) from archive_position where item=?", (uid,)
        ).fetchone()[0],
        catalog_identity=identity(current),
        work=dict(db.execute("select field,route from field_work where item=?", (uid,))),
        inspection=[
            dict(identity_hold=bool(a), scope_changed=bool(b), **json.loads(raw))
            for a, b, raw in db.execute(
                "select identity_hold,scope_changed,detail from inspection where item=?", (uid,)
            )
        ],
        claims=dict(db.execute("select field,job from claim where item=?", (uid,))),
        delivery=[
            dict(r) for r in db.execute("select batch,created,receipt from delivery where item=?", (uid,))
        ],
        review=[dict(r) for r in db.execute("select * from review where item=?", (uid,))],
        findings=[dict(r) for r in db.execute("select * from finding where item=?", (uid,))],
        events=[dict(r) for r in db.execute("select * from event where item=? order by seq", (uid,))],
    )


def run(db, a):
    if a.action == "aliases":
        return alias_queue.scan(db, a.out)
    if a.action == "alias":
        return aliases.decide(
            db,
            a.category,
            a.field,
            a.word,
            country=a.country,
            region=a.region,
            mode=a.mode,
            target=a.target,
            owner=a.owner,
            reason=a.reason,
            expected=a.accept,
        )
    if a.action == "grape-group":
        return grape_names.group_items(db, a.key)
    if a.action == "grape-service":
        return grape_service.export(db, a.out, a.accept)
    if a.action == "grape-names":
        return grape_names.register(db, a.accept)
    if a.action == "standardize":
        return standardize.run(db, a.accept, a.owner, a.reason, a.out)
    if a.action == "normalize":
        return normalize.simulate(db, a.out)
    if a.action == "index-senses":
        return sensory_archive.index(db, apply=a.apply, notes_only=a.notes_only)
    if a.action == "quality":
        return quality.scan(db, apply=a.apply, out=a.out, photos=a.photos)
    if a.action == "sources":
        return history.sources(db, item=a.item, match=a.match, limit=a.limit)
    if a.action == "restore-source":
        return history.restore(db, a.key, a.path, position=a.position)
    if a.action == "verify-sources":
        return history.verify(db)
    if a.action == "status":
        return status(db)
    if a.action == "show":
        return show(db, a.id)
    if a.action == "verify":
        return bootstrap.verify(db)
    if a.action == "dev-check":
        return develop.compare(db)
    if a.action == "term":
        terms.decide(db, a.basis, a.route, a.owner, a.reason, a.next_check)
    elif a.action == "dictionary":
        return terms.release(db, a.accept)
    elif a.action == "review":
        review.update(db, a.id, a.revision, a.status, a.owner, a.reason, a.next_check)
    elif a.action == "reviews":
        review.export(db, a.path)
    elif a.action == "cancel":
        work.cancel(db, a.job)
    elif a.action == "packet":
        return work.export_packet(db, a.path)
    elif a.action == "consider":
        return dict(finding=changes.consider(db, a.record))
    elif a.action in ("decide", "decide-many"):
        decide = changes.decide if a.action == "decide" else changes.decide_many
        return decide(db, a.findings, owner=a.owner, reason=a.reason, expected=a.accept)
    elif a.action == "resolve-identity":
        changes.resolve_identity(db, a.finding, a.owner, a.reason)
    elif a.action == "reject":
        changes.reject(db, a.finding, a.reason, a.owner)
    elif a.action == "dev-sql":
        sql = develop.render(db, a.batch)
        with a.out.open("x") as f:
            f.write(sql)
    elif a.action == "confirm":
        return develop.confirm(db, a.batch)
    return dict(action=a.action, ok=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--db", type=Path, default=store.DATABASE)
    command = parser.add_subparsers(dest="action", required=True)
    for name in ("status", "verify", "dev-check"):
        command.add_parser(name)
    for name in ("reviews", "metadata", "packet"):
        command.add_parser(name).add_argument("path", type=Path)
    command.add_parser("normalize").add_argument("--out", type=Path)
    clean = command.add_parser("standardize")
    clean.add_argument("--accept")
    clean.add_argument("--out", type=Path)
    clean.add_argument("--owner")
    clean.add_argument("--reason")
    index = command.add_parser("index-senses")
    index.add_argument("--apply", action="store_true")
    index.add_argument("--notes-only", action="store_true",
                       help="append editorial note pointers only, excluding busy product families")
    audit = command.add_parser("quality")
    audit.add_argument("--apply", action="store_true")
    audit.add_argument("--out", type=Path)
    audit.add_argument("--photos", action="store_true", help="compare DEV photo metadata for review only")
    init = command.add_parser("initialize")
    init.add_argument("view", type=Path)
    init.add_argument("metadata", type=Path)
    command.add_parser("verify-sources")
    sources = command.add_parser("sources")
    sources.add_argument("--item")
    sources.add_argument("--match", default="")
    sources.add_argument("--limit", type=int, default=100)
    restore = command.add_parser("restore-source")
    restore.add_argument("key", type=int)
    restore.add_argument("path", type=Path)
    restore.add_argument("--position", type=int)
    command.add_parser("show").add_argument("id")
    command.add_parser("cancel").add_argument("job")
    command.add_parser("consider").add_argument("record", type=int)
    decisions = [command.add_parser(name) for name in ("decide", "decide-many")]
    for decision in decisions:
        decision.add_argument("findings", type=int, nargs="+")
        decision.add_argument("--accept", help="digest of the inspected preview")
    reject = command.add_parser("reject")
    reject.add_argument("finding", type=int)
    change = command.add_parser("review")
    change.add_argument("id")
    change.add_argument("revision", type=int)
    change.add_argument("status")
    change.add_argument("--next-check", default="")
    command.add_parser("aliases").add_argument("--out", type=Path)
    alias = command.add_parser("alias")
    for arg in ("category", "field", "word"):
        alias.add_argument(arg)
    for arg in ("country", "region", "target", "accept"):
        alias.add_argument("--" + arg)
    alias.add_argument("--mode", choices=aliases.MODES)
    alias.add_argument("--owner", default="")
    alias.add_argument("--reason", default="")
    command.add_parser("grape-group").add_argument("key")
    grapes = command.add_parser("grape-service")
    grapes.add_argument("--accept")
    grapes.add_argument("--out", type=Path)
    command.add_parser("grape-names").add_argument("--accept")
    command.add_parser("dictionary").add_argument("--accept")
    term = command.add_parser("term")
    term.add_argument("basis")
    term.add_argument("route")
    term.add_argument("--next-check", default="")
    resolve = command.add_parser("resolve-identity")
    resolve.add_argument("finding", type=int)
    for sub in (*decisions, reject, change, term, resolve):
        sub.add_argument("--owner", required=True)
        sub.add_argument("--reason", required=True)
    sql = command.add_parser("dev-sql")
    sql.add_argument("batch")
    sql.add_argument("out", type=Path)
    command.add_parser("confirm").add_argument("batch")
    a = parser.parse_args()
    if a.action == "initialize":
        result = bootstrap.initialize(a.view, a.metadata, a.db)
    elif a.action == "metadata":
        return reference.export(a.path)
    else:
        write = a.action in {
            "cancel",
            "review",
            "decide",
            "reject",
            "confirm",
            "consider",
            "dev-check",
            "resolve-identity",
        }
        write = (
            write
            or (a.action == "decide-many" and a.accept is not None)
            or a.action == "term"
            or a.action in {"dictionary", "standardize", "grape-names", "alias"}
            and a.accept is not None
        )
        write = write or a.action in ("quality", "index-senses") and a.apply
        with store.connect(
            a.db, write=write, validate=a.action != "dictionary", upgrading=a.action == "quality"
        ) as db:
            result = run(db, a)
    print(encode(result))


if __name__ == "__main__":
    main()
