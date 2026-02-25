# Examples

このディレクトリは、`mizchi/lib` のマルチスレッド API をユーザー視点で試すための入口です。  
実際の実行コードは `src/examples/*` 配下にあります。

## 1. Node 最小例 (`spawn -> join`)

- package: `src/examples/node_basic`
- コマンド:

```bash
moon run src/examples/node_basic --target js
```

`spawn_spec(1, 41)` を投げて `thread_join` で `42` を回収します。

## 2. 共有メモリカウンタ例 (`shared_memory + atomic + join`)

- package: `src/examples/shared_counter`
- Node:

```bash
moon run src/examples/shared_counter --target js
```

- Native:

```bash
moon run src/examples/shared_counter --target native
```

`entry_id=10` を使い、`memory_id << 20 | loops` で `start_arg` を詰めて
複数 worker から同一カウンタを加算します。

## 3. Browser main thread 向け async join 例

- package: `src/examples/web_async`
- コマンド（Node 上では Unsupported を表示する想定）:

```bash
moon run src/examples/web_async --target js
```

browser main thread で使う前提の `thread_join_async` パターンです。

## 4. WASI worker entry (`wasi_thread_start_dispatch_i32`) 例

- package: `src/examples/wasi_dispatch`
- build:

```bash
moon -q build src/examples/wasi_dispatch --target wasm
```

- run (`wasi_example_spawn_join` を呼ぶ):

```bash
./scripts/wasmtime_run.sh \
  --invoke wasi_example_spawn_join \
  _build/wasm/debug/build/examples/wasi_dispatch/wasi_dispatch.wasm
```

この例は `pub fn wasi_thread_start(tid, start_arg)` を実装し、  
`wasi_thread_start_dispatch_i32` で decode/dispatch/complete をまとめて処理します。
