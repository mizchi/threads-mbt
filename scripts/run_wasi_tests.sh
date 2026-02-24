#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

: "${ATOMICS_WASI_BACKEND_TEST_RUNS:=3}"

echo "[wasi-test] threads probe"
"$PROJECT_ROOT/scripts/run_wasi_threads_probe.sh"

echo "[wasi-test] backend probe (${ATOMICS_WASI_BACKEND_TEST_RUNS} runs)"
for i in $(seq 1 "$ATOMICS_WASI_BACKEND_TEST_RUNS"); do
  echo "[wasi-test] backend run $i/$ATOMICS_WASI_BACKEND_TEST_RUNS"
  "$PROJECT_ROOT/scripts/run_wasi_backend_probe.sh"
done
