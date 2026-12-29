"""Read a complete catalog audit snapshot and compare field warnings without touching SQLite.

python -m tools.catalog.field_rules.replay_snapshot JOB --year 2026 --compare JOB/current.jsonl
"""
import argparse
from collections import Counter, defaultdict
from hashlib import md5
import json
import math
from pathlib import Path

from tools.catalog.field_rules import check
from tools.catalog.sensory.level_source_grades import DISPLAY, separate_estimates


# Preserve the export's own category/status checks, including non-empty field counts.
COUNTS = {
    "domestic": "korea_sale_seen", "profiles": "has_profile", "aromas": "aroma_tags",
    "palates": "palate_tags", "finishes": "finish_tags", "abvs": "abv_percent",
    "prices": "suggested_price_won", "estimated": "suggested_price_estimated",
    "regions": "region_key", "producers": "producer_id", "processes": "production_process_keys",
    "ingredients": "ingredient_keys", "grapes": "grape_variety_keys",
}
REQUIRED = {
    "id", "category", "publish_status", "wine_item_id", "vintage_year", "name_ko", "name_en",
    "style_key", "producer_key", "country_code", "age_statement_years", "grape_shares",
    "making_amounts", "rice_polishing_percent", "suggested_price_year", "serving_temp_low_c",
    "serving_temp_high_c", "level_sources", *COUNTS.values(), *check.LEVELS, *check.TAG_FIELDS,
}


def decode_export(row):
    """Only SQL numeric/domain columns can arrive as numeric strings in an export."""
    row = row.copy()
    for key in (*check.LEVELS, *check.ABV_FIELDS, "age_statement_years", "rice_polishing_percent",
                "serving_temp_low_c", "serving_temp_high_c"):
        raw = row.get(key)
        if isinstance(raw, str):
            try:
                number = json.loads(raw)
            except ValueError:
                continue
            if type(number) is int or (type(number) is float and math.isfinite(number)):
                row[key] = number
        # SQL numeric can spell a whole year as 12.0. Title order and field
        # validation must see the same integer, never a rounded fractional age.
        value = row.get(key)
        if key not in check.LEVELS and type(value) is float and value.is_integer():
            row[key] = int(value)
    return row


def records(path):
    with path.open(encoding="utf-8") as f:
        yield from map(json.loads, f)


def load(folder: Path, *, updates=(), crosscheck=None):
    columns = json.loads((folder / "columns.json").read_text(encoding="utf-8"))
    if not isinstance(columns, list) or len(set(columns)) != len(columns) or not REQUIRED.issubset(columns):
        raise ValueError("Missing or duplicate snapshot columns")
    parts = sorted((folder / "snapshot").glob("*.jsonl"))
    if [part.stem for part in parts] != [f"{i:02x}" for i in range(0, 256, 4)]:
        raise ValueError("Incomplete snapshot shard set")

    groups = defaultdict(list)
    items = {}
    for part in parts:
        for values in records(part):
            if not isinstance(values, list):
                raise ValueError(f"Expected a row array in {part.name}")
            row = decode_export(dict(zip(columns, values, strict=True)))
            uid = row["id"]
            if uid in items or int(uid[:2], 16) // 4 != int(part.stem, 16) // 4:
                raise ValueError(f"Duplicate or misplaced item in {part.name}: {uid}")
            if row["publish_status"] not in ("published", "vintage", "staging"):
                raise ValueError(f"Unexpected publication status for {uid}")
            items[uid] = row
            groups[row["category"], row["publish_status"]].append(uid)

    validate_counts(items, groups, folder / "crosscheck.jsonl")
    if updates and not crosscheck:
        raise ValueError("Updated snapshots need a final cross-check")
    for path in updates:
        seen = set()
        for row in records(path):
            uid = row["id"]
            if (uid not in items or uid in seen or not set(columns).issubset(row)
                    or any(row[k] != items[uid][k] for k in ("category", "publish_status", "wine_item_id", "vintage_year"))):
                raise ValueError(f"Unexpected or incomplete replacement for {uid} in {path.name}")
            seen.add(uid)
            items[uid].update(decode_export({k: row[k] for k in columns}))
    if crosscheck:
        validate_counts(items, groups, crosscheck, updated=True)
    # Overlay the full original rows before splitting. A newer bottle reading
    # must not inherit an outdated fallback from an earlier snapshot.
    for uid, row in items.items():
        items[uid] = separate_estimates(row)
    return items, set(columns)


def validate_counts(items, groups, path, *, updated=False):
    groups = dict(groups)
    metrics = dict(COUNTS, shares="grape_shares", rice="rice_polishing_percent") if updated else COUNTS
    for expected in records(path):
        key = expected["cat"], expected["scope"]
        ids = groups.pop(key, [])
        if not ids or len(ids) != expected["n"] or (("ids" in expected or not updated) and len(ids) != expected["ids"]):
            raise ValueError(f"Group size mismatch for {key}")
        if md5(",".join(sorted(ids)).encode()).hexdigest() != expected["id_set"]:
            raise ValueError(f"Item set mismatch for {key}")
        for metric, column in metrics.items():
            values = (items[uid][column] for uid in ids)
            count = sum(v is not None if metric in ("abvs", "prices") else bool(v) for v in values)
            if count != expected[metric]:
                raise ValueError(f"Field count mismatch for {key} {column}")
    if not items or groups:
        raise ValueError("Empty snapshot or missing cross-check groups")


def warnings(items, columns, year):
    vocab = check.Vocab.load()

    def shaped():
        for item in items.values():
            row = {k: item[k] for k in (*check.LEVELS, *check.TAG_FIELDS, "level_sources")}
            if DISPLAY in item:
                row[DISPLAY] = item[DISPLAY]
            row["item"] = dict(item, category={"category_key": item["category"]})
            yield row

    report = check.check(shaped(), vocab, year, has_abv_source_column="abv_source" in columns)
    for rule, hits in report.hits.items():
        for uid, _, detail in hits:
            fields = report.field_hits.get(uid, {}).get(rule, {})
            yield uid, rule, detail, tuple(sorted(fields))


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("folder", type=Path)
    p.add_argument("--year", type=int, required=True, help="검수 기준 연도")
    p.add_argument("--compare", type=Path, help="기존 검수 결과 JSONL")
    p.add_argument("--update", type=Path, action="append", default=[], help="변경된 상품 전체 행을 시간 순서대로 지정")
    p.add_argument("--crosscheck", type=Path, help="마지막 변경 후의 주종·상태별 ID와 필드 집계")
    args = p.parse_args(argv)
    items, columns = load(args.folder, updates=args.update, crosscheck=args.crosscheck)
    print("입력", dict(Counter(i["publish_status"] for i in items.values())))
    for field, rule in (("abv_source", "N2"), ("abv_needs_review", "N7")):
        if field not in columns:
            print(f"{rule} 평가 제외 ({field} 열 없음)")
    actual = Counter(warnings(items, columns, args.year))
    review = {uid for uid, rule, *_ in actual if check.RULE_BY_ID[rule].kind in ("위반", "재검수")}
    names = {uid for uid, rule, *_ in actual if check.RULE_BY_ID[rule].kind == "정제"}
    print(f"상품 재검수 {len(review):,}행 · 이름 표기만 해당 {len(names - review):,}행 "
          f"· 재검수 중 표기 정제도 필요 {len(names & review):,}행")
    print("규칙별 건수", dict(sorted(Counter(rule for _, rule, *_ in actual.elements()).items())))
    if args.compare:
        previous = Counter((r["id"], r["rule"], r["detail"], tuple(sorted(r["fields"])))
                           for r in records(args.compare))
        print(f"일치 {(actual & previous).total():,}건")
        for label, delta in (("추가", actual - previous), ("제외", previous - actual)):
            print(f"{label} {delta.total():,}건")
            for (uid, rule, detail, fields), n in delta.most_common(5):
                print(f"  {uid} {rule} {detail} {','.join(fields)} ×{n}")
        return int(actual != previous)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
