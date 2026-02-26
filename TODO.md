# TODO

このリポジトリのマルチスレッド層について、未実装項目を埋めつつ、最終的に実処理を並列実行してベンチマークを取るためのタスクリスト。

## ゴール

- `native / node / wasi` で同一ワークロードを実行し、比較可能なベンチ結果を取得する。
- 最低限の再現手順を `just` + `scripts` に固定する。

## Definition of Done

- [x] `just release-check-all` が通る
- [x] `moon check --deny-warn --target wasm` が通る
- [x] `just experimental-wasi-threads-probe` が通る
- [x] `just experimental-wasi-backend-probe` が通る
- [x] スレッドベンチを実行し、結果をファイルに保存できる

## Phase 0: テスト整備（先に壊れない状態を作る）

- [x] `src/backend/wasi/test.mbt` を現状実装に合わせて更新する
- [x] `backend/wasi/test.mbt` の target を `wasm` 実行可能な構成へ見直す
- [x] `spawn(entry_id=1/2)` と `wasi_thread_start_decode_*` の往復テストを追加する
- [x] `current_thread_id` の現仕様（best-effort）をテストで明文化する

注記:

- `moon test --target wasm` では `wasi::thread-spawn` import を注入できず、
  `backend/wasi/main.mbt` 直接テストは実行不能。
- 現状は `just test-wasi`（`scripts/run_wasi_tests.sh`）を WASI 統合テスト入口とする。

## Phase 1: WASI backend の未実装解消

- [x] `current_thread_id` を shared cell 依存から改善し、TLS 相当の設計案を決める
- [x] `thread.join` の扱いを確定する
- [x] `thread.join` を実装する場合の ABI/host 前提をドキュメント化する
- [x] fixed slot (64KiB) 前提の shared memory 管理を allocator/metadata 方式へ置換する
- [x] `encode_wasi_spawn_spec` のメタ領域あふれ時挙動をストレステストで確認する

## Phase 2: ベンチマーク基盤の実装

- [x] `src/bench/` パッケージを作成する
- [x] WASI 実行系を `src/bench_wasm/` として分離する
- [x] ベンチシナリオを 3 種以上実装する
- [x] ベンチ結果を JSON 出力するフォーマットを定義する
- [x] 実行環境情報（target, runtime, CPU, thread count）を結果に埋め込む
- [x] 実行スクリプト `scripts/run_threading_bench.sh` を追加する
- [x] `just` タスクを追加する

## ベンチシナリオ案

- [x] `spawn_join_overhead`: N 回 spawn/join の総時間
- [x] `parallel_counter`: 複数 worker で shared counter を加算
- [x] `mutex_contention`: mutex 保護区間を高競合で回す
- [x] `entry_dispatch_cost`: `entry_id` ごとの dispatch コスト比較

## 対象 backend

- [x] native (`--target native`)
- [x] node worker (`--target js` + Node runtime)
- [x] wasi threads (`--target wasm` + wasmtime flags)
- [x] web worker のブラウザ E2E ベンチ（Playwright）を追加

## ベンチ実行・保存ルール

- [x] 1 ケースあたり warmup + measurement を分離する
- [x] 3 回以上実行し、平均/中央値/p95 を保存する
- [x] 保存先を `benchmarks/results/YYYYMMDD-HHMMSS.json` に統一する
- [x] 直近結果との差分比較スクリプトを追加する

## ドキュメント同期

- [x] `docs/multithread_api_design.md` にベンチ方針と評価軸を追記する
- [x] `docs/wasm_threads_requirements.md` に wasm ベンチ実行条件を追記する
- [x] README に最短実行手順を追記する

## 最初の実行マイルストーン

- [x] native で `parallel_counter` を実行して最初の JSON を保存する
- [x] node で同ケースを実行して比較を出す
- [x] wasi で同ケースを実行して比較を出す
- [x] 初回比較レポート（所感 + 次アクション）を docs に残す

## Security / Next Design

- [x] `eval` / `new Function` ベースの runtime dispatch 注入を採用しない方針を明文化する
- [x] 動的 dispatch 注入の混入を検出するガード (`scripts/check_no_dynamic_eval.sh`) を追加する
- [x] runtime source 注入なしで entry を拡張できる static registry 方式を設計する
- [x] static registry 方式を `native / node / web_worker / wasi` で共通 API に反映する

## Maintenance

- [x] ~~backend 正本 (`src/backend/<backend>/`) と build 互換ミラーの同期チェックを追加する~~ (ミラーシステム廃止済み)
- [x] ~~ミラー同期スクリプトを追加し、`just` から実行できるようにする~~ (ミラーシステム廃止済み)
