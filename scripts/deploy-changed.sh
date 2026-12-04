#!/usr/bin/env bash
# Deploy only what changed between <since-commit> and HEAD, so unrelated apps keep running.
#   stacks/<app>/ or caddy/sites/<app>.caddy changed -> pull + recreate that app
#   caddy/ changed                                   -> validate + reload Caddy
#   stacks/core/ changed                             -> pull + recreate Caddy
# Usage: scripts/deploy-changed.sh <since-commit>
set -euo pipefail

SINCE="${1:?usage: deploy-changed.sh <since-commit>}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

changed="$(git diff --name-only "$SINCE" HEAD)"
if [[ -z "$changed" ]]; then
  echo "Nothing changed since $SINCE"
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
