#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
WASM_PATH="$PROJECT_ROOT/_build/wasm/debug/build/wasi_probe/wasi_probe.wasm"

moon build src/wasi_probe --target wasm

if [ ! -f "$WASM_PATH" ]; then
  echo "wasm probe binary not found: $WASM_PATH" >&2
  exit 1
fi

"$PROJECT_ROOT/scripts/wasmtime_run.sh" "$WASM_PATH"
