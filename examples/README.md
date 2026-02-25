# Examples

このディレクトリは、`mizchi/threads` のマルチスレッド API をユーザー視点で試すための入口です。  
実際の実行コードは `src/examples/*` 配下にあります。

## 1. 最小例 (`spawn -> join`, auto backend)

- package: `src/examples/node_basic`
- コマンド:

```bash
moon run src/examples/node_basic --target js
moon run src/examples/node_basic --target native
```

`threads_auto()` + `threads_spawn_join_registered(...)` で
`spawn/join` を backend 非依存で実行します。

## 2. 共有メモリカウンタ例 (`shared_memory + atomic + portable join`)

- package: `src/examples/shared_counter`
```bash
moon run src/examples/shared_counter --target js
moon run src/examples/shared_counter --target native
```

`registered_entry_shared_counter_add()` を使い、
`shared_start_arg_encode(memory_id, loops)` で `start_arg` を詰めて
複数 worker から同一カウンタを加算します。

## 3. async spawn/join 例 (`threads_spawn_join`)

- package: `src/examples/web_async`
- コマンド:

```bash
moon run src/examples/web_async --target js
moon run src/examples/web_async --target native
```

`run_async_main` 上で `threads_spawn_join_registered(...)` を使う、共通 async パターンです。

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
`wasi_example_spawn_join` は
`threads_auto()` + `threads_spawn_join_registered_blocking(...)` を使います。

## 5. 共通 main ロジックで backend を切り替える例 (`unified`)

- package: `src/examples/unified`
- 共通ロジック:
  - `@threads.threads_auto()`
  - `@threads.threads_spawn_join_registered(...)`
  - `main.mbt` は `js/native` 共有。`wasm` は `main_wasm.mbt` + `wasi_entry.mbt` で ABI を提供

- JS runtime（Node なら node_worker / Browser・Deno なら web_worker）:

```bash
moon run src/examples/unified --target js
```

- Native backend:

```bash
moon run src/examples/unified --target native
```

- WASI backend:

```bash
moon -q build src/examples/unified --target wasm
./scripts/wasmtime_run.sh \
  --invoke wasi_unified_spawn_join \
  _build/wasm/debug/build/examples/unified/unified.wasm
```
