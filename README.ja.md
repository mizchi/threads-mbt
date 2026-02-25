# atomics

English version: [README.md](README.md)

MoonBit のマルチスレッド抽象レイヤ実験リポジトリです。

`native / node worker_threads / browser web worker / wasi threads` を同一コントラクトで扱い、
共通ワークロードでベンチ比較できる状態を目標にしています。

## 現在できていること

- 契約レイヤ:
  - `ThreadOps / AtomicOps / MutexOps / PlatformCapabilities` を定義
  - backend ごとの差分を capability で吸収
- backend 実装:
  - `native` (`pthread` + C atomics + mutex)
  - `node_worker` (`node:worker_threads` + `SharedArrayBuffer` + `Atomics`)
  - `web_worker` (`Worker` + `SharedArrayBuffer` + `Atomics`)
  - `wasi_threads` (`wasi::thread-spawn` + shared metadata による擬似 join)
- ソース配置:
  - backend 実装本体は `src/backend/<backend>/` 配下に集約
  - `src/backend_*.mbt` は同一 API を提供する通常ファイルとして維持
- user-facing join API:
  - ポータブル非同期 `threads_join(...)` / `threads_spawn_join(...)`
  - 同期限定 `threads_join_blocking(...)` / `threads_spawn_join_blocking(...)`
- user-facing setup API:
  - `threads_auto()` / `threads_for_backend(...)` / `threads_spawn(...)`
  - `threads_spawn_registered(...)`
  - `registered_entry_*()` / `registered_entry_to_id(...)`
- 上級者向け補助 API（backend 実装・テスト用途）:
  - `multithread_platform_auto()`
  - `thread_join(...)` / `thread_join_async(...)`
  - `thread_join_portable(...)` / `thread_spawn_join_portable(...)`
- ベンチ:
  - `spawn_join_overhead / parallel_counter / mutex_contention / entry_dispatch_cost`
  - `just bench-threading` (native/node/wasi)
  - `just bench-threading-browser` (Playwright 経由 browser web worker)

## backend 実装状況

| backend | spawn/join/detach | atomics/mutex | 主な join 実装 | 備考 |
|---|---|---|---|---|
| `native` | ✅ | ✅ | `pthread_join` | `wait_i32` は `nanosleep` ポーリング |
| `node_worker` | ✅ | ✅ | worker 完了待ち | main thread の blocking wait は禁止 |
| `web_worker` | ✅ | ✅ | `try_join` + 完了判定 | browser main は `threads_join` 推奨 |
| `wasi_threads` | ✅ | ✅ | shared metadata 擬似 join | host join API 非依存 |

## 現在の制約

- MoonBit 側の制約:
  - MoonBit 本体の thread runtime を使わず、FFI backend で抽象している
  - spawn payload は `entry_id + start_arg` 方式（WASI ABI 寄せ）
- JS backend (`node_worker` / `web_worker`) の制約:
  - `atomic.wait_i32(..., timeout_ns=None)` は未対応（`Unsupported`）
  - `supports_blocking_wait_on_main_thread = false`
  - `atomic_wait_i32(..., caller_context=CallerMainThread)` は契約レイヤで拒否される
  - 動的な dispatch source 注入は非対応（`eval` / `new Function` ベースの
    runtime entry 登録を意図的に禁止）
- browser web worker の制約:
  - `Worker` / `SharedArrayBuffer` / `Atomics` が必須
  - 実行環境が要件を満たさない場合は `Unsupported` を返す
  - main thread inline fallback は廃止済み（実 worker 起動を前提）
  - browser main での join は `threads_join` を使う前提
- WASI backend の制約:
  - `thread.join` は擬似 join（shared metadata 上の state/result 待機）
  - `current_thread_id` は best-effort 実装
  - 単体 `moon test --target wasm` では import 注入制約があり、
    実検証は `just test-wasi` を入口にする

## 主要ドキュメント

- API 契約と設計: `docs/multithread_api_design.md`
- 公開 API レビュー方針: `docs/public_api_surface_review.md`
- WASI threads 実行要件: `docs/wasm_threads_requirements.md`
- ベンチ結果サマリ: `docs/threading_benchmark_report_20260225.md`
- 進行タスク: `TODO.md`

## 推奨 Public API

アプリケーションコードでは、まず以下のサブセット利用を推奨します。

- `threads_auto()`
- `threads_spawn(...)`
- `threads_spawn_registered(...)`
- `threads_join(...)`
- `threads_spawn_join(...)`
- `threads_spawn_join_registered(...)`
- `threads_join_blocking(...)` / `threads_spawn_join_blocking(...)`（wasm export など同期限定文脈向け）
- `threads_spawn_join_registered_blocking(...)`
- `registered_entry_increment()` / `registered_entry_shared_counter_add()`
- `shared_start_arg_encode(...)`（`entry_id=10/11` 系の packed 引数用）

低レイヤ契約 API（`multithread_platform*`, `thread_ops`, `atomic_wait_i32` など）は、
backend 実装・テスト用途として引き続き公開しています。

## クイックコマンド

```bash
just                         # check + test
just release-check-all       # fmt + info + js/native check + test
just test-wasi               # wasi integration tests
just experimental-wasi-threads-probe
just experimental-wasi-backend-probe
```

## ベンチマーク最短手順

```bash
just bench-threading
just bench-threading-browser
```

## Examples

- 例の一覧: `examples/README.md`
- 実行可能パッケージ:
  - `src/examples/node_basic`
  - `src/examples/shared_counter`
  - `src/examples/web_async`
  - `src/examples/wasi_dispatch`
  - `src/examples/unified`

結果は `benchmarks/results/` に保存されます。

- `just bench-threading`: `YYYYMMDD-HHMMSS.json`
- `just bench-threading-browser`: `YYYYMMDD-HHMMSS-browser.json`

主な環境変数:

- `ATOMICS_BENCH_THREADS` (default: `8`)
- `ATOMICS_BENCH_WARMUP` (default: `2`)
- `ATOMICS_BENCH_RUNS` (default: `5`, `>=3`)
- `ATOMICS_BENCH_LOOPS` (default: `2048`)
- `ATOMICS_BENCH_INNER_ITERATIONS` (default: `16`)
- `ATOMICS_BENCH_BROWSER_HEADLESS` (default: `true`)
- `ATOMICS_BENCH_BROWSER_TIMEOUT_MS` (default: `120000`)

例:

```bash
ATOMICS_BENCH_THREADS=4 ATOMICS_BENCH_WARMUP=1 ATOMICS_BENCH_RUNS=3 ATOMICS_BENCH_LOOPS=64 just bench-threading
```

直近 2 件の結果比較:

```bash
just bench-threading-compare
```

ブラウザベンチ (`just bench-threading-browser`) は Playwright Chromium を使い、
`Cross-Origin-Opener-Policy` / `Cross-Origin-Embedder-Policy` を付与した
ローカルサーバで実行します。

## WASI 実行フラグ

`scripts/wasmtime_run.sh` は既定で以下を有効化します。

- `ATOMICS_WASMTIME_WASI_FLAGS='threads=y'`
- `ATOMICS_WASMTIME_WASM_FLAGS='threads=y shared-memory=y'`

必要に応じて環境変数で上書きできます。
