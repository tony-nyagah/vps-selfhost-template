#!/usr/bin/env bash
# Pull and recreate one app. Other apps and the proxy are not touched.
# Usage: scripts/deploy-app.sh <app>
set -euo pipefail

APP="${1:?usage: deploy-app.sh <app>}"
COMPOSE="${COMPOSE:-podman compose}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

[[ "$APP" =~ ^[a-z0-9][a-z0-9-]*$ ]] || { echo "invalid app name: $APP" >&2; exit 1; }
[[ -f "$ROOT/stacks/$APP/compose.yml" ]] || { echo "stacks/$APP/compose.yml not found" >&2; exit 1; }
[[ -f "$ROOT/stacks/$APP/.env" ]] || { echo "stacks/$APP/.env is missing: create it from .env.example on the VPS" >&2; exit 1; }

cd "$ROOT"
echo "==> $APP"
# $COMPOSE is intentionally unquoted: it is a command plus subcommand ("podman compose")
$COMPOSE -p "$APP" --env-file "stacks/$APP/.env" -f "stacks/$APP/compose.yml" pull
$COMPOSE -p "$APP" --env-file "stacks/$APP/.env" -f "stacks/$APP/compose.yml" up -d --force-recreate
