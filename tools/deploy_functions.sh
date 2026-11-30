#!/usr/bin/env bash
# Deploys Edge Functions from a clean copy of the committed tree (HEAD), with
# the JSON they import packed (tools/functions/pack_json.ts): the dictionary
# as written is too big for a function's 5 MB upload. The copy's Deno tests
# run on the packed modules before anything is sent.
#
#   bash tools/deploy_functions.sh <project-ref> <function>...
#   bash tools/deploy_functions.sh <project-ref> --all
#
# SUPABASE_ACCESS_TOKEN must be set (the repo's .env holds it). SUPABASE_CLI
# names the CLI when `supabase` is not on the PATH.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
ref=${1:?usage: deploy_functions.sh <project-ref> <function>... | --all}
shift
[ $# -gt 0 ] || { echo "name the functions, or --all" >&2; exit 1; }

cli=${SUPABASE_CLI:-$(command -v supabase || true)}
[ -n "$cli" ] || { echo "no supabase CLI: set SUPABASE_CLI" >&2; exit 1; }

copy=$(mktemp -d)
trap 'rm -rf "$copy"' EXIT
git -C "$root" archive HEAD | tar -x -C "$copy"
deno run --allow-read --allow-write "$copy/tools/functions/pack_json.ts" \
  "$copy/supabase/functions"
(cd "$copy" && deno test --parallel --allow-read --allow-env supabase/functions/_tests)

if [ "$1" = --all ]; then
  set -- $(cd "$copy/supabase/functions" && ls -d */ | tr -d / | grep -v '^_')
fi
for fn in "$@"; do
  (cd "$copy" && "$cli" functions deploy "$fn" --project-ref "$ref" \
    --use-api --no-verify-jwt --yes)
done
