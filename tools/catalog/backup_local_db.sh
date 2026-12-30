#!/usr/bin/env bash
# Back up the local catalog DB (manual-import/fill-work/rows.sqlite3) before a write job,
# then prune old backups.
#
#   tools/catalog/backup_local_db.sh "what the next job does"
#   tools/catalog/backup_local_db.sh --pin "live sync 2026-10-24"   # kept until the next --pin
#
# Backups live in manual-import/fill-work/backups/ as rows.YYYY-MM-DD-HHMM.sqlite3. The newest
# KEEP files stay, plus the one pinned file (the state right before the last live sync).
# Everything else is deleted. backups/index.tsv records when and why each backup was made.
set -euo pipefail
umask 077
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
if [[ -f "$ROOT/.git" ]]; then
  ROOT=$(dirname "$(git -C "$ROOT" rev-parse --path-format=absolute --git-common-dir)")
fi
WORK="${SOOL_FILL_WORK_DIR:-$ROOT/manual-import/fill-work}"  # override only for tests
DB="$WORK/rows.sqlite3"
DIR="$WORK/backups"
KEEP=7

PIN=0
if [ "${1:-}" = "--pin" ]; then PIN=1; shift; fi
NOTE="${1:-}"
if [ -z "$NOTE" ]; then echo "usage: backup_local_db.sh [--pin] \"note\"" >&2; exit 2; fi

if [ ! -s "$DB" ]; then
  echo "백업 중단. 상품 DB가 없거나 비어 있습니다 ($DB)" >&2
  exit 1
fi
mkdir -p "$DIR"
STAMP=$(date +%Y-%m-%d-%H%M)
python3 - "$DB" "$DIR" "$STAMP" "$PIN" "$NOTE" "$KEEP" <<'PY'
import fcntl
import sqlite3
import sys
from contextlib import closing
from pathlib import Path

source, folder = map(Path, sys.argv[1:3])
stamp, pin, note, keep = sys.argv[3:]
with closing(sqlite3.connect(source.resolve().as_uri() + "?mode=ro", uri=True, timeout=300)) as src:
    if not src.execute("select 1 from products limit 1").fetchone():
        raise SystemExit("백업 중단. 상품이 없는 DB입니다.")
    # Serialize publication and rotation across sessions. An interrupted copy
    # must never be listed, pinned, or counted as a good backup.
    with (folder / "index.tsv").open("a+", encoding="utf-8") as index:
        fcntl.flock(index, fcntl.LOCK_EX)
        index.seek(0)
        used = {line.partition("\t")[0] for line in index}
        target = folder / f"rows.{stamp}.sqlite3"
        n = 0
        while target.name in used or target.exists() or target.is_symlink():
            n += 1
            target = folder / f"rows.{stamp}-{n:03}.sqlite3"

        stage = folder / ".rows.incomplete"
        for suffix in ("", "-journal", "-wal", "-shm"):
            (folder / (stage.name + suffix)).unlink(missing_ok=True)
        try:
            with closing(sqlite3.connect(stage)) as dst:
                src.backup(dst)
                if (dst.execute("pragma quick_check").fetchone()[0] != "ok"
                        or dst.execute("pragma foreign_key_check").fetchone()
                        or not dst.execute("select 1 from products limit 1").fetchone()):
                    raise SystemExit("백업 중단. 상품을 확인할 수 없습니다.")
            stage.rename(target)
        finally:
            stage.unlink(missing_ok=True)

        index.write(f"{target.name}\t{'pin' if pin == '1' else '-'}\t{note}\n")
        index.flush()
        marker = folder / "pinned.txt"
        if pin == "1":
            temporary = folder / ".pinned.tmp"
            temporary.write_text(target.name + "\n")
            temporary.replace(marker)
        pinned = marker.read_text().strip() if marker.exists() else None
        previous = sorted((p for p in folder.glob("rows.*.sqlite3") if p != target),
                          key=lambda p: p.stat().st_mtime_ns, reverse=True)
        for old in previous[int(keep) - 1:]:
            if old.name != pinned:
                old.unlink()
        print(target)
PY
