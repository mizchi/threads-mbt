# atomics

MoonBit のマルチスレッド抽象レイヤ実験リポジトリです。

`native / node worker_threads / wasi threads` を同一コントラクトで扱い、
共通ワークロードでベンチ比較できる状態を目標にしています。

## 主要ドキュメント

- API 契約と設計: `docs/multithread_api_design.md`
- WASI threads 実行要件: `docs/wasm_threads_requirements.md`
- 進行タスク: `TODO.md`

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
