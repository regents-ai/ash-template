#!/usr/bin/env bash
set -euo pipefail

# Runs real-commit PostgreSQL concurrency proofs against a fresh throwaway local
# database (never inside Ecto Sandbox, which serializes queries on one connection
# and masks READ COMMITTED races).

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PARTITION="_cc_$$"

cleanup() {
  (
    cd "$ROOT_DIR/platform"
    PRIVY_APP_ID="${PRIVY_APP_ID:-concurrency-check}" \
      ASH_TEMPLATE_DEV_PARTITION="$PARTITION" \
      mix ecto.drop --force-drop --quiet >/dev/null 2>&1 || true
  )
}

trap cleanup EXIT

cd "$ROOT_DIR/platform"

echo "== Setting up throwaway database (partition ${PARTITION}) =="
PRIVY_APP_ID="${PRIVY_APP_ID:-concurrency-check}" \
  ASH_TEMPLATE_DEV_PARTITION="$PARTITION" \
  mix ecto.create --quiet
PRIVY_APP_ID="${PRIVY_APP_ID:-concurrency-check}" \
  ASH_TEMPLATE_DEV_PARTITION="$PARTITION" \
  mix ash_template.setup_local_auth

echo "== Running real-commit PostgreSQL concurrency checks =="
PRIVY_APP_ID="${PRIVY_APP_ID:-concurrency-check}" \
  ASH_TEMPLATE_DEV_PARTITION="$PARTITION" \
  mix run scripts/check_concurrency.exs
