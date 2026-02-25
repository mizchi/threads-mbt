#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

TARGET_GLOBS=(
  "$PROJECT_ROOT/src/backend_node.mbt"
  "$PROJECT_ROOT/src/backend_web_worker.mbt"
  "$PROJECT_ROOT/src/backend/node/main.mbt"
  "$PROJECT_ROOT/src/backend/web_worker/main.mbt"
)

PATTERNS=(
  'new[[:space:]]+Function[[:space:]]*\('
  '\beval[[:space:]]*\('
  'dispatch_source'
  'setDispatchSource'
  'resetDispatchSource'
  'threads_set_dispatch_source'
  'threads_reset_dispatch_source'
)

for pattern in "${PATTERNS[@]}"; do
  if rg -n --hidden --glob '*.mbt' -e "$pattern" "${TARGET_GLOBS[@]}" >/dev/null; then
    echo "[security] forbidden dynamic-dispatch pattern detected: $pattern" >&2
    rg -n --hidden --glob '*.mbt' -e "$pattern" "${TARGET_GLOBS[@]}" >&2
    exit 1
  fi
done

echo "[security] no dynamic eval/dispatch-source patterns found."
