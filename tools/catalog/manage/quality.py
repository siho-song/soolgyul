"""Audit current facts and reconcile derived queues. Never rewrite a product or confirm a finding."""

import csv
import datetime
import json
from collections import Counter, defaultdict
from contextlib import nullcontext

from tools.catalog import queue_import
from tools.catalog.dictionary.item_facts import grape_issues
from tools.catalog.field_rules import check, triage
from tools.catalog.field_rules.replay_snapshot import decode_export
from tools.catalog.manage import (
    aliases,
    constraints,
    field_scope,
    review,
    sensory_history,
    store,
    terms,
)
from tools.catalog.normalization.abv import AlcoholStrength
from tools.catalog.sensory import expressions as sense
from tools.catalog.sensory.level_source_grades import DISPLAY
from tools.catalog.support import canonical_json as encode


def strength_clues(db, item=None):
    """Report clues for comparison only. An observation may be for another market or vintage."""
    sql = """select r.id,r.item,r.scope,r.payload,i.abv_percent
             from record r join item i on i.id=r.item
             where r.field='abv_percent' and r.kind='observation' and i.abv_percent is not null"""
    if item is not None:
        sql += " and r.item=?"
    for rid, uid, scope, raw, point in db.execute(
        sql + " order by r.id", (item,) if item is not None else ()
    ):
        data = json.loads(raw)
        if not any(data.get(k) is not None for k in ("abv_min_percent", "abv_max_percent")):
            continue
        try:
            span = AlcoholStrength.from_fields(data)
        except ValueError:
            yield uid, "범위 형식 확인", f"근거 {rid} ({scope})"
            continue
        # Multiplication avoids manufacturing or storing a replacement point.
        if not span.contains(point):
            why = "범위 밖"
        elif abs(point * 2 - span.low - span.high) < 1e-9:
            why = "중간값 일치"
        else:
            why = "범위 안"
        upper = "미만" if span.upper_exclusive else "이하"
        yield (
            uid,
            why,
            f"{why} · 현재 {point}% · 근거 {rid} ({scope}) {span.low}% 이상 {span.high}% {upper} · 동일 출시분 여부 확인",
        )


def sensory_clues(db, item=None):
    """One archived example per missing detail and phase. Identity still requires review."""
    for hit in sensory_history.suggestions(db, item):
        reason = "같은 범위의 기존 조사와 대조" if hit["scope_matches"] else "동일 상품과 출시분인지 확인"
        yield hit["item"], hit["field"], (
            f"근거 {hit['record']} ({hit['scope']}) · {hit['expression']} · {hit['key']} · {reason}"
        )


def csv_text(value):
    if isinstance(value, str) and value.lstrip().startswith(("=", "+", "-", "@")):
        return "'" + value
    return value


def defects(report, items):
    for code, hits in report.hits.items():
        if code == "C4":
            for uid in sorted({r[0] for r in hits}):
                for kind, reason in grape_issues(items[uid], review=True):
                    yield (
                        uid,
                        "비율 누락 의심" if kind == "incomplete_total" else "수치·비율 오류",
                        code,
                        kind,
                        reason,
                    )
            continue
        rule = check.RULE_BY_ID[code]
        group = rule.kind
        if code in ("C1", "C2", "C3", "C6", "S2"):
            group = "사전·키 연결"
        elif code in ("N1", "N3", "N8", "N9", "N10", "C7", "S1"):
            group = "수치·범위 검수"
        for uid, _, reason in hits:
            yield uid, group, code, code, reason or rule.title


def field_changes(db, items, held, note, *, next_steps=None, blocked=None):
    if blocked is None:
        blocked = {uid for uid, in db.execute("select item from blocked")}
    scopes = field_scope.decisions(db, items)
    current = defaultdict(dict)
    for uid, key, route in db.execute("select item,field,route from field_work"):
        current[uid][key] = route
    findings = defaultdict(list)
    for uid, key, status, result in db.execute(
        "select item,field,status,json_extract(reading,'$.result') from finding order by id"
    ):
        findings[uid].append((key, status, result))
    routes = Counter()
    upsert, remove = [], []
    for uid, raw, identity, changed in db.execute(
        "select item,detail,identity_hold,scope_changed from inspection order by item"
    ):
        item = items[uid]
        detail = json.loads(raw)
        if uid in held:
            detail["held"] = held[uid]
        if identity or changed:
            note(uid, "식별 보류", "identity", "scope_changed" if changed else "identity")
        if not item["has_profile"]:
            note(uid, "시음 프로필 없음", "profile", "profile")
        gaps, planned, notes, other = field_scope.plan(item, detail, findings.get(uid, ()), scopes.get(uid, {}))
        if next_steps is not None:
            core, _ = triage.missing(item)
            for key in sorted(core):
                step = field_scope.next_step(
                    key, planned.get(key), blocked=uid in blocked, notes=notes, other=other,
                    decisions=scopes.get(uid, {}),
                )
                next_steps[step][key] += 1
                note(uid, "핵심 항목별 다음 작업", key, key, step, planned.get(key, ""))
        for key in sorted(other):
            note(uid, "다른 항목 보류 사유 분리", key, key, "상품 식별과 항목별 보류는 별도 유지", planned.get(key, ""))
        for key, (state, reason) in notes.items():
            group = "일부 확인" if state == "partial" else "적용 제외"
            note(uid, group, key, key, reason, planned.get(key, ""))
        for key, kind in sorted(gaps.items()):
            if key in notes:
                continue
            route = planned[key]
            if kind == "display_only":
                note(uid, "감각 추정", key, key, str(item[DISPLAY][key]), route)
            elif kind == "excluded_price":
                note(uid, "가격 추정 제외", key, key, route=route)
            elif kind == "alongside":
                note(uid, "추가 확인", key, key, route=route)
            else:
                note(uid, "자료 없음", key, key, route=route)
        for key, route in planned.items():
            routes[route] += 1
            if current[uid].get(key) != route:
                upsert.append((uid, key, route))
        remove.extend((uid, k) for k in current[uid].keys() - planned.keys())
    return routes, upsert, remove


def photo_clues(items, groups):
    """A parent and its own vintages can use the same picture."""
    facts = {"category": "주종", "producer_id": "생산자", "style_key": "종류", "country_code": "국가",
             "abv_percent": "도수", "age_statement_years": "숙성 연수", "rice_polishing_percent": "정미율"}
    for group in groups:
        rows = [items[uid] for uid in group]
        families = {row["wine_item_id"] if row["category"] == "wine" and row["publish_status"] == "vintage"
                    and row.get("wine_item_id") else row["id"] for row in rows}
        if len(families) == 1:
            continue
        differences = [label for key, label in facts.items()
                       if len({row[key] for row in rows if row.get(key) is not None}) > 1]
        for uid in group:
            others = ", ".join(k for k in group if k != uid)
            reason = (", ".join(differences) + " 차이") if differences else "라벨과 판본 대조"
            yield uid, "상품 사진 중복 후보", "media", reason, f"{reason} · 함께 볼 상품 {others}", "참고"


def summarize(db, items, report, statuses, held, out, blocked, photo_groups=()):
    next_steps = defaultdict(Counter)
    rows = Counter()
    affected = defaultdict(set)
    scopes = defaultdict(Counter)
    categories = defaultdict(Counter)
    counts = defaultdict(Counter)
    with out.open("x", encoding="utf-8-sig", newline="") if out else nullcontext() as stream:
        writer = csv.writer(stream) if stream else None
        if writer:
            out.chmod(0o600)
            writer.writerow(
                [
                    "상품 ID",
                    "상품명",
                    "빈티지",
                    "주종",
                    "범위",
                    "품질 분류",
                    "항목·규칙",
                    "세부 사유",
                    "작업 경로",
                    "기존 상품 검수 상태",
                ]
            )

        def note(uid, group, field, key, reason="", route=""):
            rows[group] += 1
            affected[group].add(uid)
            categories[items[uid]["category"]][group] += 1
            scopes[items[uid]["publish_status"]][group] += 1
            counts[group][key] += 1
            if writer:
                writer.writerow(
                    [
                        csv_text(uid),
                        csv_text(items[uid]["name_ko"]),
                        items[uid].get("vintage_year"),
                        items[uid]["category"],
                        items[uid]["publish_status"],
                        group,
                        field,
                        csv_text(reason),
                        route,
                        statuses.get(uid, ""),
                    ]
                )

        for event in defects(report, items):
            note(*event)
        for event in photo_clues(items, photo_groups):
            note(*event)
        for uid, row in items.items():
            for key in row.get("aroma_tags") or ():
                if sense.impression_only("aroma_tags", key):
                    note(uid, "향과 구분할 기존 표현", "aroma_tags", key, key, "참고")
        for uid, why, reason in strength_clues(db):
            note(uid, "도수 원문 대조", "abv_percent", why, reason, "참고")
        for uid, field, reason in sensory_clues(db):
            note(uid, "세부 감각 대조", field, field, reason, "참고")
        routes, upsert, remove = field_changes(db, items, held, note, next_steps=next_steps, blocked=blocked)
    if out:
        out.chmod(0o400)
    return (
        dict(
            products=len(items),
            core_next=next_steps,
            scope=Counter(r["publish_status"] for r in items.values()),
            rows=rows,
            affected={k: len(v) for k, v in affected.items()},
            details=counts,
            by_category=categories,
            by_scope=scopes,
            routes=routes,
        ),
        upsert,
        remove,
    )


def review_issues(report, items):
    issues = report.review_items(include_gaps=True)
    for uid, row in items.items():
        if (
            row["publish_status"] == "vintage"
            and items.get(row["wine_item_id"], {}).get("publish_status") != "published"
        ):
            issues.setdefault(uid, []).append("대표 상품 미공개")
    return issues


def scan(db, *, apply=False, out=None, photos=False):
    store.check_books(db)
    if out and (out.suffix != ".csv" or out.is_symlink() or out.exists()):
        raise ValueError("use a new private CSV path")
    if apply and db.execute("select 1 from assignment where status='active'").fetchone():
        raise ValueError("finish active assignments first")
    version = db.execute("select version from catalog_meta").fetchone()[0]
    held, old = queue_import.restrictions(db) if version < store.VERSION else ({}, {})
    # Normal scans only refresh derived queues. Pending bottles stay out of
    # available via blocked. A schema upgrade still needs a settled catalog.
    # Version 2 has the current schema. Raising its minimum writer version only
    # protects the local queue, without modifying products or pending deliveries.
    upgrading = version < 2 or bool(old)
    if apply and upgrading and db.execute("select 1 from delivery where receipt is null").fetchone():
        raise ValueError("finish pending deliveries before upgrading the catalog")
    items = {
        uid: decode_export(store.flat(json.loads(raw)))
        for uid, raw in db.execute("select id,current from products order by id")
    }
    if (
        not items
        or db.execute(
            "select 1 from item i left join inspection s on s.item=i.id where s.item is null limit 1"
        ).fetchone()
    ):
        raise ValueError("incomplete inspection coverage")
    items = aliases.audit_items(db, items)
    report = triage.inspection(items, check.Vocab.load(), datetime.date.today().year, formatting=True)
    formatting = report.formatting_items()
    format_changes = [
        (encode(formatting.get(uid, [])), uid)
        for uid, prior in db.execute("select item,json_extract(detail,'$.formatting') from inspection")
        if (json.loads(prior) if prior else []) != formatting.get(uid, [])
    ]
    issues = review_issues(report, items)
    prior = {row["item"]: row for row in db.execute("select item,status,reasons from review")}
    statuses = {uid: row["status"] for uid, row in prior.items()}
    additions = {
        uid: missing for uid, reasons in issues.items()
        if (missing := review.additions(prior.get(uid), reasons))
    }
    new = sum(uid not in prior for uid in additions)
    reopened = sum(statuses.get(uid) == "해소" for uid in additions)
    terms_now = dict(terms.entries(db, items))
    previous = {k: tuple(v) for k, *v in db.execute("select basis,route,detail,decision from term_review")}
    changed_terms = [k for k, v in terms_now.items() if previous.get(k) != v]
    removed_terms = previous.keys() - terms_now.keys()
    blocked = {uid for uid, in db.execute("select item from blocked")} | additions.keys()
    groups = ()
    if photos:
        from tools.catalog.manage import develop

        groups = develop.photo_groups(db)
    summary, upsert, remove = summarize(db, items, report, statuses, held, out, blocked, groups)
    delta = dict(
        upserts=len(upsert),
        formatting_updates=len(format_changes),
        removed=len(remove),
        new_reviews=new,
        reopened_reviews=reopened,
        updated_reviews=len(additions) - new - reopened,
        term_updates=len(changed_terms),
        term_removed=len(removed_terms),
        upgrade=upgrading,
        writer_update=version < store.VERSION,
    )
    summary.update(issues=len(issues), terms=len(terms_now), delta=delta, applied=False)
    if not apply or not any(delta.values()):
        return summary
    summary["backup"] = store.backup(db, "catalog quality and local queue consolidation").name
    if delta["upgrade"]:
        queue_import.retire_queue(db, held, old)
        constraints.install(db)
    if delta["writer_update"]:
        db.execute("update catalog_meta set version=?", (store.VERSION,))
    db.executemany(
        "update inspection set detail=json_set(detail,'$.formatting',json(?)) where item=?", format_changes
    )
    db.executemany("delete from field_work where item=? and field=?", remove)
    db.executemany(
        """insert into field_work values(?,?,?) on conflict(item,field)
                    do update set route=excluded.route""",
        upsert,
    )
    for uid, reasons in additions.items():
        review.flag(db, uid, *reasons)
    db.executemany("delete from term_review where basis=?", ((k,) for k in removed_terms))
    db.executemany(
        """insert into term_review values(?,?,?,?) on conflict(basis) do update set
                   route=excluded.route,detail=excluded.detail,decision=excluded.decision""",
        ((k, *terms_now[k]) for k in changed_terms),
    )
    if dict(db.execute("select route,count(*) from field_work group by route")) != dict(summary["routes"]):
        raise ValueError("routing readback mismatch")
    review.log(db, None, "quality", delta)
    summary["applied"] = True
    return summary
