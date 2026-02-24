# wasm + WASI Threads 要件（wasmtime）

更新日: 2026-02-24

## TL;DR

`wasi threads` + `wasm atomics` を wasmtime で動かす最小条件:

1. ゲスト wasm が threads ABI を満たす
2. `-S threads=y` を有効化
3. `-W threads=y -W shared-memory=y` を有効化

このリポジトリでは `tools/wasi_threads_probe.wat` で最小プローブを実行できる。

## ゲスト wasm の必須形

- import:
  - `env::memory` (shared memory)
  - `wasi::thread-spawn`
- export:
  - `wasi_thread_start`

## wasmtime 実行フラグ

- WASI proposal: `threads=y`
- Wasm proposal: `threads=y shared-memory=y`

このリポジトリのスクリプト環境変数:

- `ATOMICS_WASMTIME_WASI_FLAGS='threads=y'`
- `ATOMICS_WASMTIME_WASM_FLAGS='threads=y shared-memory=y'`

## 実行手順

```bash
just experimental-wasi-threads-probe
```

同等の直接実行:

```bash
./scripts/run_wasi_threads_probe.sh
```

## 代表的な失敗パターン

- `-S threads=y` なし:
  - `unknown import: env::memory has not been defined`
- `-W shared-memory=y` なし:
  - `shared memory support is disabled for this engine`
- `-W threads=n` で shared memory モジュールを読む:
  - `threads must be enabled for shared memories`

## メモ

- `src/threading_backend_wasi.mbt` は `thread.spawn` を `wasi::thread-spawn`
  import で呼ぶ最小実装まで導入済み（`join` は unsupported、`detach` は no-op）。
- `AtomicOps` / `MutexOps` は未実装のため、次段で wasm atomic 命令を統合する。
