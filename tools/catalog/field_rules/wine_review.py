"""Maintain the wine review register from a complete catalog extract. No catalog writes."""
import argparse
import csv
import datetime
import gzip
import json
import tempfile
from collections import Counter, defaultdict
from pathlib import Path

from tools.catalog.dictionary.item_facts import grape_issues, grape_key, review_shares
from tools.catalog.field_rules import check, dictionary_queue, evidence, review_queue, triage

EDITABLE = ("상태", "담당", "처리 메모", "다음 확인 조건")
ACTIVE = {"대기", "진행 중", "보류", "반영 대기", "재확인"}
CLOSED = "해소"
REGISTER = "검수목록.csv"
LABELS = {"C3": "품종 별칭 중복", "C4": "품종과 배합 불일치", "C5": "대표 상품 연결",
          "C6": "미연결 품종", "N6": "산지 관계"}
PREVIOUS = {"confirmed": "기존 확인", "reused": "기존 근거", "development": "사전 대조",
            "internal": "내부 대조", "held": "보류", "not_applicable": "적용 제외", "deferred": "보류"}
COLUMNS = ("순위", *EDITABLE, "검수 항목", "대표 와인", "연도", "상품명", "확인할 내용",
           "기존 검수", "기존 판단 근거", "상품 생산자", "대표 생산자", "품종", "배합(%)",
           "상품 산지", "대표 산지", "대상 ID", "대표 ID", "규칙", "이전 근거 위치", "검수 기준값")


def read_items(path):
    items = {}
    opener = gzip.open if path.suffix == ".gz" else open
    with opener(path, "rt", encoding="utf-8") as stream:
        for row in map(json.loads, stream):
            uid = row["id"]
            if uid in items or row["category"] != "wine" or not {
                "publish_status", "name_ko", "name_en", "producer_id", "producer_key", "style_key",
                "wine_item_id", "vintage_year", "region_key", "country_code", "grape_variety_keys", "grape_shares",
            } <= row.keys():
                raise ValueError(f"중복 또는 불완전한 와인 자료 {uid}")
            items[uid] = row
    if not items:
        raise ValueError("빈 자료로 검수 목록을 갱신할 수 없습니다")
    return items


def read_progress(path):
    if not path.exists():
        return {}
    with path.open(encoding="utf-8-sig", newline="") as stream:
        reader = csv.DictReader(stream)
        if set(reader.fieldnames or []) != set(COLUMNS):
            raise ValueError("검수 목록의 열을 확인하세요")
        progress = {}
        for row in reader:
            uid = row["대상 ID"]
            if not uid or uid in progress or row["상태"] not in ACTIVE | {CLOSED} or None in row or None in row.values():
                raise ValueError(f"검수 ID 또는 상태 오류 {uid}")
            if row["상태"] == "보류" and not row["다음 확인 조건"].strip():
                raise ValueError(f"보류 해제 조건 필요 {uid}")
            progress[uid] = row
        return progress


def priority(item, rules):
    if "C5" in rules:
        return 1
    if "C3" in rules or "N6" in rules:
        return 2
    if "C4" in rules and any(code != "incomplete_total" for code, _ in grape_issues(item, review=True)):
        return 2
    return 3 if "C6" in rules else 4


def task(item, parent, flags, prior, old):
    uid, pid = item["id"], item["wine_item_id"]
    fields, labels, details, sources = {}, [], [], []
    for rule, raw in sorted(flags.items()):
        notes = raw["grape_variety_keys"] if rule == "C3" else raw
        field = {"C3": "grape_variety_keys", "C4": "grape_shares", "C5": "vintage_link",
                 "C6": "grape_variety_keys", "N6": "region"}[rule]
        decision = fields.setdefault(field, {"route": "internal", "rules": {}})
        decision["rules"][rule] = notes
        label = LABELS[rule]
        if rule == "C4" and {k for k, _ in grape_issues(item, review=True)} == {"incomplete_total"}:
            label = "배합 일부 공개 여부"
        if rule == "C5" and not pid:
            label = "연도별 상품 분리 확인"
        labels.append(label)
        for note in notes:
            text = note.removeprefix(f"빈티지 {item['vintage_year']} (연결 상품 {pid}) ")
            for bottle in (item, parent):
                if bottle.get("producer_id") and bottle.get("producer_key"):
                    text = text.replace(bottle["producer_id"], bottle["producer_key"])
            if text.startswith("share for ") and text.endswith(", which the bottle does not name"):
                key = text.split(",")[0].removeprefix("share for ")
                text = f"비율에만 있는 품종 {key}"
            elif text.startswith("100% leaves no share for "):
                text = "이미 100%로 남은 비율이 없는 품종 " + text.split(" for ")[-1].strip("[]").replace("'", "")
            elif rule == "C3" and not text.startswith("품종 계열과"):
                names = defaultdict(list)
                for raw_key in item["grape_variety_keys"]:
                    names[grape_key(raw_key)].append(raw_key)
                text = "같은 품종으로 연결되는 표기 " + " / ".join(", ".join(g) for g in names.values() if len(g) > 1)
            details.append(text)
            if entry := prior.get((uid, rule, note)):
                sources.append(entry)
                decision.setdefault("previous", []).append(entry)
        previous = decision.get("previous", [])
        if previous and len(previous) == sum(map(len, decision["rules"].values())) and all(
            e["result"] == "held" and e.get("next_evidence") for e in previous
        ):
            decision["route"] = "held"
        else:
            decision["route"] = "internal"

    scope = ("id", "publish_status", "name_ko", "name_en", "style_key", "producer_id", "wine_item_id", "vintage_year")
    identity = [[r.get(k) for k in scope] for r in (item, parent)]
    basis = evidence.fingerprint([identity, flags, item["grape_variety_keys"], review_shares(item["grape_shares"]),
                                  item["region_key"], parent.get("region_key")])
    status = "보류" if all(d["route"] == "held" for d in fields.values()) else "대기"
    def join(values):
        return " · ".join(dict.fromkeys(str(v) for v in values if v))

    row = {"순위": priority(item, flags), "상태": status, "담당": "", "처리 메모": "",
           "다음 확인 조건": join(e.get("next_evidence") for e in sources),
           "검수 항목": join(labels), "대표 와인": parent.get("name_ko") or item["name_ko"],
           "연도": item["vintage_year"], "상품명": item["name_ko"], "확인할 내용": join(details),
           "기존 검수": join(PREVIOUS.get(e["result"], e["result"]) for e in sources),
           "기존 판단 근거": join(e["reason"] for e in sources),
           "상품 생산자": item["producer_key"], "대표 생산자": parent.get("producer_key"),
           "품종": join(item["grape_variety_keys"] or []),
           "배합(%)": join(f"{k} {v}" for k, v in (item["grape_shares"] or {}).items()),
           "상품 산지": item["region_key"], "대표 산지": parent.get("region_key"), "대상 ID": uid,
           "대표 ID": pid or uid, "규칙": join(sorted(flags)), "이전 근거 위치": join(e["ref"] for e in sources),
           "검수 기준값": basis}
    if old:
        row.update({k: old[k] for k in EDITABLE})
        if old["검수 기준값"] != basis or old["상태"] == CLOSED:
            row["상태"] = "재확인"
    if row["상태"] == "보류":
        for field in fields.values():
            field.update(route="held", next_evidence=row["다음 확인 조건"])
    elif old and status == "보류":
        for field in fields.values():
            field["route"] = "internal"
    return row, fields


def build(items, issues, previous, progress):
    groups = defaultdict(list)
    rows, assignments = [], []
    for uid, flags in issues.items():
        item = items[uid]
        flags = {k: v for k, v in flags.items() if k in LABELS and (k != "C3" or "grape_variety_keys" in v)}
        if not flags:
            continue
        parent = items.get(item["wine_item_id"] or uid, {})
        row, fields = task(item, parent, flags, previous, progress.get(uid))
        if "C5" in flags and item["wine_item_id"]:
            groups[item["wine_item_id"]].append(row)
        rows.append(row)
        assignments.append({"id": uid, "route": "held" if row["상태"] == "보류" else "internal",
                            "fields": fields, "alongside": []})
    work = {q["target_id"]: q for q in review_queue.combine(items, [], assignments, [], [], {})}
    for uid, old in progress.items():
        if uid not in work:
            if uid not in items or items[uid]["publish_status"] not in ("published", "vintage", "staging"):
                raise ValueError(f"기존 대상이 없는 자료입니다. 병합 또는 누락 확인 필요 {uid}")
            rows.append(dict(old, 상태=CLOSED))
    rows.sort(key=lambda r: (r["상태"] == CLOSED, int(r["순위"]), -len(groups.get(r["대표 ID"], [])),
                             r["대표 와인"] or "", str(r["연도"] or ""), r["대상 ID"]))
    queue = []
    for row in rows:
        if q := work.get(row["대상 ID"]):
            queue.append(dict(q, status=row["상태"], owner=row["담당"], memo=row["처리 메모"],
                              basis=row["검수 기준값"], priority=row["순위"]))
    return rows, queue, groups

def family_rows(groups, labels=None):
    labels = labels or {}

    def name(key):
        return labels.get(key) or key or "미상"

    for pid, batch in sorted(groups.items(), key=lambda g: (-len(g[1]), g[0])):
        first = batch[0]
        yield {"대표 와인": first["대표 와인"], "대상 수": len(batch), "대표 생산자": name(first["대표 생산자"]),
               "빈티지 생산자": " / ".join(sorted({name(r["상품 생산자"]) for r in batch})),
               "연도": " / ".join(sorted(str(r["연도"]) for r in batch)),
               "기존 확인": sum("기존 확인" in r["기존 검수"] for r in batch),
               "기존 근거 재사용": sum("기존 근거" in r["기존 검수"] for r in batch),
               "보류": sum(r["상태"] == "보류" for r in batch), "대표 ID": pid}


def write_csv(path, columns, rows):
    with path.open("w", encoding="utf-8-sig", newline="") as out:
        writer = csv.DictWriter(out, fieldnames=columns)
        writer.writeheader()
        for row in rows:
            writer.writerow({k: "'" + v if isinstance(v, str) and v.lstrip().startswith(("=", "+", "-", "@"))
                             else v for k, v in row.items()})


def write_lines(path, rows):
    with path.open("w", encoding="utf-8") as out:
        for row in rows:
            print(json.dumps(row, ensure_ascii=False, allow_nan=False), file=out)


def refresh(folder, snapshot=None):
    from tools.catalog.manage.store import WORK,DATABASE
    if (folder.resolve().parent == WORK/"collect" and DATABASE.is_file() and DATABASE.stat().st_size):
        raise ValueError("검수 상태는 tools.catalog.manage review에서 변경하세요")
    baseline = folder / "inputs.jsonl.gz"
    current = folder / "current.jsonl.gz"
    source = snapshot or (current if current.exists() else baseline)
    items = read_items(source)
    original = read_items(baseline) if source != baseline else items
    if missing := original.keys() - items.keys():
        raise ValueError(f"원본보다 빠진 와인이 {len(missing)}건 있습니다. 누락 또는 병합을 확인하세요.")
    prior = {}
    for line in (folder / "previous.jsonl").read_text(encoding="utf-8").splitlines():
        entry = json.loads(line)
        uid = entry["id"]
        if all(not key or items.get(key) == original.get(key) for key in (uid, entry["parent_id"])):
            prior[uid, entry["rule"], entry["detail"]] = entry
    register = folder / REGISTER
    stamp = register.stat().st_mtime_ns if register.exists() else None
    progress = read_progress(register)
    vocab = check.Vocab.load()
    issues = triage.issues(items, vocab, datetime.date.today().year)
    rows, queue, groups = build(items, issues, prior, progress)
    # Dictionary decisions are reusable only for the very same meaning and evidence.
    reviewed = {}
    for path in sorted(folder.parent.glob("*_dictionary_evidence/out_*.jsonl")):
        for record in map(json.loads, path.read_text(encoding="utf-8").splitlines()):
            if record.get("category") == "wine" and record.get("domain") == "grape":
                key = record["key"], record["basis"]
                if reviewed.setdefault(key, record) != record:
                    raise ValueError(f"품종 검수 결과 충돌 {key[0]}")
    terms = []
    for term in dictionary_queue.build(items, folder):
        if term["domain"] != "grape" or "missing_term" not in term["issues"]:
            continue
        old = reviewed.get((term["key"], term["basis"]), {})
        if old:
            term.update(review=old, route="held" if old["result"] == "deferred" else "previous")
        terms.append(term)
    terms.sort(key=lambda r: (-len(r["item_ids"]), r["key"]))
    if {uid for uid, flags in issues.items() if "C6" in flags} - {uid for r in terms for uid in r["item_ids"]}:
        raise ValueError("품종 사전 검수 대상이 누락됐습니다")
    with tempfile.TemporaryDirectory(dir=folder) as temp:
        tmp = Path(temp)
        if snapshot:
            with gzip.open(tmp / current.name, "wt", encoding="utf-8") as saved:
                for row in items.values():
                    print(json.dumps(row, ensure_ascii=False, allow_nan=False), file=saved)
        write_csv(tmp / REGISTER, COLUMNS, rows)
        names = folder / "producer_names.json"
        labels = json.loads(names.read_text(encoding="utf-8")) if names.exists() else {}
        write_csv(tmp / "대표와인별.csv", ("대표 와인", "대상 수", "대표 생산자", "빈티지 생산자", "연도",
                  "기존 확인", "기존 근거 재사용", "보류", "대표 ID"), family_rows(groups, labels))
        write_csv(tmp / "품종사전.csv", ("품종 키", "대상 수", "이전 검수", "기존 근거", "다음 확인 조건", "대상 ID"),
                  ({"품종 키": r["key"], "대상 수": len(r["item_ids"]),
                    "이전 검수": PREVIOUS.get(r.get("review", {}).get("result"), "대조 필요"),
                    "기존 근거": r.get("review", {}).get("reason"),
                    "다음 확인 조건": r.get("review", {}).get("next_evidence"),
                    "대상 ID": " / ".join(r["item_ids"])} for r in terms))
        write_lines(tmp / "review_queue.jsonl", queue)
        write_lines(tmp / "dictionary_queue.jsonl", terms)
        if stamp != (register.stat().st_mtime_ns if register.exists() else None):
            raise ValueError("갱신 도중 검수 목록이 편집되었습니다. 다시 실행하세요.")
        for file in tmp.iterdir():
            file.replace(folder / file.name)
    print(f"검수 {len(queue):,}건 · 대표 와인 {len(groups)}개 · 품종 {len(terms)}개", dict(Counter(r["상태"] for r in rows)))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--snapshot", type=Path, help="갱신할 전체 와인 자료 JSONL 또는 JSONL.gz")
    args = parser.parse_args()
    refresh(args.folder, args.snapshot)
