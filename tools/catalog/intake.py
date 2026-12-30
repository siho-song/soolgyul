"""검수된 기존 상품 변경분을 정제하고 일괄 적용한다. 기본은 미리보기다.

python -m tools.catalog.intake changes.jsonl [--db .../rows.sqlite3] [--state VIEW --apply]
python -m tools.catalog.intake changes.jsonl --state VIEW --sql apply.sql
python -m tools.catalog.intake --separate-estimates [--db .../rows.sqlite3] [--apply]
한 줄은 {"id":"...", "before":{"body":null,"level_sources":{}},
         "after":{"body":3,"level_sources":{"body":1}}, "guard":{"category":"wine"}}.
before는 바꾸는 필드의 저장값이다. 도수 원문 abv_text에는 기존 도수 세 칸을 대조한다.
"""
import argparse
import datetime
import json
import os
from pathlib import Path
import subprocess

from tools.catalog.dictionary.item_facts import PRICE, grape_issues, grape_key, price_problem
from tools.catalog.field_rules import check, making_evidence as making
from tools.catalog.local_rows import _open_catalog
from tools.catalog.support import read_json
from tools.catalog.normalization.abv import ABV_FIELDS, ABV_MAX, bounds, parse_abv
from tools.catalog.normalization.names import display_names, replacements
from tools.catalog.normalization import labels
from tools.catalog.normalization.sensory_service_vocabulary import load_service_vocabulary
from tools.catalog.sensory.level_source_grades import BOTTLE, DISPLAY, LEVELS, separate_estimates, stored_grade

from tools.catalog.field_contract import same_value as _same_value
from tools.catalog.field_contract import (
    BLEND, FACT_GROUPS, HOLD_FIELDS, PLACE, PROFILE, STRENGTH, TITLES, WRITABLE,
)


def _strength(item):
    held = item.get("abv_needs_review", False)
    if type(held) is not bool or item.get("upper_exclusive", False) is not False:
        raise ValueError("invalid ABV review flag or open range")
    if all(item.get(k) is None for k in ABV_FIELDS) and not held:
        return
    limits = bounds(item)
    if not limits or (limits[1] > ABV_MAX and not held):
        raise ValueError("invalid or unreviewed ABV")
    point = item.get("abv_percent")
    if point is not None and (type(point) not in (float, int) or round(point, 2) != point):
        raise ValueError("invalid ABV precision")


def _profile(row, patch):
    axes = patch.keys() & set(LEVELS)
    if not axes and "level_sources" not in patch:
        return
    old = row.get("level_sources") or {}
    grades = patch.get("level_sources")
    if not isinstance(old, dict) or not isinstance(grades, dict) or not axes:
        raise ValueError("level_sources must accompany the measured fields")
    if any(k not in axes and (k not in old or old[k] != v) for k, v in grades.items()):
        raise ValueError("unrelated level_sources")
    merged = old.copy()
    for axis in axes:
        grade = stored_grade(grades.get(axis))
        if grade != BOTTLE or patch[axis] is None:
            raise ValueError(f"{axis}: only a bottle reading with its grade may be collected")
        merged[axis] = grade
    patch["level_sources"] = merged


def _dependencies(patch):
    return set().union(*(group for group in FACT_GROUPS if group & patch.keys()))


class InvalidCatalogFacts(ValueError):
    def __init__(self, hits):
        self.rules = frozenset(hits)
        super().__init__(", ".join(f"{rule} {rows[0][2]}" for rule, rows in hits.items()))


def _validate(item, patch, vocab):
    """Check a complete affected group without requiring unrelated legacy repairs."""
    touched = set(patch)
    holds = item.get("fit_review_fields") or []
    if "fit_review_fields" in patch and (
        not isinstance(patch["fit_review_fields"], list)
        or any(not isinstance(k, str) or k not in HOLD_FIELDS for k in holds)
        or len(set(holds)) != len(holds)
    ):
        raise ValueError("invalid fit_review_fields")
    if STRENGTH & touched:
        _strength(item)
    if PRICE & touched and item.get("suggested_price_estimated"):
        raise ValueError("cannot collect estimated prices")
    for key in touched & (PLACE | {"style_key"}):
        if patch[key] is not None and (not isinstance(patch[key], str) or not patch[key].strip()):
            raise ValueError(key)
    for key in touched & {*check.TAG_FIELDS, "grape_variety_keys", making.INGREDIENTS, "production_process_keys"}:
        if not isinstance(item[key], list):
            raise ValueError(key)
    for key in touched & {"grape_shares", "making_amounts"}:
        if not isinstance(patch[key], dict):
            raise ValueError(key)

    # Use the audit's own dictionary, cross-field checks and sensory validators.
    touched.update(_dependencies(patch))
    subset = {k: item.get(k) for k in touched - PROFILE - STRENGTH}
    subset.update(id=item["id"], category={"category_key": item.get("category")}, publish_status="staging")
    profile = {k: item.get(k) for k in touched & PROFILE}
    profile["level_sources"] = {k: item["level_sources"][k] for k in touched & set(LEVELS)
                                if k in (item.get("level_sources") or {})}
    report = check.Report(has_abv_source_column=False)
    check.check_facts(dict(profile, item=subset), vocab, datetime.date.today().year, report)
    if "C4" in report.hits and "grape_shares" in holds:
        if all(reason == "incomplete_total" for reason, _ in grape_issues(subset, review=True)):
            del report.hits["C4"]
    # A non-sparkling style alone cannot disprove a direct carbonation reading.
    # The persisted fact still appears in the S3 review queue.
    report.hits.pop("S3", None)
    if report.hits:
        raise InvalidCatalogFacts(report.hits)


def _storage_tags(field, tags, vocab):
    """Project only explicit source mappings. Do not move a tag to a different phase."""
    if not isinstance(tags, list) or not all(isinstance(k, str) for k in tags) or len(set(tags)) != len(tags):
        raise ValueError(f"{field}: invalid or duplicate tags")
    service = load_service_vocabulary()
    phase = field.removesuffix("_tags")
    stored = {}
    for key in tags:
        target = service.targets.get(key)
        if target is None or phase not in vocab.descriptors.get(target, ()):
            raise ValueError(f"{field}: unknown or inapplicable tag {key!r}")
        # A representative's union of phases may be wider than this source word.
        origin = service.spec["legacy_aliases"].get(key, key)
        if origin != target and phase not in service.source.get(origin, {}).get("phases", ("finish",)):
            raise ValueError(f"{field}: inapplicable source tag {key!r}")
        stored[target] = None
    return list(stored)


def prepare_change(row, change, *, vocab, rules, resolve=None):
    """Use one path for preview and write. Preserve the original snapshot and guard fields."""
    if change.get("create_profile", False) is not False:
        raise ValueError("existing rows only")
    if not all(isinstance(change.get(k), dict) for k in ("before", "after")) or not isinstance(change.get("guard", {}), dict):
        raise ValueError("invalid change")
    if change["after"].keys() & set(LEVELS):
        row = separate_estimates(row, strict=True)
    original = row["item"]
    category = original.get("category")
    if isinstance(category, dict):
        category = category.get("category_key")
    current = dict(original, category=category) | {k: row[k] for k in PROFILE if k in row}
    before, patch, guard = change["before"], dict(change["after"]), change.get("guard", {})
    if "abv_text" in patch:
        stated = parse_abv(patch.pop("abv_text"))
        if not stated or patch.keys() & set(ABV_FIELDS):
            raise ValueError("unclear or duplicate abv_text")
        patch.update(stated)
    if not patch or set(patch) != set(before) or not patch.keys() <= WRITABLE:
        raise ValueError("unsupported or unguarded fields")
    if change["id"] != current["id"] or any(
        not _same_value(current.get(k), v) or (fields is guard and k not in current)
        for fields in (before, guard) for k, v in fields.items()
    ):
        raise ValueError("stale product or guard")
    if "fit_review_fields" in patch and isinstance(patch["fit_review_fields"], list):
        if not all(k in patch["fit_review_fields"] for k in current.get("fit_review_fields") or []):
            raise ValueError("cannot clear review fields during import")
    if current.get("abv_needs_review") and patch.get("abv_needs_review") is False:
        raise ValueError("cannot clear ABV review during import")
    if current.get("suggested_price_estimated") and PRICE & patch.keys() and not PRICE <= patch.keys():
        raise ValueError("replace the price, year and estimate flag together")
    if "country_code" in patch and patch["country_code"] is not None:
        patch["country_code"]=labels.country(patch["country_code"])
    if "region_key" in patch and patch["region_key"] is not None:
        patch["region_key"]=labels.region(patch["region_key"],category,patch.get("country_code",current.get("country_code")))
    for key in patch.keys() & set(check.TAG_FIELDS):
        patch[key] = _storage_tags(key, patch[key], vocab)
    _profile(row, patch)
    item = current | patch
    if patch.keys() - TITLES and category not in vocab.assignments.categories:
        raise ValueError("unknown category")
    if BLEND & patch.keys():
        if any(current.get(k) != item.get(k) for k in ("country_code", "region_key")):
            resolve = None
        labels.require_clear_aliases(current, item, resolve=resolve)
        # A share-only change can still refer to a scoped name in the original list.
        if resolve:
            def checked(raw):
                if isinstance(raw, str) and labels.alias_review(raw):
                    return resolve("grape_variety_keys", raw)
                return raw

            if isinstance(item.get("grape_variety_keys"), list):
                item["grape_variety_keys"] = [checked(k) for k in item["grape_variety_keys"]]
            if isinstance(item.get("grape_shares"), dict):
                amounts = {checked(k): v for k, v in item["grape_shares"].items()}
                if len(amounts) != len(item["grape_shares"]):
                    raise ValueError("duplicate share or alias")
                item["grape_shares"] = amounts
    _validate(item, patch, vocab)
    if BLEND & patch.keys():
        # A naming decision alone cannot remove a component from a blend.
        retained = {grape_key(k) for k in item.get("grape_variety_keys") or []}
        for raw in current.get("grape_variety_keys") or []:
            if labels.alias_review(raw) and resolve("grape_variety_keys", raw) not in retained:
                raise ValueError("cannot discard a reviewed cultivar")
            if grape_key(raw) not in retained and labels.grape_groups().get(grape_key(raw)) in retained:
                raise ValueError("cannot replace a cultivar with its group")
        # Resolve aliases after duplicate checks so no share can overwrite a sibling.
        patch["grape_variety_keys"] = [grape_key(k) for k in item.get("grape_variety_keys") or []]
        patch["grape_shares"] = {grape_key(k): v for k, v in (item.get("grape_shares") or {}).items()}
    if TITLES & patch.keys():
        if "other_names" in patch and not isinstance(patch["other_names"], list):
            raise ValueError("invalid other_names")
        if any(not isinstance(patch[k], str) or not patch[k].strip() for k in patch.keys() & {"name_ko", "name_en"}):
            raise ValueError("empty title")
        names = display_names(item, rules)
        if "name_ko" in patch and not names["name_ko"]:
            raise ValueError("empty title")
        for k in patch.keys() & TITLES:
            patch[k] = names[k]
        kept = {patch.get(k, current.get(k)) for k in ("name_ko", "name_en")}
        patch["other_names"] = [name for name in names["other_names"] if name not in kept]
    updated = row | {k: v for k, v in patch.items() if k in PROFILE} | {
        "item": original | {k: v for k, v in patch.items() if k not in PROFILE}
    }
    if DISPLAY in row and patch.keys() & set(LEVELS):
        updated[DISPLAY] = {k: v for k, v in row[DISPLAY].items() if k not in patch}
    if patch.keys() & PROFILE and not (
        any(updated.get(k) for k in check.TAG_FIELDS)
        or any(updated.get(k) is not None for k in LEVELS)
        or updated.get(DISPLAY)
    ):
        raise ValueError("empty tasting profile")
    return updated


def _family_changed(old, new):
    fields = {"style_key", "vintage_year", "name_ko", "name_en"}
    if new.get("publish_status") == "vintage":
        fields |= BLEND
    return any(old.get(k) != new.get(k) for k in fields)


def _check_families(altered, vintages, parent_for):
    """Compare final rows, including siblings and parents updated in the same job."""
    years = {}
    for item in vintages:
        uid = item["id"]
        parent = item.get("wine_item_id")
        pair = (parent, item.get("vintage_year"))
        if pair in years and (uid in altered or parent in altered or years[pair] in altered):
            raise ValueError(f"{uid}: duplicate vintage")
        years[pair] = uid
        if uid not in altered and parent not in altered:
            continue
        wine = parent_for(parent)
        if wine and wine.get("publish_status") != "published":
            wine = None
        if problems := check.vintage_link_problems(item, wine):
            raise ValueError(f"{uid}: C5 {problems[0]}")


def _check_local_families(conn, changes):
    altered = {uid for uid, (old, new) in changes.items() if _family_changed(old["item"], new["item"])}
    if not altered:
        return

    def parent_for(uid):
        if uid in changes:
            return changes[uid][1]["item"]
        found = conn.execute("select current from products where id=?", (uid,)).fetchone()
        return json.loads(found[0])["item"] if found else None

    rows = conn.execute("select id, current from products where json_extract(current, '$.item.publish_status') = 'vintage'")
    vintages = (changes[uid][1]["item"] if uid in changes else json.loads(raw)["item"] for uid, raw in rows)
    _check_families(altered, vintages, parent_for)


def apply_batch(path: Path, changes, *, apply=False, backup_link=None):
    """All records are checked before a managed backup and one transaction."""
    vocab, rules = check.Vocab.load(), replacements()
    ready, seen = {}, set()
    with _open_catalog(path, writable=apply) as conn:
        conn.execute("begin immediate" if apply else "begin")
        for change in changes:
            uid = change["id"]
            if uid in seen:
                raise ValueError(f"{uid}: duplicate product")
            seen.add(uid)
            found = conn.execute("select current from products where id = ?", (uid,)).fetchone()
            if not found:
                raise ValueError(f"{uid}: missing product")
            row = json.loads(found[0])
            try:
                updated = prepare_change(row, change, vocab=vocab, rules=rules)
                json.dumps(updated, allow_nan=False)
            except ValueError as error:
                raise ValueError(f"{uid}: {error}") from error
            if updated != row:
                ready[uid] = row, updated
        _check_local_families(conn, ready)
        if apply and ready:
            _save_batch(conn, path, ready, backup_link)
    return ready


def _save_batch(conn, path, ready, backup_link=None):
    from tools.catalog.manage.store import managed
    if managed(conn):
        raise ValueError("managed catalog requires reviewed findings")
    if path.resolve().name != "rows.sqlite3":
        raise ValueError("백업할 수 있는 rows.sqlite3만 수정합니다")
    backup = subprocess.run(
        ["bash", str(Path(__file__).with_name("backup_local_db.sh")), f"catalog intake {len(ready)}"],
        env={**os.environ, "SOOL_FILL_WORK_DIR": str(path.resolve().parent)},
        capture_output=True, text=True, check=True,
    )
    if backup_link:
        backup_link.symlink_to(backup.stdout.strip())
    conn.executemany("update products set current = ? where id = ?", (
        (json.dumps(new, ensure_ascii=False, allow_nan=False), uid) for uid, (_, new) in ready.items()
    ))
    conn.commit()


def separate_local_estimates(path: Path, *, apply=False):
    """One-time equivalent of the database migration for a legacy working copy."""
    ready = {}
    with _open_catalog(path, writable=apply) as conn:
        conn.execute("begin immediate" if apply else "begin")
        for uid, raw in conn.execute("select id, current from products"):
            row = json.loads(raw)
            try:
                updated = separate_estimates(row, strict=True)
                item = updated["item"]
                if item.get("suggested_price_estimated"):
                    if price_problem(item) or "legacy_price_estimate" in item:
                        raise ValueError("ambiguous legacy price")
                    updated = updated | {"item": item | {
                        "legacy_price_estimate": {"won": item["suggested_price_won"], "year": item["suggested_price_year"]},
                        "suggested_price_won": None, "suggested_price_year": None, "suggested_price_estimated": False,
                    }}
            except ValueError as error:
                raise ValueError(f"{uid}: {error}") from error
            if updated != row:
                ready[uid] = row, updated
        if apply and ready:
            _save_batch(conn, path, ready)
    return ready


def _inputs(path):
    with path.open(encoding="utf-8") as stream:
        for number, line in enumerate(stream, 1):
            record = read_json(line)
            if not isinstance(record, dict) or not isinstance(record.get("id"), str) or not record["id"]:
                raise ValueError(f"{path.name}:{number}: expected a row with an id")
            yield record


def check_snapshot(snapshot, changes, *, sql_path=None, batch=None):
    """Check the exact proposed SQL payload against an existing flat item/profile export.

    A vintage blend needs the parent in the export. A partial export cannot
    prove that all siblings are present. The transaction checks them again.
    """
    from tools.catalog.field_rules.replay_snapshot import decode_export

    vocab, rules = check.Vocab.load(), replacements()
    pending = {}
    for change in changes:
        uid = change["id"]
        if uid in pending:
            raise ValueError(f"{uid}: duplicate product")
        pending[uid] = change
    seen = set()
    statements = []
    family = {}
    altered = set()
    check_family = any(isinstance(ch.get("after"), dict) and
                       (BLEND | TITLES | {"style_key", "vintage_year"}) & ch["after"].keys()
                       for ch in pending.values())
    for raw in _inputs(snapshot):
        uid = raw["id"]
        if check_family and (raw.get("category") == "wine" or raw.get("publish_status") == "vintage"):
            if uid in family:
                raise ValueError(f"{uid}: duplicate snapshot row")
            family[uid] = {k: raw[k] for k in ("id", "category", "publish_status", "style_key", "producer_id",
                                              "wine_item_id", "vintage_year", "name_ko", "name_en",
                                              "wine_vintage_links") if k in raw}
        if uid not in pending:
            continue
        if uid in seen:
            raise ValueError(f"{uid}: duplicate snapshot row")
        seen.add(uid)
        change = pending[uid]
        item = decode_export(raw)
        guard, patch = change.get("guard"), change.get("after")
        if not isinstance(patch, dict) or not isinstance(guard, dict):
            raise ValueError(f"{uid}: invalid change")
        required = set(patch) | _dependencies(patch) | {"category", "publish_status", "updated_at"}
        if item.get("publish_status") == "vintage":
            if not guard.get("wine_item_id") or type(guard.get("vintage_year")) is not int:
                raise ValueError(f"{uid}: missing vintage identity guard")
        if "abv_text" in patch and sql_path:
            required.remove("abv_text")
            required.update(STRENGTH)
        if STRENGTH & patch.keys():
            required.update(STRENGTH)
        if TITLES & patch.keys():
            required.update(TITLES | {"age_statement_years"})
        item["version_item"] = item.get("updated_at")
        versions = {"version_item"}
        if "version_profile" in guard or PROFILE & (patch.keys() | guard.keys()):
            required.update({"updated_profile", "has_profile"})
            versions.add("version_profile")
            item["version_profile"] = item.get("updated_profile")
            if item.get("has_profile") is not True:
                raise ValueError(f"{uid}: missing profile")
        if required - item.keys():
            raise ValueError(f"{uid}: incomplete snapshot {sorted(required - item.keys())}")
        if not {"category", "publish_status"} <= guard.keys() or any(not guard.get(k) for k in versions):
            raise ValueError(f"{uid}: missing identity or version guard")
        row = {"item": {k: v for k, v in item.items() if k not in PROFILE and k != DISPLAY}}
        row.update({k: item[k] for k in item.keys() & (PROFILE | {DISPLAY})})
        try:
            updated = prepare_change(row, change, vocab=vocab, rules=rules)
        except ValueError as error:
            raise ValueError(f"{uid}: {error}") from error
        actual = updated["item"] | {k: v for k, v in updated.items() if k != "item"}
        # An external writer must receive normalized values, including derived
        # aliases and merged source grades. Never approve only the preview.
        # The DB trigger removes a superseded display estimate itself.
        expected = item | patch
        if DISPLAY in item and patch.keys() & set(LEVELS):
            expected[DISPLAY] = {k: v for k, v in item[DISPLAY].items() if k not in patch}
        if sql_path:
            from tools.catalog.intake_sql import update_sql
            normalized = {k: actual[k] for k in sorted(WRITABLE & actual.keys())
                          if k in patch or not _same_value(item.get(k), actual[k])}
            if not normalized or normalized.keys() - item.keys():
                raise ValueError(f"{uid}: missing original for derived field or empty change")
            guarded = guard.keys() | ((_dependencies(normalized) - PROFILE) & item.keys())
            guarded |= {"wine_item_id", "vintage_year", "producer_id", "style_key"} & item.keys()
            statements.append(update_sql(item, normalized, PROFILE, WRITABLE, dict.fromkeys(guarded), batch=batch))
        elif not _same_value(actual, expected):
            raise ValueError(f"{uid}: normalize the SQL payload before writing")
        if uid in family and _family_changed(item, actual):
            family[uid] = actual
            altered.add(uid)
    if not pending or pending.keys() - seen:
        raise ValueError(f"empty batch or missing snapshot rows: {len(pending.keys() - seen)}")
    if altered:
        vintages = [r for r in family.values() if r.get("publish_status") == "vintage"]
        for row in vintages:
            uid, parent = row["id"], row.get("wine_item_id")
            if uid in altered or parent in altered:
                required = {"category", "producer_id", "style_key", "vintage_year", "publish_status"}
                if not required <= row.keys() or not required <= family.get(parent, {}).keys():
                    raise ValueError(f"{uid}: incomplete vintage family snapshot")
        _check_families(altered, vintages, family.get)
    if sql_path:
        with sql_path.open("x", encoding="utf-8") as out:
            out.write("begin;\nset local lock_timeout = '5s';\n" + "".join(statements) + "commit;\n")
    return len(seen)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("changes", type=Path, nargs="?")
    parser.add_argument("--separate-estimates", action="store_true", help="기존 종류 추정값을 표시용으로 분리")
    source = parser.add_mutually_exclusive_group()
    source.add_argument("--db", type=Path)
    source.add_argument("--state", type=Path, help="상품·근거·검수·변경분을 대조한 작업 폴더")
    source.add_argument("--snapshot", type=Path, help="개발 DB 내보내기와 SQL 변경분 대조 전용")
    parser.add_argument("--sql", type=Path, help="검사한 변경분만 정제해 원본과 버전을 대조하는 SQL 파일 작성")
    parser.add_argument("--apply", action="store_true")
    args = parser.parse_args(argv)
    if bool(args.changes) == args.separate_estimates:
        parser.error("변경분 파일과 --separate-estimates 중 하나를 지정하세요")
    if args.state:
        from tools.catalog.state import WORK, verified_view
        from tools.catalog.catalog_snapshot import verified_snapshot

        if args.separate_estimates or (args.sql and args.apply):
            parser.error("--state에서는 기존 상품 변경분을 단일 대상으로 처리하세요")
        paths = verified_view(args.state, current=True)
        path = args.changes.resolve()
        if (path.parent.parent != paths["collect"] or path.name != "changes.jsonl"
                or args.changes.is_symlink() or args.changes.parent.is_symlink()):
            parser.error("감사한 작업 폴더의 changes.jsonl을 사용하세요")
        from tools.catalog.reconciliation import check_sources, batch_key
        batch = batch_key(path.parent)
        changes = list(_inputs(path))
        check_sources(path.parent, changes, view=args.state)
        verified_view(args.state)
        if verified_snapshot(paths["snapshot"])["source"] == "local":
            if args.sql:
                parser.error("로컬 DB 기준으로 개발 SQL을 생성할 수 없습니다")
            ready = apply_batch(WORK / "rows.sqlite3", changes, apply=args.apply)
            print("적용" if args.apply else "미리보기", f"{len(ready):,}건")
            return 0
        if args.apply:
            parser.error("개발 DB에는 자동 적용하지 않습니다")
        count = check_snapshot(paths["snapshot"] / "items.jsonl", changes, sql_path=args.sql, batch=batch)
        print(f"변경분 대조 {count:,}건")
        return 0
    if args.sql or (args.apply and not args.separate_estimates):
        parser.error("기존 상품의 SQL 생성 및 적용에는 --state가 필요합니다")
    if args.db is None:
        from tools.catalog.state import WORK
        args.db = WORK / "rows.sqlite3"
    if args.snapshot:
        if args.apply or args.separate_estimates:
            parser.error("--snapshot은 변경분 대조만 지원합니다")
        print(f"변경분 대조 {check_snapshot(args.snapshot, _inputs(args.changes), sql_path=args.sql):,}건")
        return 0
    if args.separate_estimates:
        ready = separate_local_estimates(args.db, apply=args.apply)
    else:
        ready = apply_batch(args.db, _inputs(args.changes), apply=args.apply)
    print("적용" if args.apply else "미리보기", f"{len(ready):,}건")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
