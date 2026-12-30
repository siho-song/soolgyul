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
OUT="$DIR/rows.$STAMP.sqlite3"
if [ -e "$OUT" ]; then OUT="$DIR/rows.$STAMP-$(date +%S).sqlite3"; fi

python3 - "$DB" "$OUT" <<'PY'
import sqlite3, sys
from contextlib import closing
from pathlib import Path

source, target = map(Path, sys.argv[1:])
with closing(sqlite3.connect(source.resolve().as_uri() + "?mode=ro", uri=True, timeout=300)) as src:
    if not src.execute("select 1 from products limit 1").fetchone():
        raise SystemExit("백업 중단. 상품이 없는 DB입니다.")
    target.touch(exist_ok=False)
    try:
        with closing(sqlite3.connect(target)) as dst:
            src.backup(dst)
            if (dst.execute("pragma quick_check").fetchone()[0] != "ok"
                    or dst.execute("pragma foreign_key_check").fetchone()
                    or not dst.execute("select 1 from products limit 1").fetchone()):
                raise SystemExit("백업 중단. 상품을 확인할 수 없습니다.")
    except BaseException:
        target.unlink(missing_ok=True)
        raise
PY

printf '%s\t%s\t%s\n' "$(basename "$OUT")" "$([ $PIN = 1 ] && echo pin || echo -)" "$NOTE" >> "$DIR/index.tsv"
if [ $PIN = 1 ]; then basename "$OUT" > "$DIR/pinned.txt"; fi

PINNED=$(cat "$DIR/pinned.txt" 2>/dev/null || true)
ls -1t "$DIR"/rows.*.sqlite3 | tail -n +$((KEEP + 1)) | while read -r f; do
  [ "$(basename "$f")" = "$PINNED" ] && continue
  rm -f "$f"
done
echo "$OUT"
