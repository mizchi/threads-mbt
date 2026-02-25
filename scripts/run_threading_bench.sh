#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

OUT_DIR="${ATOMICS_BENCH_OUT_DIR:-$PROJECT_ROOT/benchmarks/results}"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"
OUT_PATH="$OUT_DIR/$TIMESTAMP.json"
THREADS="${ATOMICS_BENCH_THREADS:-8}"
WARMUP="${ATOMICS_BENCH_WARMUP:-2}"
RUNS="${ATOMICS_BENCH_RUNS:-5}"
LOOPS="${ATOMICS_BENCH_LOOPS:-2048}"
INNER_ITERATIONS="${ATOMICS_BENCH_INNER_ITERATIONS:-16}"

: "${ATOMICS_WASMTIME_WASI_FLAGS:=threads=y}"
: "${ATOMICS_WASMTIME_WASM_FLAGS:=threads=y shared-memory=y}"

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

mkdir -p "$OUT_DIR"

TMP_NATIVE="$(mktemp "${TMPDIR:-/tmp}/atomics_bench_native.XXXXXX")"
TMP_JS="$(mktemp "${TMPDIR:-/tmp}/atomics_bench_js.XXXXXX")"
TMP_WASM="$(mktemp "${TMPDIR:-/tmp}/atomics_bench_wasm.XXXXXX")"

cleanup() {
  rm -f "$TMP_NATIVE" "$TMP_JS" "$TMP_WASM"
}
trap cleanup EXIT

now_ms() {
  node -e 'process.stdout.write(String(Date.now()))'
}

run_native_once() {
  moon -q run src/threading_bench \
    --target native \
    "threads=$THREADS" \
    "warmup=0" \
    "iterations=$INNER_ITERATIONS" \
    "loops=$LOOPS" | tail -n 1
}

run_js_once() {
  moon -q run src/threading_bench \
    --target js \
    "threads=$THREADS" \
    "warmup=0" \
    "iterations=$INNER_ITERATIONS" \
    "loops=$LOOPS" | tail -n 1
}

collect_moon_backend() {
  local label="$1"
  local outfile="$2"
  local runner="$3"

  echo "[bench] $label warmup ($WARMUP runs)"
  for _ in $(seq 1 "$WARMUP"); do
    "$runner" >/dev/null
  done

  echo "[bench] $label measurement ($RUNS runs)"
  for _ in $(seq 1 "$RUNS"); do
    "$runner" >>"$outfile"
  done
}

wasm_scenario_name() {
  case "$1" in
    0) echo "spawn_join_overhead" ;;
    1) echo "entry_dispatch_cost" ;;
    2) echo "parallel_counter" ;;
    3) echo "mutex_contention" ;;
    *)
      echo "unknown_scenario"
      return 1
      ;;
  esac
}

run_wasm_once() {
  local scenario_id="$1"
  local scenario_name
  scenario_name="$(wasm_scenario_name "$scenario_id")"

  local started_ms
  started_ms="$(now_ms)"

  local raw_output
  set +e
  raw_output="$(
    "$PROJECT_ROOT/scripts/wasmtime_run.sh" \
      --invoke wasi_bench_run_scenario \
      "$WASM_PATH" \
      "$scenario_id" \
      "$THREADS" \
      0 \
      "$INNER_ITERATIONS" \
      "$LOOPS" \
      2>&1
  )"
  local wasm_status=$?
  set -e
  if [ "$wasm_status" -ne 0 ]; then
    echo "$raw_output" >&2
    echo "wasm benchmark invoke failed (scenario=$scenario_id)" >&2
    exit "$wasm_status"
  fi

  local checksum
  checksum="$(
    printf '%s\n' "$raw_output" | awk '/^-?[0-9]+$/{ value=$0 } END { if (value != "") print value }'
  )"

  if ! printf '%s' "$checksum" | grep -Eq '^-?[0-9]+$'; then
    echo "$raw_output" >&2
    echo "failed to parse wasm benchmark output (scenario=$scenario_id)" >&2
    exit 1
  fi

  local ended_ms
  ended_ms="$(now_ms)"
  local elapsed_ms
  elapsed_ms="$((ended_ms - started_ms))"

  printf '{"scenario":"%s","elapsed_ms":%s,"checksum":%s}\n' \
    "$scenario_name" \
    "$elapsed_ms" \
    "$checksum"
}

collect_wasm_backend() {
  echo "[bench] wasi_threads warmup ($WARMUP runs x 4 scenarios)"
  for scenario_id in 0 1 2 3; do
    for _ in $(seq 1 "$WARMUP"); do
      run_wasm_once "$scenario_id" >/dev/null
    done
  done

  echo "[bench] wasi_threads measurement ($RUNS runs x 4 scenarios)"
  for scenario_id in 0 1 2 3; do
    for _ in $(seq 1 "$RUNS"); do
      run_wasm_once "$scenario_id" >>"$TMP_WASM"
    done
  done
}

collect_moon_backend "native" "$TMP_NATIVE" run_native_once
collect_moon_backend "node_worker" "$TMP_JS" run_js_once

moon -q build src/threading_bench_wasm --target wasm
WASM_PATH="$PROJECT_ROOT/_build/wasm/debug/build/threading_bench_wasm/threading_bench_wasm.wasm"
if [ ! -f "$WASM_PATH" ]; then
  echo "wasm benchmark binary not found: $WASM_PATH" >&2
  exit 1
fi
collect_wasm_backend

OS_NAME="$(uname -s)"
ARCH_NAME="$(uname -m)"
HOST_NAME="$(hostname)"
CPU_MODEL="$(node -e 'const os=require("node:os"); const model=(os.cpus()[0] && os.cpus()[0].model) || "unknown"; process.stdout.write(model.replace(/\s+/g," ").trim());')"
NODE_VERSION="$(node -v)"
if command -v deno >/dev/null 2>&1; then
  DENO_VERSION="$(deno --version | head -n 1 | awk '{print $2}')"
else
  DENO_VERSION="unavailable"
fi
MOON_VERSION="$(moon version | head -n 1)"
WASMTIME_BIN="${ATOMICS_WASMTIME_BIN:-wasmtime}"
WASMTIME_VERSION="$("$WASMTIME_BIN" --version | head -n 1)"

export BENCH_TMP_NATIVE="$TMP_NATIVE"
export BENCH_TMP_JS="$TMP_JS"
export BENCH_TMP_WASM="$TMP_WASM"
export BENCH_OUT_PATH="$OUT_PATH"
export BENCH_THREADS="$THREADS"
export BENCH_WARMUP="$WARMUP"
export BENCH_RUNS="$RUNS"
export BENCH_LOOPS="$LOOPS"
export BENCH_INNER_ITERATIONS="$INNER_ITERATIONS"
export BENCH_OS="$OS_NAME"
export BENCH_ARCH="$ARCH_NAME"
export BENCH_HOST="$HOST_NAME"
export BENCH_CPU_MODEL="$CPU_MODEL"
export BENCH_NODE_VERSION="$NODE_VERSION"
export BENCH_DENO_VERSION="$DENO_VERSION"
export BENCH_MOON_VERSION="$MOON_VERSION"
export BENCH_WASMTIME_VERSION="$WASMTIME_VERSION"
export BENCH_WASI_FLAGS="$ATOMICS_WASMTIME_WASI_FLAGS"
export BENCH_WASM_FLAGS="$ATOMICS_WASMTIME_WASM_FLAGS"

node <<'NODE'
const fs = require("node:fs");

const scenarioOrder = [
  "spawn_join_overhead",
  "parallel_counter",
  "mutex_contention",
  "entry_dispatch_cost",
];

function readJsonLines(path) {
  const text = fs.readFileSync(path, "utf8");
  return text
    .split("\n")
    .map((line) => line.trim())
    .filter((line) => line.length > 0)
    .map((line) => JSON.parse(line));
}

function toNumber(value) {
  if (typeof value === "number") {
    return value;
  }
  if (typeof value === "string") {
    const parsed = Number(value);
    if (Number.isFinite(parsed)) {
      return parsed;
    }
  }
  throw new Error(`expected numeric value, got: ${value}`);
}

function percentile(sortedSamples, p) {
  if (sortedSamples.length === 0) {
    return 0;
  }
  const index = Math.min(
    sortedSamples.length - 1,
    Math.max(0, Math.ceil(sortedSamples.length * p) - 1),
  );
  return sortedSamples[index];
}

function summary(samplesMs) {
  const sorted = [...samplesMs].sort((a, b) => a - b);
  const total = samplesMs.reduce((sum, x) => sum + x, 0);
  return {
    runs: samplesMs.length,
    mean_ms: total / samplesMs.length,
    median_ms:
      sorted.length % 2 === 1
        ? sorted[(sorted.length - 1) / 2]
        : (sorted[sorted.length / 2 - 1] + sorted[sorted.length / 2]) / 2,
    p95_ms: percentile(sorted, 0.95),
    min_ms: sorted[0],
    max_ms: sorted[sorted.length - 1],
  };
}

function checksumSummary(samples) {
  const sorted = [...samples].sort((a, b) => a - b);
  return {
    min: sorted[0],
    max: sorted[sorted.length - 1],
    median:
      sorted.length % 2 === 1
        ? sorted[(sorted.length - 1) / 2]
        : (sorted[sorted.length / 2 - 1] + sorted[sorted.length / 2]) / 2,
  };
}

function aggregateMoonReports(lines, backendName, runtimeName) {
  const grouped = new Map();
  for (const line of lines) {
    for (const scenario of line.scenarios) {
      const name = scenario.scenario;
      if (!grouped.has(name)) {
        grouped.set(name, { samples_ms: [], checksum_samples: [] });
      }
      const bucket = grouped.get(name);
      bucket.samples_ms.push(toNumber(scenario.elapsed_ms));
      bucket.checksum_samples.push(toNumber(scenario.checksum));
    }
  }

  const scenarios = scenarioOrder
    .filter((name) => grouped.has(name))
    .map((name) => {
      const bucket = grouped.get(name);
      return {
        scenario: name,
        samples_ms: bucket.samples_ms,
        checksum_samples: bucket.checksum_samples,
        summary: summary(bucket.samples_ms),
        checksum_summary: checksumSummary(bucket.checksum_samples),
      };
    });

  return {
    backend: backendName,
    runtime: runtimeName,
    scenarios,
  };
}

function aggregateWasmReports(lines) {
  const grouped = new Map();
  for (const line of lines) {
    const name = line.scenario;
    if (!grouped.has(name)) {
      grouped.set(name, { samples_ms: [], checksum_samples: [] });
    }
    const bucket = grouped.get(name);
    bucket.samples_ms.push(toNumber(line.elapsed_ms));
    bucket.checksum_samples.push(toNumber(line.checksum));
  }

  const scenarios = scenarioOrder
    .filter((name) => grouped.has(name))
    .map((name) => {
      const bucket = grouped.get(name);
      return {
        scenario: name,
        samples_ms: bucket.samples_ms,
        checksum_samples: bucket.checksum_samples,
        summary: summary(bucket.samples_ms),
        checksum_summary: checksumSummary(bucket.checksum_samples),
      };
    });

  return {
    backend: "wasi_threads",
    runtime: "wasmtime",
    scenarios,
  };
}

const nativeLines = readJsonLines(process.env.BENCH_TMP_NATIVE);
const jsLines = readJsonLines(process.env.BENCH_TMP_JS);
const wasmLines = readJsonLines(process.env.BENCH_TMP_WASM);

if (nativeLines.length === 0 || jsLines.length === 0 || wasmLines.length === 0) {
  throw new Error("benchmark data is empty");
}

const runs = Number(process.env.BENCH_RUNS);
for (const [name, lines] of [
  ["native", nativeLines],
  ["node_worker", jsLines],
]) {
  if (lines.length !== runs) {
    throw new Error(`${name} run count mismatch: expected ${runs}, got ${lines.length}`);
  }
}
for (const scenarioName of scenarioOrder) {
  const count = wasmLines.filter((line) => line.scenario === scenarioName).length;
  if (count !== runs) {
    throw new Error(
      `wasi_threads run count mismatch for ${scenarioName}: expected ${runs}, got ${count}`,
    );
  }
}

const out = {
  schema_version: 1,
  generated_at: new Date().toISOString(),
  config: {
    threads: Number(process.env.BENCH_THREADS),
    warmup: Number(process.env.BENCH_WARMUP),
    runs,
    loops_per_thread: Number(process.env.BENCH_LOOPS),
    inner_iterations: Number(process.env.BENCH_INNER_ITERATIONS),
  },
  environment: {
    os: process.env.BENCH_OS,
    arch: process.env.BENCH_ARCH,
    hostname: process.env.BENCH_HOST,
    cpu_model: process.env.BENCH_CPU_MODEL,
    versions: {
      node: process.env.BENCH_NODE_VERSION,
      deno: process.env.BENCH_DENO_VERSION,
      moon: process.env.BENCH_MOON_VERSION,
      wasmtime: process.env.BENCH_WASMTIME_VERSION,
    },
    wasmtime_flags: {
      wasi: process.env.BENCH_WASI_FLAGS,
      wasm: process.env.BENCH_WASM_FLAGS,
    },
  },
  backends: [
    aggregateMoonReports(nativeLines, "native", "moon native"),
    aggregateMoonReports(jsLines, "node_worker", "moon js (node)"),
    aggregateWasmReports(wasmLines),
  ],
};

fs.writeFileSync(process.env.BENCH_OUT_PATH, `${JSON.stringify(out, null, 2)}\n`);
NODE

echo "$OUT_PATH"
