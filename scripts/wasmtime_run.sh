#!/usr/bin/env bash
set -euo pipefail

: "${ATOMICS_WASMTIME_BIN:=wasmtime}"
: "${ATOMICS_WASMTIME_WASI_FLAGS:=threads=y}"
: "${ATOMICS_WASMTIME_WASM_FLAGS:=threads=y shared-memory=y}"

if ! command -v "$ATOMICS_WASMTIME_BIN" >/dev/null 2>&1; then
  echo "wasmtime is required: $ATOMICS_WASMTIME_BIN" >&2
  exit 1
fi

WASI_ARGS=()
for flag in $ATOMICS_WASMTIME_WASI_FLAGS; do
  WASI_ARGS+=("-S" "$flag")
done

WASM_ARGS=()
for flag in $ATOMICS_WASMTIME_WASM_FLAGS; do
  WASM_ARGS+=("-W" "$flag")
done

exec "$ATOMICS_WASMTIME_BIN" run "${WASI_ARGS[@]}" "${WASM_ARGS[@]}" "$@"
