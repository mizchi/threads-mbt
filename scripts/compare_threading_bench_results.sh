#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
RESULT_DIR="${ATOMICS_BENCH_OUT_DIR:-$PROJECT_ROOT/benchmarks/results}"

old_path="${1:-}"
new_path="${2:-}"

if [ -z "$old_path" ] || [ -z "$new_path" ]; then
  mapfile -t latest_files < <(ls -1 "$RESULT_DIR"/*.json 2>/dev/null | sort)
  if [ "${#latest_files[@]}" -lt 2 ]; then
    echo "at least two benchmark result files are required in $RESULT_DIR" >&2
    exit 1
  fi
  old_path="${latest_files[-2]}"
  new_path="${latest_files[-1]}"
fi

if [ ! -f "$old_path" ]; then
  echo "missing old result file: $old_path" >&2
  exit 1
fi
if [ ! -f "$new_path" ]; then
  echo "missing new result file: $new_path" >&2
  exit 1
fi

node - "$old_path" "$new_path" <<'NODE'
const fs = require("node:fs");

const oldPath = process.argv[2];
const newPath = process.argv[3];

const oldRaw = JSON.parse(fs.readFileSync(oldPath, "utf8"));
const newRaw = JSON.parse(fs.readFileSync(newPath, "utf8"));

function toNumber(value, fallback = 0) {
  const parsed = Number(value);
  return Number.isFinite(parsed) ? parsed : fallback;
}

function normalizeLegacyReport(raw) {
  const backendMap = new Map();
  for (const entry of raw) {
    const backend = entry.backend ?? "unknown_backend";
    if (!backendMap.has(backend)) {
      backendMap.set(backend, []);
    }
    const median = toNumber(entry.summary?.median, toNumber(entry.elapsed_ms, 0));
    const p95Candidate = Number(entry.summary?.p95);
    const p95 = Number.isFinite(p95Candidate)
      ? p95Candidate
      : toNumber(entry.summary?.max, toNumber(entry.elapsed_ms, 0));
    backendMap.get(backend).push({
      scenario: entry.scenario ?? "unknown_scenario",
      summary: {
        median_ms: median,
        p95_ms: p95,
      },
    });
  }
  return {
    backends: [...backendMap.entries()].map(([backend, scenarios]) => ({
      backend,
      scenarios,
    })),
  };
}

function normalizeReport(raw) {
  if (Array.isArray(raw)) {
    return normalizeLegacyReport(raw);
  }
  if (raw && Array.isArray(raw.backends)) {
    return raw;
  }
  return { backends: [] };
}

const oldReport = normalizeReport(oldRaw);
const newReport = normalizeReport(newRaw);

function indexReport(report) {
  const index = new Map();
  for (const backend of report.backends || []) {
    for (const scenario of backend.scenarios || []) {
      const key = `${backend.backend}/${scenario.scenario}`;
      index.set(key, {
        backend: backend.backend,
        scenario: scenario.scenario,
        median: toNumber(scenario.summary?.median_ms, 0),
        p95: toNumber(scenario.summary?.p95_ms, 0),
      });
    }
  }
  return index;
}

function fmtMs(v) {
  return Number.isFinite(v) ? v.toFixed(3) : "n/a";
}

function fmtPct(v) {
  if (!Number.isFinite(v)) {
    return "n/a";
  }
  const sign = v > 0 ? "+" : "";
  return `${sign}${v.toFixed(2)}%`;
}

const oldIndex = indexReport(oldReport);
const newIndex = indexReport(newReport);
const allKeys = [...new Set([...oldIndex.keys(), ...newIndex.keys()])].sort();

console.log(`old: ${oldPath}`);
console.log(`new: ${newPath}`);
console.log("backend/scenario, median_ms(old->new, delta%), p95_ms(old->new, delta%)");

for (const key of allKeys) {
  const oldEntry = oldIndex.get(key);
  const newEntry = newIndex.get(key);

  if (!oldEntry || !newEntry) {
    console.log(`${key}, missing in one report`);
    continue;
  }

  const medianDelta = oldEntry.median === 0 ? NaN : ((newEntry.median - oldEntry.median) / oldEntry.median) * 100;
  const p95Delta = oldEntry.p95 === 0 ? NaN : ((newEntry.p95 - oldEntry.p95) / oldEntry.p95) * 100;

  console.log(
    `${key}, ${fmtMs(oldEntry.median)} -> ${fmtMs(newEntry.median)} (${fmtPct(medianDelta)}), ${fmtMs(oldEntry.p95)} -> ${fmtMs(newEntry.p95)} (${fmtPct(p95Delta)})`,
  );
}
NODE
