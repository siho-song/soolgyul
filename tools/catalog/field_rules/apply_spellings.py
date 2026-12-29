"""이름 표기 통일 적용기 (규칙 I4). 기존 이름은 검색 별칭으로 남긴다.

    python -m tools.catalog.field_rules.apply_spellings --dry-run
    python -m tools.catalog.field_rules.apply_spellings --apply
"""
import argparse
import json
from pathlib import Path

from tools.catalog.intake import apply_batch
from tools.catalog.local_rows import open_catalog
from tools.catalog.normalization.names import canonical_name, replacements
from .check import DEFAULT_DB


def spelling_changes(path):
    rules = replacements()
    with open_catalog(path) as conn:
        for uid, current in conn.execute("select id, current from products"):
            item = json.loads(current)["item"]
            name = item.get("name_ko") or ""
            if canonical_name(name, rules) != name:
                # Send the original title through the same cleaner as any other import.
                yield {"id": uid, "before": {"name_ko": name}, "after": {"name_ko": name}}


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--db", type=Path, default=DEFAULT_DB)
    mode = p.add_mutually_exclusive_group(required=True)
    mode.add_argument("--apply", action="store_true")
    mode.add_argument("--backup", type=Path, help="적용하고 관리 백업에 대한 바로가기를 남긴다")
    mode.add_argument("--dry-run", action="store_true")
    p.add_argument("--show", type=int, default=15)
    a = p.parse_args(argv)
    if a.backup and (a.backup.exists() or a.backup.is_symlink()):
        p.error(f"백업 파일이 이미 있어요: {a.backup}")
    ready = apply_batch(a.db, spelling_changes(a.db), apply=not a.dry_run, backup_link=a.backup)
    print(f"바꿀 이름 {len(ready):,}개")
    for old, new in list(ready.values())[:a.show]:
        print(f"  {old['item']['name_ko']}  →  {new['item']['name_ko']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
