# Multithread API Design (Contract First)

## Goal

MoonBit 本体が直接マルチスレッド機能を持たない前提で、次の backend を同一 API で抽象する。

- Native C (`extern "C"`): atomics + mutex + thread lifecycle
- Node.js (`extern "js"`): `node:worker_threads` + `SharedArrayBuffer` + `Atomics`
- Browser WebWorker (`extern "js"`): `Worker` + `SharedArrayBuffer` + `Atomics`
- 将来 WASI Threads: `wasi_thread_spawn` / `wasi_thread_start`

優先順位は「API 契約の安定化 > 個別 backend 実装の最適化」。

## Contract Layer

契約は [src/contract.mbt](/Users/mz/ghq/github.com/mizchi/atomics/src/contract.mbt) に配置。

- `ThreadOps`: `spawn / join / detach / current_thread_id`
- `AtomicOps`: `load/store/add/cmpxchg/wait/notify`
- `MutexOps`: `lock/try_lock/unlock`
- `PlatformCapabilities`: backend ごとの差分（`supports_join` など）を明示
- `MultithreadPlatform`: backend 実体の束ね
- `SpawnSpec`: `entry_id` + `start_arg` + options
- `RegisteredEntry`: compile-time static registry (`entry_id` の安全な別名)
- `SharedMemory`: memory boundary とサイズ制約を明示
- `AtomicI32Ref`: `SharedMemory + offset` で参照先を明示し 4 byte align を必須化
- `thread_join` / `atomic_wait_i32`: capability 事前チェック付きの安全エントリ

`multithread_platform_unsupported()` は契約テスト/段階導入用の no-op backend。

## Source Layout Policy

- backend 実装の正本は `src/backend/<backend>/` 配下に置く。
- `src/backend_*.mbt` / `src/backend_native.c` は build 互換のためのミラーとして維持する。
- ミラー整合性は `scripts/check_backend_mirrors.sh` で検証し、
  更新時は `scripts/sync_backend_mirrors.sh` を使う。

## Task Sync Layer

thread/atomic backend とは別に、task 同期 API を高レイヤで提供する。

- 実装: [src/task_sync.mbt](/Users/mz/ghq/github.com/mizchi/atomics/src/task_sync.mbt)
- `TaskSemaphore`: `moonbitlang/async/semaphore` のラッパ
- `TaskCond`: `moonbitlang/async/cond_var` のラッパ

狙い:

- user-facing な同期は `async` 流儀（cancellable / cooperative）に寄せる
- backend 差分（native/js/wasi）は低レイヤ `MultithreadPlatform` に閉じ込める
- 将来、task 層と thread 層の接続戦略を変更しても API を保ちやすくする

## Why This Shape

`wasi-threads` の ABI は `start_arg` ベースで thread を起動するため、closure capture ではなく
`entry_id + start_arg` で entry dispatch する設計に寄せる。

これにより:

- WASI: `start_arg` 1 引数 ABI に `entry_id/start_arg` payload を詰めて渡せる
- Node: `workerData` に `entry_id/start_arg` を渡せる
- C: `pthread_create` の `void* arg` へ同じ payload を渡せる

## Interface Mapping

| Contract | WASI Threads | WebAssembly Threads | Node worker_threads | Browser WebWorker | Native C |
|---|---|---|---|---|---|
| `spawn(spec)` | `wasi_thread_spawn(start_arg)` | N/A (host API 側) | `new Worker(..., { workerData })` | `new Worker(blob_url)` + `postMessage` | `pthread_create` |
| child entry | export `wasi_thread_start(tid, start_arg)` | thread で同じ shared memory を利用 | worker 側 bootstrap で dispatch | worker 側 bootstrap で dispatch | start routine で dispatch |
| `wait_i32(addr, expect, timeout_ns)` | host 実装依存 | `memory.atomic.wait32/64` | `Atomics.wait(typedArray, idx, value, timeout_ms)` | `Atomics.wait`(worker) / timeout polling(main) | futex or condvar/atomics で実装 |
| `notify_one/all(addr)` | host 実装依存 | `memory.atomic.notify` | `Atomics.notify` | `Atomics.notify` | futex_wake or condvar signal/broadcast |
| `MutexOps` | library 実装 | atomic wait/notify で構成 | atomic wait/notify で構成 | atomic wait/notify で構成 | pthread mutex or atomic wait/notify |

## Semantics Policy

- Atomic address は `SharedMemory` 上の `i32` word 単位で扱う (`AtomicI32Ref`)
- `atomic_i32` は `offset + 4 <= shared_memory.byte_length` を検証
- `wait` timeout は契約上 `ns` (`Int64?`)。`None` は無期限
- `thread_join` は `capabilities.supports_join` を先に検証
- `atomic_wait_i32` は caller context（main/worker）と timeout 対応可否を先に検証
- `spawn` failure は `ThreadError` に集約
- `threads_spawn_registered(...)` 系を user-facing の既定経路とし、直接 `entry_id` 指定は上級用途に残す

## Security Policy (JS Backends)

- `node_worker` / `web_worker` では、runtime での dispatch source 注入をサポートしない。
- `eval` / `new Function` で entry dispatch を動的登録する方式は採用しない。
- entry 拡張が必要な場合は、以下のいずれかで対応する:
  - compile-time に生成された static entry table
  - backend 側に事前登録された ID ベース dispatch

この方針は `scripts/check_no_dynamic_eval.sh` で継続的に検証する。

## Backend Feasibility Spikes

### Spike A: Node backend (`extern "js"`)

目的:

- `worker_threads` + `SharedArrayBuffer` で `spawn/join/wait/notify` が契約どおり動くか

確認項目:

- `supports_blocking_wait_on_main_thread = false` を維持
- `timeout_ns` -> `timeout_ms` 変換精度
- worker crash を `ThreadError::HostFailure` に変換

実装メモ（このリポジトリの現状）:

- `src/backend/node/main.mbt` で `multithread_platform_node_worker()` を提供
- `node:worker_threads` を使った `spawn/join/detach` を実装
- atomic memory は `SharedArrayBuffer + Int32Array + Atomics.*` で実装
- `wait_i32` は main thread 制約を避けるため有限 timeout のポーリング実装
- 非 js target 向けに `src/backend/node/stub.mbt` を配置

### Spike B: Native C backend (`extern "C"`)

目的:

- `pthread_*` + C atomics で契約実装可能か

確認項目:

- `spawn/join/detach` の lifecycle 一貫性
- `MutexOps` を `pthread_mutex_t` 直接実装するか、`AtomicOps+wait/notify` で統一するか
- error code の `ThreadError` への変換

実装メモ（このリポジトリの現状）:

- `src/backend/native/main.mbt` + `src/backend/native/backend.c` でスパイク実装済み
- `pthread_create/join/detach` による `ThreadOps` 実装
- `stdatomic.h` ベースの `load/store/add/cmpxchg` 実装
- `wait_i32` は `nanosleep` ポーリングによる最小実装（`not-equal/ok/timed-out`）
- `mutex` は shared atomic cell (`0: unlocked / 1: locked`) を CAS で操作

### Spike C: Browser WebWorker backend (`extern "js"`)

目的:

- browser の `Worker` と `Atomics` で契約 API が成立するか検証

確認項目:

- `supports_blocking_wait_on_main_thread = false` を維持
- `SharedArrayBuffer` 利用要件（`crossOriginIsolated`）未充足時の error 変換
- `detach` を handle 破棄として扱えるか

実装メモ（このリポジトリの現状）:

- `src/backend/web_worker/main.mbt` で `multithread_platform_web_worker()` を提供
- `Worker + Blob URL` で起動し `postMessage` で `entry_id/start_arg` を渡す
- Deno runtime では `new Worker(url, { type: "module" })` を使って起動
- atomic memory は `SharedArrayBuffer + Int32Array + Atomics.*` で実装
- `wait_i32(None)` は `Unsupported`、timeout 指定時は有限ポーリングで実装
- browser main thread でも `spawn` は実 Worker 起動を前提にする
  （`Worker` がない環境は `Unsupported`）
- browser main thread の待機は `thread_join_async` + `try_join` ポーリングを推奨
- 非 js target 向けに `src/backend/web_worker/stub.mbt` を配置
- `scripts/run_threading_bench_browser.sh`（`just bench-threading-browser`）で
  Playwright E2E ベンチを実行可能

### Spike D: WASI Threads backend

目的:

- `wasi_thread_spawn` / `wasi_thread_start` との整合を検証

確認項目:

- `entry_id/start_arg` dispatch が `wasi_thread_start` で実現できるか
- shared memory layout と 4-byte alignment 制約
- host 実装差分（runtime ごとの差）をどこで吸収するか

実装メモ（このリポジトリの現状）:

- `src/backend/wasi/main.mbt` で `multithread_platform_wasi_threads()` を公開
- `thread.spawn` は `entry_id/start_arg` を shared metadata に encode して
  `wasi::thread-spawn` に渡す実装
- `thread.detach` は shared join state を consumed に更新する実装
- `thread.join` は shared join state/result を `memory.atomic.wait32/notify` で待機する
  擬似 join 実装（host join API には依存しない）
- `wasi_thread_start_bind(tid, start_arg)` で worker 文脈を bind し、
  `current_thread_id` から `tid` を取得可能
  （runtime metadata page 上の atomic cell による best-effort 実装）
- worker 側は `wasi_thread_start_dispatch_i32(tid, start_arg, dispatch)` を使うと
  `bind + decode + complete` を一括実行でき、`join` publish 漏れを防げる
- 手動実装時は `wasi_thread_complete(start_arg, result)` を呼び、
  join waiter に結果を publish する
- `wasi_thread_start_decode_entry_id/start_arg` で worker 側 dispatch payload を復元
- `AtomicOps` は `extern "wasm"` の `i32.atomic.*` / `memory.atomic.*` で最小実装
- `MutexOps` は CAS + `memory.atomic.wait32/notify` で最小実装
- shared memory は allocator metadata 方式（lock/count/next_free/entries）で解決
  し、`memory_id` 再利用時に `byte_length` 一致を検証
- `tools/wasi_threads_probe.wat` + `scripts/run_wasi_threads_probe.sh` で
  wasmtime flags (`-S threads=y`, `-W threads=y`, `-W shared-memory=y`) の実行要件を検証可能
- `src/wasi_probe/main.mbt` + `scripts/run_wasi_backend_probe.sh` で
  MoonBit backend の `spawn` + `wait/notify` 経路を実行検証可能

## Benchmark Policy

- 実行入口:
  - `scripts/run_threading_bench.sh`（`just bench-threading`）
  - `scripts/run_threading_bench_browser.sh`（`just bench-threading-browser`）
- 比較対象 backend:
  - `native / node_worker / wasi_threads`（CLI ベンチ）
  - `web_worker`（Playwright 経由ブラウザ E2E ベンチ）
- シナリオは 4 種を共通採用:
  - `spawn_join_overhead`
  - `parallel_counter`
  - `mutex_contention`
  - `entry_dispatch_cost`
- 測定ルール:
  - warmup と measurement を分離
  - measurement は 3 回以上実行
  - `mean/median/p95/min/max` を保存
  - checksum を同時に保存して結果整合性を確認
- 結果保存先:
  - `benchmarks/results/YYYYMMDD-HHMMSS.json`（CLI）
  - `benchmarks/results/YYYYMMDD-HHMMSS-browser.json`（browser E2E）
- 差分比較: `scripts/compare_threading_bench_results.sh`

## Evaluation Axes

- Throughput/latency:
  - `summary.mean_ms`, `summary.median_ms`, `summary.p95_ms`
- Variability:
  - `summary.min_ms` と `summary.max_ms` の乖離
- Correctness:
  - `checksum_samples` の安定性
- Portability:
  - `environment.wasmtime_flags` と runtime version を結果に同梱して再現可能性を担保

## Capability Baseline

- Native:
  - `supports_join = true`
  - `supports_detach = true`
  - `supports_wait_timeout = true`
  - `supports_blocking_wait_on_main_thread = true`
- Node worker_threads:
  - `supports_join = true`
  - `supports_detach = true`
  - `supports_wait_timeout = true`
  - `supports_blocking_wait_on_main_thread = false`
- Browser WebWorker:
  - `supports_join = true`
  - `supports_detach = true`
  - `supports_wait_timeout = true`
  - `supports_blocking_wait_on_main_thread = false`
- WASI threads (current implementation):
  - `supports_join = true`（shared join metadata + wait/notify による擬似 join）
  - `supports_detach = true`
  - `supports_wait_timeout = true`
  - `supports_blocking_wait_on_main_thread = true`

## Next Contract Additions (if needed)

- `ThreadHandle` 導入（`ThreadId` だけで不足する場合）
- cancellation token
- condvar 相当 API（必要になった段階で）

## References

- WASI Threads proposal: https://github.com/WebAssembly/wasi-threads
- WASI threads ABI (`wasi_thread_spawn` / `wasi_thread_start`): https://github.com/WebAssembly/wasi-threads/blob/main/wasi-threads.abi.md
- WASI threads WIT (`wasi-thread-spawn`): https://github.com/WebAssembly/wasi-threads/blob/main/wasi-threads.wit.md
- WebAssembly Threads overview: https://github.com/WebAssembly/threads/blob/main/proposals/threads/Overview.md
- Node.js `worker_threads`: https://nodejs.org/api/worker_threads.html
- MDN `Atomics.wait`: https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Atomics/wait
