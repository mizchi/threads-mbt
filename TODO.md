# TODO

このリポジトリのマルチスレッド層について、未実装項目を埋めつつ、最終的に実処理を並列実行してベンチマークを取るためのタスクリスト。

## ゴール

- `native / node / wasi` で同一ワークロードを実行し、比較可能なベンチ結果を取得する。
- 最低限の再現手順を `just` + `scripts` に固定する。

## Definition of Done

- `just release-check-all` が通る
- `moon check --deny-warn --target wasm` が通る
- `just experimental-wasi-threads-probe` が通る
- `just experimental-wasi-backend-probe` が通る
- スレッドベンチを実行し、結果をファイルに保存できる

## Phase 0: テスト整備（先に壊れない状態を作る）

- [x] `src/threading_backend_wasi_test.mbt` を現状実装に合わせて更新する
- [x] `threading_backend_wasi_test.mbt` の target を `wasm` 実行可能な構成へ見直す
- [ ] `spawn(entry_id=1/2)` と `wasi_thread_start_decode_*` の往復テストを追加する
- [ ] `current_thread_id` の現仕様（best-effort）をテストで明文化する

注記:

- `moon test --target wasm` では `wasi::thread-spawn` import を注入できず、
  `threading_backend_wasi.mbt` 直接テストは実行不能。
- 現状は `just test-wasi`（`scripts/run_wasi_tests.sh`）を WASI 統合テスト入口とする。

## Phase 1: WASI backend の未実装解消

- [ ] `current_thread_id` を shared cell 依存から改善し、TLS 相当の設計案を決める
- [ ] `thread.join` の扱いを確定する
- [ ] `thread.join` を実装する場合の ABI/host 前提をドキュメント化する
- [ ] fixed slot (64KiB) 前提の shared memory 管理を allocator/metadata 方式へ置換する
- [ ] `encode_wasi_spawn_spec` のメタ領域あふれ時挙動をストレステストで確認する

## Phase 2: ベンチマーク基盤の実装

- [ ] `src/threading_bench/` パッケージを作成する
- [ ] ベンチシナリオを 3 種以上実装する
- [ ] ベンチ結果を JSON 出力するフォーマットを定義する
- [ ] 実行環境情報（target, runtime, CPU, thread count）を結果に埋め込む
- [ ] 実行スクリプト `scripts/run_threading_bench.sh` を追加する
- [ ] `just` タスクを追加する

## ベンチシナリオ案

- [ ] `spawn_join_overhead`: N 回 spawn/join の総時間
- [ ] `parallel_counter`: 複数 worker で shared counter を加算
- [ ] `mutex_contention`: mutex 保護区間を高競合で回す
- [ ] `entry_dispatch_cost`: `entry_id` ごとの dispatch コスト比較

## 対象 backend

- [ ] native (`--target native`)
- [ ] node worker (`--target js` + Node runtime)
- [ ] wasi threads (`--target wasm` + wasmtime flags)
- [ ] web worker は別タスクでブラウザ E2E ベンチとして分離検討

## ベンチ実行・保存ルール

- [ ] 1 ケースあたり warmup + measurement を分離する
- [ ] 3 回以上実行し、平均/中央値/p95 を保存する
- [ ] 保存先を `benchmarks/results/YYYYMMDD-HHMMSS.json` に統一する
- [ ] 直近結果との差分比較スクリプトを追加する

## ドキュメント同期

- [ ] `docs/multithread_api_design.md` にベンチ方針と評価軸を追記する
- [ ] `docs/wasm_threads_requirements.md` に wasm ベンチ実行条件を追記する
- [ ] README に最短実行手順を追記する

## 最初の実行マイルストーン

- [ ] native で `parallel_counter` を実行して最初の JSON を保存する
- [ ] node で同ケースを実行して比較を出す
- [ ] wasi で同ケースを実行して比較を出す
- [ ] 初回比較レポート（所感 + 次アクション）を docs に残す
