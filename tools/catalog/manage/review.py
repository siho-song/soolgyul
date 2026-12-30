"""Keep the inspection decision, its basis and the work queue in the same transaction."""

import csv
import datetime
import json

from tools.catalog import intake
from tools.catalog.evidence_store import SECRET
from tools.catalog.field_rules import check, triage, wine_review
from tools.catalog.field_rules.replay_snapshot import decode_export
from tools.catalog.manage import field_scope, store
from tools.catalog.support import canonical_json as encode


def log(db, uid, kind, detail):
    data = encode(detail)
    if SECRET.search(data) or "://" in data:
        raise ValueError("use document IDs, not private data in the review log")
    db.execute("insert into event(item,kind,detail) values(?,?,?)", (uid, kind, data))


def parent_conflicts(items, originals):
    """A parent rename revalidates even a vintage whose conflict predates the edit."""
    changed = {uid for uid, old in originals.items() if intake._family_changed(old, items[uid])}
    conflicts = {}
    for uid, child in items.items():
        parent = child.get("wine_item_id")
        if parent in changed:
            problems = check.vintage_link_problems(child, items[parent])
            if problems:
                conflicts.setdefault(parent, []).append(f"C5 {uid} {problems[0]}")
    return conflicts


def inspect(db, current, vocab, *, original=None):
    """Inspect the same producer and the entire affected wine family, including a staged parent."""
    row = store.flat(current)
    uid = row["id"]
    parent = row["wine_item_id"] or uid
    args = (uid, parent, parent, row["producer_id"])
    peers = db.execute(
        """select current from products where id in (
         select id from item where id=? or id=? or wine_item_id=? or (producer_id=? and publish_status='published'))
         """,
        args,
    )
    items = {}
    for (raw,) in peers:
        other = store.flat(json.loads(raw))
        items[other["id"]] = decode_export(other)
    items[uid] = decode_export(row)
    from tools.catalog.manage.aliases import audit_items

    audit = triage.inspection(audit_items(db, items), vocab, datetime.date.today().year, formatting=True)
    issues = audit.review_items(include_gaps=True).get(uid, [])
    if original is not None:
        issues.extend(parent_conflicts(items, {uid: original}).get(uid, ()))
    if row["publish_status"] == "vintage" and items.get(parent, {}).get("publish_status") != "published":
        issues.append("대표 상품 미공개")
    return issues, audit.formatting_items().get(uid, [])


def update(db, uid, revision, status, owner, memo, next_check=""):
    if status not in wine_review.ACTIVE | {"해소"} or not owner.strip():
        raise ValueError("unknown status or missing reviewer")
    if status == "보류" and not next_check.strip():
        raise ValueError("a hold needs a release condition")
    old = db.execute("select * from review where item=?", (uid,)).fetchone()
    if (old["revision"] if old else 0) != revision:
        raise ValueError("review changed; read current revision first")
    reasons = json.loads(old["reasons"]) if old else []
    if status == "해소":
        if not old or not memo.strip():
            raise ValueError("resolution needs a review and a reason")
        reasons, _ = inspect(db, store.product(db, uid), check.Vocab.load())
        if (
            reasons
            or db.execute("select 1 from incoming where id=?", (uid,)).fetchone()
            or db.execute(
                "select 1 from inspection where item=? and (identity_hold or scope_changed)", (uid,)
            ).fetchone()
            or db.execute("select 1 from finding where item=? and status='review'", (uid,)).fetchone()
        ):
            raise ValueError("unresolved findings")
    elif not old or old["status"] == "해소":
        store.product(db, uid)
        if not memo.strip():
            raise ValueError("missing review reason")
        reasons = [memo]
    log(
        db,
        uid,
        "review",
        dict(
            revision=revision + 1,
            status=status,
            owner=owner,
            memo=memo,
            next_check=next_check,
            reasons=reasons,
        ),
    )
    db.execute(
        """insert into review values(?,?,?,?,?,?,?) on conflict(item) do update set
        revision=excluded.revision,status=excluded.status,owner=excluded.owner,memo=excluded.memo,
        next_check=excluded.next_check,reasons=excluded.reasons""",
        (uid, revision + 1, status, owner, memo, next_check, encode(reasons)),
    )


def additions(prior, reasons):
    """An open review covers only the reasons already recorded for that product."""
    known = set(json.loads(prior["reasons"])) if prior and prior["status"] != "해소" else set()
    return [reason for reason in dict.fromkeys(reasons) if reason not in known]


def flag(db, uid, reason, *more):
    prior = db.execute("select * from review where item=?", (uid,)).fetchone()
    missing = additions(prior, (reason, *more))
    if not missing:
        return
    if prior:
        reasons = list(dict.fromkeys([*json.loads(prior["reasons"]), *missing]))
        db.execute(
            """update review set status=case when status in ('해소','반영 대기') then '재확인' else status end,
               revision=revision+1,reasons=? where item=?""",
            (encode(reasons), uid),
        )
    else:
        db.execute("insert into review values(?,1,'대기','','','',?)", (uid, encode(missing)))
    for added in missing:
        log(db, uid, "flag", dict(reason=added))


def refresh_fields(db, uid, row, formatting):
    detail = json.loads(db.execute("select detail from inspection where item=?", (uid,)).fetchone()[0])
    detail["formatting"] = formatting
    db.execute("update inspection set detail=? where item=?", (encode(detail), uid))
    findings = db.execute(
        """select field,status,json_extract(reading,'$.result') from finding where item=? order by id""",
        (uid,),
    )
    scope = field_scope.decisions(db, {uid: row})
    _, routes, _, _ = field_scope.plan(row, detail, findings, scope[uid])
    db.execute("delete from field_work where item=?", (uid,))
    db.executemany("insert into field_work values(?,?,?)", ((uid, k, v) for k, v in routes.items()))


def export(db, path):
    # A CSV has no write path back to the catalog. Never overwrite the old registers.
    if path.suffix != ".csv" or path.is_symlink():
        raise ValueError("choose a new CSV path")
    rows = db.execute("""select i.id,i.name_ko,i.category,i.vintage_year,r.* from review r
                         join item i on i.id=r.item order by status,name_ko,id""")
    with path.open("x", encoding="utf-8-sig", newline="") as f:
        out = csv.writer(f)
        out.writerow(
            [
                "대상 ID",
                "상품명",
                "주종",
                "연도",
                "상태",
                "담당",
                "처리 메모",
                "다음 확인 조건",
                "사유",
                "버전",
            ]
        )
        for r in rows:
            values = [
                r[k]
                for k in (
                    "id",
                    "name_ko",
                    "category",
                    "vintage_year",
                    "status",
                    "owner",
                    "memo",
                    "next_check",
                )
            ]
            values.extend((" / ".join(json.loads(r["reasons"])), r["revision"]))
            out.writerow(
                [
                    "'" + v if isinstance(v, str) and v.lstrip().startswith(("=", "+", "-", "@")) else v
                    for v in values
                ]
            )
    path.chmod(0o400)
