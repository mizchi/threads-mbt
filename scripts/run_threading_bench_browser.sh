#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

OUT_DIR="${ATOMICS_BENCH_OUT_DIR:-$PROJECT_ROOT/benchmarks/results}"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"
OUT_PATH="$OUT_DIR/$TIMESTAMP-browser.json"
THREADS="${ATOMICS_BENCH_THREADS:-8}"
WARMUP="${ATOMICS_BENCH_WARMUP:-2}"
RUNS="${ATOMICS_BENCH_RUNS:-5}"
LOOPS="${ATOMICS_BENCH_LOOPS:-2048}"
INNER_ITERATIONS="${ATOMICS_BENCH_INNER_ITERATIONS:-16}"
HEADLESS="${ATOMICS_BENCH_BROWSER_HEADLESS:-true}"
TIMEOUT_MS="${ATOMICS_BENCH_BROWSER_TIMEOUT_MS:-120000}"

if ! command -v npx >/dev/null 2>&1; then
  echo "npx is required (install Node.js/npm first)" >&2
  exit 1
fi

if ! [[ "$THREADS" =~ ^[0-9]+$ ]] || [ "$THREADS" -le 0 ]; then
  echo "ATOMICS_BENCH_THREADS must be a positive integer: $THREADS" >&2
  exit 1
fi
if ! [[ "$WARMUP" =~ ^[0-9]+$ ]]; then
  echo "ATOMICS_BENCH_WARMUP must be a non-negative integer: $WARMUP" >&2
  exit 1
fi
if ! [[ "$RUNS" =~ ^[0-9]+$ ]] || [ "$RUNS" -lt 3 ]; then
  echo "ATOMICS_BENCH_RUNS must be an integer >= 3: $RUNS" >&2
  exit 1
fi
if ! [[ "$LOOPS" =~ ^[0-9]+$ ]] || [ "$LOOPS" -le 0 ]; then
  echo "ATOMICS_BENCH_LOOPS must be a positive integer: $LOOPS" >&2
  exit 1
fi
if ! [[ "$INNER_ITERATIONS" =~ ^[0-9]+$ ]] || [ "$INNER_ITERATIONS" -le 0 ]; then
  echo "ATOMICS_BENCH_INNER_ITERATIONS must be a positive integer: $INNER_ITERATIONS" >&2
  exit 1
fi
if ! [[ "$TIMEOUT_MS" =~ ^[0-9]+$ ]] || [ "$TIMEOUT_MS" -le 0 ]; then
  echo "ATOMICS_BENCH_BROWSER_TIMEOUT_MS must be a positive integer: $TIMEOUT_MS" >&2
  exit 1
fi
if [ "$HEADLESS" != "true" ] && [ "$HEADLESS" != "false" ]; then
  echo "ATOMICS_BENCH_BROWSER_HEADLESS must be true or false: $HEADLESS" >&2
  exit 1
fi

mkdir -p "$OUT_DIR"

moon -q build src/threading_bench_browser --target js
JS_PATH="$PROJECT_ROOT/_build/js/debug/build/threading_bench_browser/threading_bench_browser.js"
if [ ! -f "$JS_PATH" ]; then
  echo "browser benchmark bundle not found: $JS_PATH" >&2
  exit 1
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/atomics_bench_browser.XXXXXX")"
cleanup() {
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

cp "$JS_PATH" "$TMP_DIR/threading_bench_browser.js"
if [ -f "$JS_PATH.map" ]; then
  cp "$JS_PATH.map" "$TMP_DIR/threading_bench_browser.js.map"
fi

cat >"$TMP_DIR/index.html" <<HTML
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>atomics web worker benchmark</title>
</head>
<body>
  <script>
    globalThis.__atomics_bench_config = {
      threads: $THREADS,
      warmup: $WARMUP,
      iterations: $INNER_ITERATIONS,
      loops_per_thread: $LOOPS
    };
  </script>
  <script src="./threading_bench_browser.js"></script>
</body>
</html>
HTML

OS_NAME="$(uname -s)"
ARCH_NAME="$(uname -m)"
HOST_NAME="$(hostname)"
CPU_MODEL="$(node -e 'const os=require("node:os"); const model=(os.cpus()[0] && os.cpus()[0].model) || "unknown"; process.stdout.write(model.replace(/\s+/g," ").trim());')"
NODE_VERSION="$(node -v)"
MOON_VERSION="$(moon version | head -n 1)"

echo "[bench] web_worker warmup is embedded in benchmark iteration ($WARMUP runs per scenario)"
echo "[bench] web_worker measurement ($RUNS browser runs)"

export BENCH_BROWSER_ROOT="$TMP_DIR"
export BENCH_OUT_PATH="$OUT_PATH"
export BENCH_THREADS="$THREADS"
export BENCH_WARMUP="$WARMUP"
export BENCH_RUNS="$RUNS"
export BENCH_LOOPS="$LOOPS"
export BENCH_INNER_ITERATIONS="$INNER_ITERATIONS"
export BENCH_BROWSER_HEADLESS="$HEADLESS"
export BENCH_BROWSER_TIMEOUT_MS="$TIMEOUT_MS"
export BENCH_OS="$OS_NAME"
export BENCH_ARCH="$ARCH_NAME"
export BENCH_HOST="$HOST_NAME"
export BENCH_CPU_MODEL="$CPU_MODEL"
export BENCH_NODE_VERSION="$NODE_VERSION"
export BENCH_MOON_VERSION="$MOON_VERSION"

npx --yes --package=playwright node "$PROJECT_ROOT/scripts/run_threading_bench_browser.cjs"

echo "$OUT_PATH"
