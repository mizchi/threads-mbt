# Threading Benchmark Report (2026-02-25)

対象結果: `benchmarks/results/20260225-125943.json`

## 実行条件

```bash
ATOMICS_BENCH_THREADS=8 \
ATOMICS_BENCH_WARMUP=1 \
ATOMICS_BENCH_RUNS=3 \
ATOMICS_BENCH_LOOPS=2048 \
just bench-threading
```

- inner iterations: `16`
- wasmtime flags:
  - `-S threads=y`
  - `-W threads=y -W shared-memory=y`

## 主要結果（median / p95, ms）

| backend | scenario | median | p95 |
|---|---|---:|---:|
| native | spawn_join_overhead | 2 | 2 |
| native | parallel_counter | 2 | 2 |
| native | mutex_contention | 29 | 31 |
| native | entry_dispatch_cost | 2 | 2 |
| node_worker | spawn_join_overhead | 347 | 357 |
| node_worker | parallel_counter | 326 | 336 |
| node_worker | mutex_contention | 323 | 337 |
| node_worker | entry_dispatch_cost | 304 | 326 |
| wasi_threads | spawn_join_overhead | 36 | 36 |
| wasi_threads | parallel_counter | 37 | 37 |
| wasi_threads | mutex_contention | 53 | 58 |
| wasi_threads | entry_dispatch_cost | 36 | 37 |

## 所感

- `native` が最速、`node_worker` が最遅、`wasi_threads` は中間。
- `mutex_contention` は全 backend で他シナリオより遅く、競合コストが明確に出る。
- checksum は全 backend/全 scenario で安定しており、測定中の計算整合性は保たれている。

## 次アクション

1. `node_worker` の worker 起動コストを下げる（worker pool 化の検討）。
2. `wasi_threads` の `mutex_contention` 改善（lock wait 戦略の調整）。
3. ブラウザ WebWorker の Playwright E2E ベンチを継続改善する
   （`just bench-threading-browser`、main-thread inline fallback の削減）。
