#!/usr/bin/env bash
# Deploy only what changed between <since-commit> and HEAD, so unrelated apps keep running.
#   stacks/<app>/ or caddy/sites/<app>.caddy changed -> pull + recreate that app
#   caddy/ changed                                   -> validate + reload Caddy
#   stacks/core/ changed                             -> pull + recreate Caddy
# Usage: scripts/deploy-changed.sh [since-commit]
# Without an argument it compares against the last fully deployed commit (.deployed-sha),
# so a manual run or an earlier pull cannot hide a change. With no marker it deploys everything.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

MARK=".deployed-sha"
SINCE="${1:-}"
[[ -n "$SINCE" || ! -f "$MARK" ]] || SINCE="$(cat "$MARK")"

if [[ -z "$SINCE" ]] || ! git cat-file -e "${SINCE}^{commit}" 2>/dev/null; then
  echo "No known last deploy: deploying everything"
  exec make deploy
fi

changed="$(git diff --name-only "$SINCE" HEAD)"
if [[ -z "$changed" ]]; then
  echo "Nothing changed since $SINCE"
  git rev-parse HEAD > "$MARK"
  exit 0
fi

make up-core

if grep -q '^stacks/core/' <<<"$changed"; then
  make deploy-core
fi

for dir in stacks/*/; do
  app="$(basename "$dir")"
  [[ "$app" == "core" || "$app" == _* ]] && continue
  if grep -Eq "^(stacks/$app/|caddy/sites/$app\.caddy)" <<<"$changed"; then
    "$ROOT/scripts/deploy-app.sh" "$app"
  else
    echo "unchanged: $app"
  fi
done

if grep -q '^caddy/' <<<"$changed" || grep -q '^stacks/' <<<"$changed"; then
  make reload-caddy
fi

git rev-parse HEAD > "$MARK"
