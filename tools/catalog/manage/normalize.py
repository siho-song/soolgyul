"""Read-only catalog rehearsal. Produce candidates, never grant approval or regrade a source."""

import csv
import datetime
import json
from collections import Counter, defaultdict
from decimal import Decimal, InvalidOperation

from tools.catalog import intake, observations
from tools.catalog.field_contract import FIELD_ROLE, TITLES, field_name, same_value
from tools.catalog.field_rules import check, triage
from tools.catalog.field_rules.replay_snapshot import decode_export
from tools.catalog.manage import aliases, review, store
from tools.catalog.manage.quality import csv_text, review_issues
from tools.catalog.normalization import labels
from tools.catalog.normalization.sensory_service_vocabulary import load_service_vocabulary
from tools.catalog.normalization.abv import ABV_FIELDS, bounds
from tools.catalog.normalization.names import display_names, replacements
from tools.catalog.sensory.level_source_grades import LEVELS
from tools.catalog.support import canonical_json as encode


def country_only(row):
    return bool(row.get("region_key") and row["region_key"] == (row.get("country_code") or "").lower())


def stored_patch(row, vocab, rules, resolve=None):
    """Re-read actual values only. Empty columns, sources, exclusions and immutable fields pass through."""
    after = {}
    limits = bounds(row)
    if not limits and any(row.get(k) is not None for k in ABV_FIELDS):
        raise ValueError("invalid_strength")
    if limits and not same_value(
        limits,
        bounds(
            observations.strength(f"{limits[0]}–{limits[1]}%" if row["abv_percent"] is None else limits[0])
        ),
    ):
        raise ValueError("strength changed on readback")
    for key, value in row.items():
        role = FIELD_ROLE[key]
        if role in (
            "identity",
            "revision",
            "review",
            "derived",
            "display_only",
            "excluded_price",
            "title",
            "strength",
        ):
            continue
        if value is None or value in ([], {}):
            continue
        # Historical root keys carry country precision only. Do not promote them
        # to a subregion or invent a finer location.
        if key == "region_key" and country_only(row):
            continue
        # Existing keys are not new observations. Validate their storage section without
        # reinterpreting an old impression as a newly collected aroma.
        if role == "sensory_term":
            clean = intake._storage_tags(key, value, vocab)
        else:
            clean = observations.reading(dict(field=key, value=value), key, item=row, resolve=resolve)
        if not same_value(value, clean):
            after[key] = clean
    for key, value in display_names(row, rules).items():
        if value != row.get(key):
            after[key] = value
    return after


def loss_reasons(row, updated, resolve=None):
    def grape(raw):
        return labels.grape(resolve("grape_variety_keys", raw) if resolve else raw)

    problems = []
    for key in row.keys() | updated.keys():
        before, after = row.get(key), updated.get(key)
        if same_value(before, after):
            continue
        if key in TITLES:
            old = before if key == "other_names" else [before]
            aliases = [updated.get("name_ko"), updated.get("name_en"), *updated.get("other_names", [])]
            kept = {labels.text(v) for v in aliases if v}
            if any(v and labels.text(v) not in kept for v in old or []):
                problems.append("name_or_alias_removed")
        elif key == "grape_variety_keys":
            if [grape(k) for k in before or []] != after:
                problems.append("grape_identity_changed")
        elif key == "grape_shares":
            amounts = {grape(k): v for k, v in (before or {}).items()}
            if len(amounts) != len(before or {}) or not same_value(amounts, after):
                problems.append("share_changed")
        elif FIELD_ROLE[key] in {"term", "sensory_term", "place", "process_measure"}:
            if (
                type(before) != type(after)
                or isinstance(before, (list, dict))
                and len(before) != len(after)
            ):
                problems.append("component_count_changed")
            elif FIELD_ROLE[key] == "sensory_term":
                if load_service_vocabulary().normalize(before) != after:
                    problems.append("component_changed")
            elif not same_value(
                observations.reading(dict(field=key, value=before), key, item=row, resolve=resolve), after
            ):
                problems.append("component_changed")
        else:
            problems.append("unexpected_change_" + key)
    return sorted(set(problems))


def candidate(current, row, vocab, rules, book=None):
    resolve = book.for_item(row) if book and book.rules else None
    patch = stored_patch(row, vocab, rules, resolve)
    if not patch:
        return row, []
    change = dict(id=row["id"], before={k: row[k] for k in patch}, after=patch)
    updated = store.flat(intake.prepare_change(current, change, vocab=vocab, rules=rules, resolve=resolve))
    problems = loss_reasons(row, updated, resolve)
    if stored_patch(updated, vocab, rules, book.for_item(updated) if resolve else None):
        problems.append("would_change_again")
    return updated, problems


def sensory_history(db):
    """Describe archived measurements without treating a panel mean as a direct integer response."""
    by_series = defaultdict(Counter)
    by_status = Counter()
    for key, raw in db.execute("""select field,payload from record where kind='observation'
                      and json_type(payload,'$.observations')='array'"""):
        for entry in json.loads(raw)["observations"]:
            if not isinstance(entry, dict) or entry.get("schema") != "sensory.v1":
                continue
            by_status[entry.get("status") or "unknown"] += 1
            group = by_series[entry.get("series") or "unknown"]
            if entry.get("field") != key:
                group["field_mismatch"] += 1
            elif entry.get("unit") != "score" or field_name(key) not in LEVELS:
                group["separate_measurement"] += 1
            else:
                try:
                    value = Decimal(str(entry["value"]))
                    low, high = map(lambda v: Decimal(str(v)), entry["scale"])
                    if (
                        not all(n.is_finite() for n in (value, low, high))
                        or not low < high
                        or not low <= value <= high
                    ):
                        raise ValueError()
                except (InvalidOperation, TypeError, KeyError, ValueError):
                    group["invalid"] += 1
                    continue
                if (low, high) != (1, 5):
                    group["different_scale"] += 1
                elif entry.get("method") != "direct" or value != int(value):
                    group["aggregate_or_decimal"] += 1
                else:
                    group["needs_source_review"] += 1
    return dict(series=by_series, status=by_status)


def inspect_all(db, vocab, rules):
    book = aliases.Registry(db)
    items = {}
    proposed = {}
    rejected = {}
    for uid, raw in db.execute("select id,current from products order by id"):
        current = json.loads(raw)
        row = store.flat(current)
        items[uid] = decode_export(row)
        try:
            new, problems = candidate(current, row, vocab, rules, book)
        except (ValueError, TypeError, OverflowError) as error:
            rejected[uid] = [str(error)]
            continue
        if problems:
            rejected[uid] = problems
        elif new is not row and not same_value(row, new):
            proposed[uid] = decode_export(new)
    if (
        not items
        or len(items) != db.execute("select count(*) from item").fetchone()[0]
        or db.execute("select id from item except select item from inspection limit 1").fetchone()
    ):
        raise ValueError("incomplete product coverage")
    return items, proposed, rejected


def blocked_items(db):
    return {
        r[0]
        for r in db.execute(
            "select item from blocked union select item from claim union select item from finding where status='review'"
        )
    }


def screen(items, proposed, rejected, vocab, blocked, *, repairs=()):
    """Recheck whole families together so simultaneous edits cannot hide a title collision."""
    year = datetime.date.today().year
    previous = review_issues(triage.inspection(items, vocab, year, formatting=False), items)
    for uid in list(proposed):
        repairing = uid in repairs and all(r.startswith("C6 ") for r in previous.get(uid, []))
        if uid in blocked or (uid in previous and not repairing):
            rejected[uid] = ["existing_hold_or_issue"]
            del proposed[uid]
    while proposed:
        combined = items | proposed
        issues = review_issues(triage.inspection(combined, vocab, year, formatting=False), combined)
        for parent, reasons in review.parent_conflicts(combined, {uid: items[uid] for uid in proposed}).items():
            issues.setdefault(parent, []).extend(reasons)
        invalid = issues.keys() & proposed.keys()
        # A collision also flags the *unchanged* sibling. Remove the edited member
        # first, then check the whole set again before treating siblings as new failures.
        remaining = issues.keys() - previous.keys() - proposed.keys()
        for uid in () if invalid else remaining:
            parent = items[uid].get("wine_item_id")
            if parent in proposed:
                invalid.add(parent)
            else:
                raise ValueError(f"normalization affected another product: {uid} {issues[uid]}")
        if not invalid:
            break
        for uid in invalid:
            rejected[uid] = issues.get(uid, ["new_family_issue"])
            del proposed[uid]
    return len(previous)


def review_note(issues, patch):
    if not issues:
        return "품종 별칭이 같은 품종을 뜻하는지 확인" if "grape_variety_keys" in patch else ""
    reasons = {
        "existing_hold_or_issue": "기존 상품 검수·보류 또는 진행 중인 작업 확인",
        "new_family_issue": "대표 상품을 정제하면 연결된 빈티지와 충돌",
        "C3 duplicate grape or alias": "C3 같은 품종이나 별칭이 중복됨",
        "alias_requires_review": "확인된 품종 동의어와 연결되지 않아 원래 표기 보존",
        "title_conflict": "다른 상품 검색명과 겹치거나 출시 구분 표기가 달라짐",
        "unsupported_change": "상품명·품종 범위 밖의 변경",
        "invalid_strength": "단일 도수와 범위 확인",
    }
    return " / ".join(
        reasons.get(reason.split(" ", 1)[0], reasons.get(reason, reason)) for reason in issues
    )


def write_csv(out, items, edits, rejected, *, approved=False):
    if out.suffix != ".csv" or out.is_symlink() or out.exists():
        raise ValueError("choose a new private CSV path")
    with out.open("x", encoding="utf-8-sig", newline="") as stream:
        out.chmod(0o600)
        writer = csv.writer(stream)
        writer.writerow(
            ["상품 ID", "주종", "범위", "원래 상품명", "구분", "원래 값", "정제 후보", "검수 이유"]
        )
        for uid in sorted(edits.keys() | rejected.keys()):
            row = items[uid]
            patch = edits.get(uid, {})
            writer.writerow(
                [
                    csv_text(uid),
                    row["category"],
                    row["publish_status"],
                    csv_text(row["name_ko"]),
                    "검수" if uid in rejected else "후보",
                    encode({k: row[k] for k in patch}),
                    encode(patch),
                    csv_text(review_note(rejected.get(uid), {} if approved else patch)),
                ]
            )
    out.chmod(0o400)


def simulate(db, out=None):
    store.check_books(db)
    fields = {*store.ITEM, *store.TASTING, *store.PRODUCER, "has_profile"}
    if fields != FIELD_ROLE.keys():
        raise ValueError(f"check unmapped storage fields: {fields ^ FIELD_ROLE.keys()}")
    if out and (out.suffix != ".csv" or out.is_symlink() or out.exists()):
        raise ValueError("choose a new private CSV path")
    vocab = check.Vocab.load()
    items, proposed, rejected = inspect_all(db, vocab, replacements())
    blocked = blocked_items(db)
    baseline = screen(aliases.audit_items(db, items), proposed, rejected, vocab, blocked)
    edits = {
        uid: {k: v for k, v in new.items() if not same_value(items[uid].get(k), v)}
        for uid, new in proposed.items()
    }
    if out:
        write_csv(out, items, edits, rejected)
    split = defaultdict(Counter)
    for uid, row in items.items():
        split[row["category"]][
            "review" if uid in rejected else "candidate" if uid in edits else "unchanged"
        ] += 1
    return dict(
        products=len(items),
        unchanged=len(items) - len(edits) - len(rejected),
        review=len(rejected),
        candidates=len(edits),
        by_category=split,
        candidate_groups=Counter(
            "grape_alias" if "grape_variety_keys" in patch else "title_only" for patch in edits.values()
        ),
        country_only=Counter(row["category"] for row in items.values() if country_only(row)),
        changed_fields=Counter(k for edit in edits.values() for k in edit),
        review_reasons=Counter(
            reason.split(" ", 1)[0] for reasons in rejected.values() for reason in reasons
        ),
        existing_rule_issues=baseline,
        roles=FIELD_ROLE,
        history=sensory_history(db),
    )
