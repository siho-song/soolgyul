"""Rebuild a disposable catalog view from one export and the original job records."""

import argparse
import csv
import datetime
import hashlib
import json
import sqlite3
import tempfile
from collections import Counter, defaultdict
from contextlib import closing
from pathlib import Path

from tools.catalog.catalog_snapshot import assert_current, verified_snapshot
from tools.catalog.evidence_import import IMPORT_VERSION, import_files, lines
from tools.catalog.evidence_store import ROOT, default_db, project_root
from tools.catalog.field_contract import COLUMNS, field_name, request_name
from tools.catalog.field_rules import check, triage, wine_review
from tools.catalog.field_rules.replay_snapshot import decode_export
from tools.catalog.field_rules.research_history import IDENTITY_REASONS, NON_PRODUCT_FIELDS
from tools.catalog.queue_import import imported_holds, queue_sources
from tools.catalog.reconciliation import reconcile
from tools.catalog.support import canonical_json

WORK = project_root() / "manual-import/fill-work"
REGISTERS = (wine_review.REGISTER, "추가검수.csv")
RESULTS = ("changes.jsonl", "dev_after.jsonl", "dev_verified.jsonl", "assignment.json")
SCOPE = ("scope", "parent_id", "vintage_year")


def sha(path):
    with path.open("rb") as src:
        return hashlib.file_digest(src, "sha256").hexdigest()


def folders_at(collect):
    return sorted(p for p in collect.iterdir() if p.is_dir() and not p.is_symlink())


def dependencies(snapshot, collect, archive, legacy, year):
    info = verified_snapshot(snapshot)
    history, inputs = {}, {}
    for folder in folders_at(collect):
        for path in import_files(folder):
            history[str(path.relative_to(collect))] = IMPORT_VERSION + ":" + sha(path)
        for name in (*RESULTS, *REGISTERS):
            if (folder / name).is_file():
                inputs[f"{folder.name}/{name}"] = sha(folder / name)
        if (folder / "assignment.json").exists():
            inputs[f"{folder.name}/inputs.jsonl"] = sha(folder / "inputs.jsonl")
    for path in queue_sources(collect):
        inputs[str(path.relative_to(collect))] = sha(path)
    if legacy:
        for name in ("work_queue.jsonl", "producer_pending_index.jsonl"):
            inputs[str(legacy / name)] = sha(legacy / name)
    # A revised dictionary, a new hold, or an in-place archive correction
    # invalidates a previously derived view, even if all row counts stayed equal.
    for base in ("tools/catalog", "catalog/dictionary", "catalog/sensory"):
        for path in sorted((ROOT / base).rglob("*")):
            if path.suffix in (".py", ".json") and "tests" not in path.parts:
                inputs[str(path.relative_to(ROOT))] = sha(path)
    inputs["archive"] = sha(archive)
    wal = Path(str(archive) + "-wal")
    if wal.is_file() and wal.stat().st_size:
        inputs["wal"] = sha(wal)
    basis = canonical_json([info, history, inputs, year])
    return hashlib.sha256(basis.encode()).hexdigest(), history


def scope_matches(item, row):
    return (row.get("scope"), row.get("parent_id"), row.get("vintage_year")) == (
        item["publish_status"],
        item.get("wine_item_id"),
        item.get("vintage_year"),
    ) and row.get("category", item["category"]) == item["category"]


def legacy_queue(folder, items):
    """Carry forward holds. Old work lists are diagnostics, never assignments."""
    counts, held, seen, pending, changed = Counter(), defaultdict(set), set(), {}, set()
    if not folder:
        return counts, held, changed
    for _, row in lines(folder / "work_queue.jsonl"):
        uid = row["id"]
        if uid in seen:
            raise ValueError(f"duplicate queue id: {uid}")
        seen.add(uid)
        if row["next_fields"]:
            pending[uid] = row
        if uid not in items:
            counts["orphan"] += 1
            continue
        item = items[uid]
        if not scope_matches(item, row) or len(set(row["next_fields"])) != len(row["next_fields"]):
            counts["scope_changed"] += 1
            changed.add(uid)
            continue
        if previous := row.get("held_fields_requiring_new_evidence"):
            held[uid].update(map(field_name, previous))
        for key in row["next_fields"]:
            key = field_name(key)
            if item.get(COLUMNS.get(key, key)):
                counts["already_filled"] += 1
    for uid in items.keys() - seen:
        counts["absent_" + items[uid]["publish_status"]] += 1
    for _, group in lines(folder / "producer_pending_index.jsonl"):
        for entry in group["items"]:
            prior = pending.pop(entry["id"], None)
            if not prior or any(prior.get(k) != entry.get(k) for k in (*SCOPE, "next_fields")):
                counts["index_mismatch"] += 1
    counts.update(rows=len(seen), missing_index=len(pending))
    return counts, held, changed


def output_coverage(db, collect, files, imported):
    # One indexed file is not evidence for every line. Count distinct origins,
    # not the number of records (one line may contain several claims).
    counts = Counter()
    references = []
    for folder in folders_at(collect):
        paths = sorted(folder.glob("out_*.jsonl"))
        if not paths:
            continue
        origins = {
            r[0]
            for r in db.execute(
                "select origin from record where job=? and origin glob 'out_*.jsonl:*'", (folder.name,)
            )
        }
        for path in paths:
            name = str(path.relative_to(collect))
            synced = files[name] == imported.get(name)
            for n, row in lines(path):
                origin = f"{path.name}:{n}"
                if not synced:
                    counts["unsynced"] += 1
                elif origin in origins:
                    counts["indexed"] += 1
                elif isinstance(row, dict) and row.get("rule_result") and not row.get("proposals"):
                    counts["rule_scan"] += 1
                elif isinstance(row, dict) and (row.get("review_only") or "case" in row and "id" not in row):
                    counts["review_reference"] += 1
                else:
                    # Preserve the source pointer for non-product results. Never attach
                    # rejected listings or multi-product decisions to a single bottle.
                    kind = "unmapped"
                    if isinstance(row, dict) and not row.get("id"):
                        if {"row", "why"} <= row.keys():
                            kind = "unlinked_listing"
                        elif {"producer_key", "verdict"} <= row.keys():
                            kind = "producer"
                        elif {"key", "is_variety"} <= row.keys():
                            kind = "dictionary"
                        elif (
                            {"pair", "same_bottle"} <= row.keys()
                            or {"keep", "drop"} <= row.keys()
                            or {"ids", "field", "result"} <= row.keys()
                        ):
                            kind = "identity_review"
                    counts[kind] += 1
                    references.append({"kind": kind, "ref": f"{folder.name}/{origin}"})
    return counts, references


def evidence(db, items, files, collect):
    imported = dict(db.execute("select file,digest from imported"))
    audit = Counter(files=len(files))
    for key, version in files.items():
        if key not in imported:
            audit["missing"] += 1
            if Path(key).name.startswith("out_"):
                audit["missing_outputs"] += 1
        elif imported[key] != version:
            audit["changed"] += 1
    audit["removed"] = len(imported.keys() - files.keys())
    audit["output_files"] = sum(Path(k).name.startswith("out_") for k in files)
    coverage, references = output_coverage(db, collect, files, imported)
    decisions = defaultdict(dict)
    query = """
        select item,scope,parent,year,release,field,payload,job,origin
        from record where kind in ('history','individual','decision')
           or (kind='candidate' and origin like 'pending.jsonl:%' and json_extract(payload,'$.result')='pending')
        order by id
    """
    for uid, scope, parent, year, release, key, payload, job, origin in db.execute(query):
        item = items.get(uid)
        if not item:
            audit["other_id"] += 1
            continue
        if (scope, parent, year, release) != (
            item["publish_status"],
            item.get("wine_item_id") or "",
            item.get("vintage_year") or 0,
            "{}",
        ):
            audit["other_scope"] += 1
            continue
        data = json.loads(payload)
        if data.get("catalog_identity") and data["catalog_identity"] != identity_stamp(item):
            audit["prior_identity"] += 1
            continue
        if data.get("review_only"):
            # A completed lookup can prevent a duplicate query. It cannot
            # authorize a write or substitute for a verified stored value.
            audit["review_only"] += 1
        result = data.get("result")
        ref = f"{job}/{origin}"
        past = decisions[uid]
        if result in ("deferred", "held", "hold", "not_applicable"):
            route = "held"
        elif result in ("confirmed", "reused", "verified", "change", "internal"):
            route = "check_evidence"
        else:
            route = "review_result"
        # History is append-only. Insertion order is not a precedence rule.
        keys = [key]
        if key == "multi_field_research" and route == "held":
            keys = (
                data.get("investigated_fields")
                or [k["field"] for k in data.get("field_deferrals", [])]
                or ["*"]
            )
        if set(keys) - NON_PRODUCT_FIELDS and data.get("reason_key") in IDENTITY_REASONS:
            past.setdefault("identity", {}).setdefault("held", ref)
        for target in keys:
            past.setdefault(field_name(target), {}).setdefault(route, ref)
        for entry in data.get("field_deferrals", []):
            past.setdefault(field_name(entry["field"]), {}).setdefault("held", ref)
        audit["exact"] += 1
    return audit, decisions, coverage, references


def review_status(items, folders, report):
    progress = {}
    for name in REGISTERS:
        files = [folder / name for folder in folders if (folder / name).is_file()]
        if len(files) > 1:
            raise ValueError(f"multiple owners of {name}")
        if not files:
            continue
        if name == wine_review.REGISTER:
            old = wine_review.read_progress(files[0])
            issues = triage.issues_from_report(report)
            wines = {uid: r for uid, r in items.items() if r["category"] == "wine"}
            rows, _, _ = wine_review.build(
                wines, {k: issues[k] for k in issues.keys() & wines.keys()}, {}, old
            )
            progress.update({row["대상 ID"]: row for row in rows})
        else:
            with files[0].open(encoding="utf-8-sig", newline="") as src:
                for row in csv.DictReader(src):
                    uid = row["대상 ID"]
                    if (
                        uid in progress
                        or uid not in items
                        or row["상태"] not in wine_review.ACTIVE | {wine_review.CLOSED}
                    ):
                        raise ValueError(f"ambiguous review owner or missing product: {uid}")
                    item = items[uid]
                    if (row["공개 구분"], row["연도"], row["주종"], row["상품명"]) != (
                        item["publish_status"],
                        str(item.get("vintage_year") or ""),
                        item["category"],
                        item["name_ko"],
                    ):
                        row["상태"] = "재확인"
                    progress[uid] = row
    reviews = {}
    for uid, reasons in report.review_items(include_gaps=True).items():
        old = progress.get(uid, {})
        status = old.get("상태", "대기")
        reviews[uid] = dict(
            status="재확인" if status == wine_review.CLOSED else status,
            owner=old.get("담당", ""),
            reasons=reasons,
            next_check=old.get("다음 확인 조건", ""),
            memo=old.get("처리 메모", ""),
        )
    for uid, old in progress.items():
        if uid not in reviews and old["상태"] != wine_review.CLOSED:
            reviews[uid] = dict(status="재확인", owner=old["담당"], reasons=["기존 검수 항목 재대조"],
                                next_check=old.get("다음 확인 조건", ""), memo=old.get("처리 메모", ""))
    return reviews


def work_fields(item, prior, held, blocked, changes):
    primary, companion = triage.missing(item)
    primary.update(f for f in check.TAG_FIELDS if not item.get(f))
    if not item.get("production_process_keys"):
        primary.add("process")
    if not item.get("korea_sale_seen"):
        primary.add("korea_sale_seen")
    estimates = set(triage.estimated_levels(item))
    fields = {key: "alongside" for key in companion}
    fields.update({key: "missing" for key in primary})
    fields.update({key: "display_only" for key in estimates})
    held = held | (fields.keys() if "*" in prior else set())
    if item.get("legacy_price_estimate") and item.get("suggested_price_won") is None:
        fields["suggested_price_won"] = "excluded_price"
    for key in held & fields.keys():
        fields[key] = "held"
    for key in fields.keys() & prior.keys():
        routes = prior[key].keys()
        fields[key] = next(iter(routes)) if len(routes) == 1 else "review_result"
    for key in item.get("fit_review_fields") or []:
        fields[field_name(key)] = "review"
    if item.get("abv_needs_review"):
        fields["abv_percent"] = "review"
    for entry in changes:
        if entry["state"] == "proposed":
            fields[entry["field"]] = "proposed"
        if entry["state"] in ("identity_changed", "different", "readback_conflict"):
            fields[entry["field"]] = "reconcile"
    eligible = [request_name(k) for k, route in fields.items() if route == "missing"]
    if blocked or item["publish_status"] == "staging" or "reconcile" in fields.values() or "identity" in held:
        eligible = []
    return fields, sorted(eligible)


def identity_stamp(item):
    keys = (
        "id",
        "category",
        "publish_status",
        "wine_item_id",
        "vintage_year",
        "producer_id",
        "style_key",
        "country_code",
        "name_ko",
        "name_en",
        "abv_percent",
        "abv_min_percent",
        "abv_max_percent",
    )
    return hashlib.sha256(canonical_json([item.get(k) for k in keys]).encode()).hexdigest()


def catalog_view(item, pending):
    return dict(
        id=item["id"],
        category=item["category"],
        scope=item["publish_status"],
        parent_id=item.get("wine_item_id"),
        vintage_year=item.get("vintage_year"),
        name_ko=item["name_ko"],
        name_en=item.get("name_en"),
        aliases=item.get("other_names") or [],
        producer_id=item.get("producer_id"),
        producer_en=item.get("producer_en"),
        producer_ko=item.get("producer_ko"),
        country=item.get("country_code"),
        abv=item.get("abv_percent"),
        style_key=item.get("style_key"),
        next_fields=pending,
        catalog_identity=identity_stamp(item),
    )


def assigned(folders, items):
    active = defaultdict(set)
    for folder in folders:
        ticket = folder / "assignment.json"
        if not ticket.exists():
            continue
        batch = json.loads(ticket.read_text())
        if batch["inputs"] != sha(folder / "inputs.jsonl"):
            raise ValueError(f"assignment changed: {folder.name}")
        if batch["status"] == "closed" and batch.get("output") != sha(folder / "out_1.jsonl"):
            raise ValueError(f"closed research results changed: {folder.name}")
        if batch["status"] in ("cancelled", "closed"):
            continue
        if batch["status"] != "active":
            raise ValueError(f"unknown assignment status: {folder.name}")
        for _, row in lines(folder / "inputs.jsonl"):
            uid = row["id"]
            if uid not in items or row.get("catalog_identity") != identity_stamp(items[uid]):
                raise ValueError(f"assignment scope changed: {uid}")
            keys = set(map(field_name, row["fields"]))
            if active[uid] & keys:
                raise ValueError(f"overlapping assignments: {uid}")
            active[uid].update(keys)
    return active


def build(output, snapshot, collect, archive, *, legacy=None, year=None):
    """Offline audit. A stale archive can be inspected but cannot authorize planning."""
    if output.exists():
        raise FileExistsError(output)
    year = year or datetime.date.today().year
    sources = dict(
        snapshot=snapshot.resolve(),
        collect=collect.resolve(),
        archive=archive.resolve(),
        legacy=legacy.resolve() if legacy else None,
        year=year,
    )
    basis, files = dependencies(**sources)
    info = verified_snapshot(snapshot)
    items = {}
    for _, row in lines(snapshot / "items.jsonl"):
        uid = row["id"]
        if uid in items or row["publish_status"] not in ("published", "vintage", "staging"):
            raise ValueError(f"invalid catalog identity: {uid}")
        items[uid] = decode_export(row)
    if not items or len(items) != info["rows"]:
        raise ValueError("catalog count mismatch")
    folders = folders_at(collect)
    queue, holds, changed = legacy_queue(legacy, items)
    active = assigned(folders, items)
    with closing(sqlite3.connect(archive.resolve().as_uri() + "?mode=ro", uri=True)) as db:
        imported = imported_holds(db, collect, items, holds, changed)
        if imported:
            queue.update(imported_rows=imported, changed_since_import=len(changed))
        audit, past, coverage, references = evidence(db, items, files, collect)
    applications, results = reconcile(items, folders)
    report = triage.inspection(items, check.Vocab.load(), year, formatting=True)
    reviews = review_status(items, folders, report)
    formatting = report.formatting_items()
    counts, tasks = Counter(), Counter()
    release_problems = {}
    for uid, item in items.items():
        if item["publish_status"] != "vintage":
            continue
        parent = items.get(item.get("wine_item_id"))
        reasons = check.vintage_link_problems(item, parent)
        if not parent or parent["publish_status"] != "published":
            reasons.append("대표 상품 미공개")
        if any(not row.get("producer_id", row.get("producer_key")) or not row.get("style_key")
               or set(row.get("fit_review_fields") or ()) & {"producer_key", "style_key"}
               for row in (item, parent or {})):
            reasons.append("생산자 또는 세부 종류 확인 필요")
        if reasons:
            release_problems[uid] = reasons
            if uid not in reviews:
                reviews[uid] = dict(status="대기", owner="", reasons=reasons)
    summary = dict(
        catalog=info,
        queue=queue,
        evidence=audit,
        outputs=coverage,
        changes=results,
        fields=counts,
        review=len(reviews),
        unlinked_releases=len(release_problems),
        formatting_items=len(formatting),
        formatting=sum(map(len, formatting.values())),
        eligible=tasks,
    )
    blockers = []
    if any(audit[k] for k in ("missing", "changed", "removed")):
        blockers.append("evidence_out_of_sync")
    if coverage["unmapped"]:
        blockers.append("unmapped_results")
    if not legacy and not imported and queue_sources(collect):
        blockers.append("legacy_holds_not_reconciled")
    if queue["index_mismatch"] or queue["missing_index"]:
        blockers.append("legacy_index_mismatch")
    if results["missing_item"]:
        blockers.append("orphan_change")
    summary["blockers"] = blockers
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent) as temp:
        view = Path(temp) / "view"
        view.mkdir()
        if references:
            with (view / "references.jsonl").open("w", encoding="utf8") as dest:
                for record in references:
                    dest.write(canonical_json(record) + "\n")
        path = view / "state.jsonl"
        with path.open("w", encoding="utf8") as stream:
            for uid, item in items.items():
                history = past.get(uid, {})
                changes = applications.get(uid, [])
                blocked = (
                    uid in reviews or uid in changed or any(e["state"] == "identity_changed" for e in changes)
                )
                identity_hold = (
                    uid in release_problems
                    or "held" in history.get("identity", {})
                    or "*" in history
                    or "identity" in holds.get(uid, ())
                )
                blocked = blocked or identity_hold
                fields, pending = work_fields(item, history, holds.get(uid, set()), blocked, changes)
                if uid in active:
                    row_active = active[uid]
                    pending = [k for k in pending if field_name(k) not in row_active]
                    for key in row_active:
                        if fields.get(key) in ("missing", "held"):
                            fields[key] = "assigned"
                counts.update(fields.values())
                tasks.update(pending)
                row = catalog_view(item, pending)
                row["fields"] = fields
                if levels := triage.estimated_levels(item):
                    row["display_only"] = sorted(levels)
                    summary["display_levels"] = summary.get("display_levels", 0) + len(levels)
                if identity_hold:
                    row["identity_hold"] = True
                if uid in changed:
                    row["scope_changed"] = True
                if uid in release_problems:
                    row["release_issues"] = release_problems[uid]
                if uid in reviews:
                    row["review"] = reviews[uid]
                if uid in formatting:
                    row["formatting"] = formatting[uid]
                if changes:
                    row["changes"] = changes
                if history:
                    row["history"] = history
                stream.write(canonical_json(row) + "\n")
        if basis != dependencies(**sources)[0]:
            raise ValueError("inputs changed during audit")
        manifest = dict(
            basis=basis,
            data=sha(path),
            summary=summary,
            paths={k: str(v) if v else None for k, v in sources.items() if k != "year"},
            year=year,
        )
        manifest["seal"] = _seal(manifest)
        (view / "manifest.json").write_text(canonical_json(manifest), encoding="utf8")
        view.rename(output)
    return summary


def _seal(manifest):
    values = {k: v for k, v in manifest.items() if k != "seal"}
    return hashlib.sha256(canonical_json(values).encode()).hexdigest()


def verified_view(view, *, current=False):
    manifest = json.loads((view / "manifest.json").read_text(encoding="utf8"))
    paths = {k: Path(v) if v else None for k, v in manifest["paths"].items()}
    if _seal(manifest) != manifest.get("seal"):
        raise ValueError("collection manifest changed")
    if manifest["data"] != sha(view / "state.jsonl"):
        raise ValueError("collection view changed")
    if current:
        if (WORK / "collect").is_dir() and paths["collect"] != (WORK / "collect").resolve():
            raise ValueError("wrong working collection")
        if manifest["summary"]["blockers"]:
            raise ValueError("collection paused: " + ", ".join(manifest["summary"]["blockers"]))
        if manifest["year"] != datetime.date.today().year:
            raise ValueError("audit year changed")
        assert_current(paths["snapshot"], WORK / "rows.sqlite3")
    if dependencies(**paths, year=manifest["year"])[0] != manifest["basis"]:
        raise ValueError("stale collection view; rebuild from current sources")
    return paths


def refresh(snapshot, output, collect, archive, *, develop=False):
    """Refresh from approved inputs only. No searches, job claims, or catalog writes."""
    from tools.catalog import catalog_snapshot, evidence as index

    if snapshot.exists() or output.exists() or snapshot.resolve() == output.resolve():
        raise ValueError("use new, distinct snapshot and view folders")
    if collect.resolve() != (WORK / "collect").resolve() or not archive.is_file():
        raise ValueError("refresh needs the working collection and its evidence archive")
    local = WORK / "rows.sqlite3"
    catalog_snapshot.write_snapshot(snapshot, local, catalog_snapshot.develop_reader if develop else None)
    index.main(["--db", str(archive), "sync", "--collect", str(collect)])
    result = build(output, snapshot, collect, archive)
    if not result["blockers"]:
        verified_view(output, current=True)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("snapshot", type=Path)
    parser.add_argument("--refresh", action="store_true", help="refresh archive and complete working snapshot")
    parser.add_argument("--develop", action="store_true", help="allow develop fallback with --refresh")
    parser.add_argument("output", type=Path)
    parser.add_argument("--collect", type=Path, default=WORK / "collect")
    parser.add_argument("--archive", type=Path, default=default_db())
    parser.add_argument(
        "--legacy", type=Path, help="old queue folder, for hold migration and comparison only"
    )
    args = parser.parse_args()
    if args.refresh:
        if args.legacy:
            parser.error("import legacy holds once with evidence sync --holds")
        summary = refresh(args.snapshot, args.output, args.collect, args.archive, develop=args.develop)
    else:
        if args.develop:
            parser.error("--develop requires --refresh")
        summary = build(args.output, args.snapshot, args.collect, args.archive, legacy=args.legacy)
    print(canonical_json(summary))
    if summary["blockers"]:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
