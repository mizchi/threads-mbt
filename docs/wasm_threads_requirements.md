# wasm + WASI Threads 要件（wasmtime）

更新日: 2026-02-25

## TL;DR

`wasi threads` + `wasm atomics` を wasmtime で動かす最小条件:

1. ゲスト wasm が threads ABI を満たす
2. `-S threads=y` を有効化
3. `-W threads=y -W shared-memory=y` を有効化

## ゲスト wasm の必須形

- import:
  - `env::memory` (shared memory)
  - `wasi::thread-spawn`
- export:
  - `wasi_thread_start`

## wasmtime 実行フラグ

- WASI proposal: `threads=y`
- Wasm proposal: `threads=y shared-memory=y`

このリポジトリの既定値:

- `ATOMICS_WASMTIME_WASI_FLAGS='threads=y'`
- `ATOMICS_WASMTIME_WASM_FLAGS='threads=y shared-memory=y'`

実行ラッパー: `scripts/wasmtime_run.sh`

## 実行手順

### 最小プローブ

```bash
just experimental-wasi-threads-probe
just experimental-wasi-backend-probe
```

### WASI backend 統合テスト

```bash
just test-wasi
```

### スレッドベンチ

```bash
just bench-threading
```

WASI ベンチ関数を直接叩く場合:

```bash
moon -q build src/threading_bench_wasm --target wasm
./scripts/wasmtime_run.sh \
  --invoke wasi_bench_run_scenario \
  _build/wasm/debug/build/threading_bench_wasm/threading_bench_wasm.wasm \
  2 8 0 1 2048
```

引数: `scenario_id threads warmup iterations loops_per_thread`

- `scenario_id=0`: spawn/join overhead
- `scenario_id=1`: entry dispatch cost
- `scenario_id=2`: parallel counter
- `scenario_id=3`: mutex contention

## backend 実装メモ（現状）

- `thread.spawn`: `wasi::thread-spawn` 経由
- `thread.join`: 擬似 join 実装（shared metadata 上の state/result を wait/notify）
- `thread.detach`: shared join state を consumed に更新
- `current_thread_id`: best-effort（runtime meta page 上の atomic cell）
- worker 側の `wasi_thread_start` では
  `@lib.wasi_thread_start_dispatch_i32(tid, start_arg, dispatch)` の利用を推奨
  （内部で `bind + decode + complete` を実行し、`thread.join` の publish を漏らさない）
- 独自に dispatch する場合は、終了時に
  `@lib.wasi_thread_complete(start_arg, result)` を必ず呼ぶ必要がある

shared memory layout（WASI backend）:

- page 60: runtime metadata（`current_thread_id` best-effort cell）
- page 61: join metadata（state/result テーブル）
- page 62: allocator metadata（lock/count/next_free/entries）
- page 63: spawn metadata（counter + payload slots）
- page 64+: allocator data pages

`SharedMemory(memory_id, byte_length)` は allocator metadata 方式で解決され、
`memory_id` の再利用時は `byte_length` 一致を要求する。

## 代表的な失敗パターン

- `-S threads=y` なし:
  - `unknown import: env::memory has not been defined`
- `-W shared-memory=y` なし:
  - `shared memory support is disabled for this engine`
- `-W threads=n` で shared memory モジュールを読む:
  - `threads must be enabled for shared memories`
