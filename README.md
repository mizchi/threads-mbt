# atomics

Japanese version: [README.ja.md](README.ja.md)

This repository is an experimental multithread abstraction layer for MoonBit.

It aims to support `native / node worker_threads / browser web worker / wasi threads`
under one contract, and run comparable benchmark workloads across backends.

## Current Status

- Contract layer:
  - Defines `ThreadOps / AtomicOps / MutexOps / PlatformCapabilities`
  - Absorbs backend differences through capability flags
- Backend implementations:
  - `native` (`pthread` + C atomics + mutex)
  - `node_worker` (`node:worker_threads` + `SharedArrayBuffer` + `Atomics`)
  - `web_worker` (`Worker` + `SharedArrayBuffer` + `Atomics`)
  - `wasi_threads` (`wasi::thread-spawn` + pseudo join on shared metadata)
- Source layout:
  - Backend implementation sources are grouped under `src/backend/<backend>/`
  - Build entry files in `src/backend_*.mbt` are kept as regular files with the same API
- User-facing join APIs:
  - Portable async `threads_join(...)` / `threads_spawn_join(...)`
  - Sync-only `threads_join_blocking(...)` / `threads_spawn_join_blocking(...)`
- User-facing setup API:
  - `threads_auto()` / `threads_for_backend(...)` / `threads_spawn(...)`
  - `threads_spawn_registered(...)`
  - `registered_entry_*()` / `registered_entry_to_id(...)`
- Advanced helpers (backend development/testing):
  - `multithread_platform_auto()`
  - `thread_join(...)` / `thread_join_async(...)`
  - `thread_join_portable(...)` / `thread_spawn_join_portable(...)`
- Benchmarks:
  - `spawn_join_overhead / parallel_counter / mutex_contention / entry_dispatch_cost`
  - `just bench-threading` (native/node/wasi)
  - `just bench-threading-browser` (browser web worker via Playwright)

## Backend Matrix

| backend | spawn/join/detach | atomics/mutex | join strategy | note |
|---|---|---|---|---|
| `native` | ✅ | ✅ | `pthread_join` | `wait_i32` uses `nanosleep` polling |
| `node_worker` | ✅ | ✅ | worker completion wait | blocking wait on main thread is disallowed |
| `web_worker` | ✅ | ✅ | `try_join` + completion check | `threads_join` is recommended on browser main thread |
| `wasi_threads` | ✅ | ✅ | pseudo join on shared metadata | no host join API dependency |

## Current Constraints

- MoonBit-side constraints:
  - Uses FFI backends instead of MoonBit runtime threads
  - Spawn payload is `entry_id + start_arg` (aligned with WASI ABI)
- JS backend constraints (`node_worker` / `web_worker`):
  - `atomic.wait_i32(..., timeout_ns=None)` is not supported (`Unsupported`)
  - `supports_blocking_wait_on_main_thread = false`
  - `atomic_wait_i32(..., caller_context=CallerMainThread)` is rejected by the contract layer
  - Dynamic dispatch-source injection is intentionally unsupported
    (no `eval` / `new Function`-based runtime entry registration)
- Browser web worker constraints:
  - Requires `Worker` / `SharedArrayBuffer` / `Atomics`
  - Returns `Unsupported` if runtime requirements are missing
  - Main-thread inline fallback is removed (real worker spawn is required)
  - Browser main thread should use `threads_join`
- WASI backend constraints:
  - `thread.join` is a pseudo join (waits on state/result in shared metadata)
  - `current_thread_id` is best-effort
  - `moon test --target wasm` alone cannot inject required imports,
    so integration should be run via `just test-wasi`

## Key Documents

- API contract and design: `docs/multithread_api_design.md`
- Public API review and policy: `docs/public_api_surface_review.md`
- WASI threads runtime requirements: `docs/wasm_threads_requirements.md`
- Benchmark summary: `docs/threading_benchmark_report_20260225.md`
- Task list: `TODO.md`

## Recommended Public API

For application code, prefer this subset:

- `threads_auto()`
- `threads_spawn(...)`
- `threads_spawn_registered(...)`
- `threads_join(...)`
- `threads_spawn_join(...)`
- `threads_spawn_join_registered(...)`
- `threads_join_blocking(...)` / `threads_spawn_join_blocking(...)` (for sync-only contexts like wasm exports)
- `threads_spawn_join_registered_blocking(...)`
- `registered_entry_increment()` / `registered_entry_shared_counter_add()`
- `shared_start_arg_encode(...)` (for packed `entry_id=10/11` style arguments)

Low-level contract APIs (`multithread_platform*`, `thread_ops`, `atomic_wait_i32`, etc.)
remain available for backend development and tests.

## Quick Commands

```bash
just                         # check + test
just release-check-all       # fmt + info + js/native check + test
just test-wasi               # wasi integration tests
just experimental-wasi-threads-probe
just experimental-wasi-backend-probe
```

## Benchmark Quick Start

```bash
just bench-threading
just bench-threading-browser
```

## Examples

- Example index: `examples/README.md`
- Runnable packages:
  - `src/examples/node_basic`
  - `src/examples/shared_counter`
  - `src/examples/web_async`
  - `src/examples/wasi_dispatch`
  - `src/examples/unified`

Results are saved in `benchmarks/results/`.

- `just bench-threading`: `YYYYMMDD-HHMMSS.json`
- `just bench-threading-browser`: `YYYYMMDD-HHMMSS-browser.json`

Main environment variables:

- `ATOMICS_BENCH_THREADS` (default: `8`)
- `ATOMICS_BENCH_WARMUP` (default: `2`)
- `ATOMICS_BENCH_RUNS` (default: `5`, `>=3`)
- `ATOMICS_BENCH_LOOPS` (default: `2048`)
- `ATOMICS_BENCH_INNER_ITERATIONS` (default: `16`)
- `ATOMICS_BENCH_BROWSER_HEADLESS` (default: `true`)
- `ATOMICS_BENCH_BROWSER_TIMEOUT_MS` (default: `120000`)

Example:

```bash
ATOMICS_BENCH_THREADS=4 ATOMICS_BENCH_WARMUP=1 ATOMICS_BENCH_RUNS=3 ATOMICS_BENCH_LOOPS=64 just bench-threading
```

Compare the latest two results:

```bash
just bench-threading-compare
```

Browser benchmark (`just bench-threading-browser`) runs on Playwright Chromium
with a local server configured with
`Cross-Origin-Opener-Policy` / `Cross-Origin-Embedder-Policy`.

## WASI Runtime Flags

`scripts/wasmtime_run.sh` enables these by default:

- `ATOMICS_WASMTIME_WASI_FLAGS='threads=y'`
- `ATOMICS_WASMTIME_WASM_FLAGS='threads=y shared-memory=y'`

You can override them via environment variables.
