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

MoonBit 側 backend の最小動作確認（`spawn` + `wait/notify` 経路）:

```bash
just experimental-wasi-backend-probe
```

同等の直接実行:

```bash
./scripts/run_wasi_threads_probe.sh
./scripts/run_wasi_backend_probe.sh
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
  import で呼び、`entry_id/start_arg` は shared metadata 経由で連携する
  （`join` は unsupported、`detach` は no-op）。
- `wasi_thread_start_bind` + `wasi_thread_start_decode_entry_id/start_arg` で
  `wasi_thread_start` から worker dispatch を復元できる。
- `current_thread_id` は `wasi_thread_start_bind` で更新される shared cell を読む
  best-effort 実装（厳密 TLS ではない）。
- `AtomicOps` / `MutexOps` も `extern "wasm"` の atomic 命令で最小実装済み。
- `SharedMemory(memory_id, byte_length)` は `memory_id` ごとの固定 slot（64KiB）へ
  写像する暫定方式。将来的には allocator/metadata の導入で置き換える。
- `experimental-wasi-backend-probe` は `wasi::thread-spawn` + `wasi_thread_start` 連携で
  `spawn` と `wait/notify` 経路まで検証する。
- `src/wasi_probe/moon.pkg` では threads ABI に合わせて `wasi_thread_start` export、
  `env::memory` shared import（`memory-limits: 65..512`）を明示している。
