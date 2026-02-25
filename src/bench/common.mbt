///|
fn expect(condition : Bool) -> Unit {
  if condition {
    ()
  } else {
    abort("threading benchmark expectation failed")
  }
}

///|
pub struct BenchScenarioResult {
  scenario : String
  warmup : Int
  iterations : Int
  elapsed_ms : UInt64
  checksum : Int
} derive(ToJson)

///|
pub struct BenchConfig {
  threads : Int
  warmup : Int
  iterations : Int
  loops_per_thread : Int
} derive(ToJson)

///|
pub struct ThreadingBenchRunReport {
  backend : String
  threads : Int
  warmup : Int
  iterations : Int
  loops_per_thread : Int
  timestamp_ms : UInt64
  scenarios : Array[BenchScenarioResult]
} derive(ToJson)

///|
pub fn print_report(report : ThreadingBenchRunReport) -> Unit {
  println(ToJson::to_json(report).stringify())
}

///|
fn packed_iterations_limit() -> Int {
  1_048_575
}

///|
fn parse_named_int(arg : String, key : String, fallback : Int) -> Int {
  match arg.strip_prefix(key) {
    Some(suffix) => @strconv.parse_int(suffix) catch { _ => fallback }
    None => fallback
  }
}

///|
pub fn bench_config_from_args(
  args : Array[String],
  default_threads? : Int = 8,
  default_warmup? : Int = 2,
  default_iterations? : Int = 10,
  default_loops_per_thread? : Int = 2_048,
) -> BenchConfig {
  let config = loop
    (
      0, default_threads, default_warmup, default_iterations, default_loops_per_thread,
    ) {
    (i, threads, warmup, iterations, loops_per_thread) =>
      if i >= args.length() {
        break { threads, warmup, iterations, loops_per_thread }
      } else {
        let arg = args[i]
        continue (
            i + 1,
            parse_named_int(arg, "threads=", threads),
            parse_named_int(arg, "warmup=", warmup),
            parse_named_int(arg, "iterations=", iterations),
            parse_named_int(arg, "loops=", loops_per_thread),
          )
      }
  }
  {
    threads: if config.threads > 0 {
      config.threads
    } else {
      default_threads
    },
    warmup: if config.warmup >= 0 {
      config.warmup
    } else {
      default_warmup
    },
    iterations: if config.iterations > 0 {
      config.iterations
    } else {
      default_iterations
    },
    loops_per_thread: if config.loops_per_thread > 0 {
      config.loops_per_thread
    } else {
      default_loops_per_thread
    },
  }
}

///|
fn packed_bench_start_arg(memory_id : Int, iterations : Int) -> Int {
  memory_id * 1_048_576 + iterations
}

///|
fn dispatch_expected(entry_id : Int, start_arg : Int) -> Int {
  match entry_id {
    0 => start_arg
    1 => start_arg + 1
    2 => start_arg * 2
    _ => start_arg
  }
}

///|
fn spawn_join_once(
  platform : @threads.MultithreadPlatform,
  threads : Int,
) -> Int {
  let thread_ids = Array::new(capacity=threads)
  for i in 0..<threads {
    let tid = (platform.thread.spawn)(@threads.spawn_spec(1, i)).unwrap()
    thread_ids.push(tid)
  }
  let expected = threads * (threads + 1) / 2
  let total = loop (0, 0) {
    (i, sum) =>
      if i >= thread_ids.length() {
        break sum
      } else {
        continue (
            i + 1,
            sum + @threads.thread_join(platform, thread_ids[i]).unwrap(),
          )
      }
  }
  expect(total == expected)
  total
}

///|
async fn spawn_join_once_async(
  platform : @threads.MultithreadPlatform,
  threads : Int,
) -> Int {
  let thread_ids = Array::new(capacity=threads)
  for i in 0..<threads {
    let tid = (platform.thread.spawn)(@threads.spawn_spec(1, i)).unwrap()
    thread_ids.push(tid)
  }
  let expected = threads * (threads + 1) / 2
  let total = loop (0, 0) {
    (i, sum) =>
      if i >= thread_ids.length() {
        break sum
      } else {
        continue (
            i + 1,
            sum + @threads.thread_join_async(platform, thread_ids[i]).unwrap(),
          )
      }
  }
  expect(total == expected)
  total
}

///|
fn entry_dispatch_once(
  platform : @threads.MultithreadPlatform,
  threads : Int,
) -> Int {
  let thread_ids = Array::new(capacity=threads)
  let expected = loop (0, 0) {
    (i, sum) =>
      if i >= threads {
        break sum
      } else {
        let entry_id = i % 3
        let start_arg = i * 3 + 1
        let tid = (platform.thread.spawn)(
          @threads.spawn_spec(entry_id, start_arg),
        ).unwrap()
        thread_ids.push(tid)
        continue (i + 1, sum + dispatch_expected(entry_id, start_arg))
      }
  }
  let total = loop (0, 0) {
    (i, sum) =>
      if i >= thread_ids.length() {
        break sum
      } else {
        continue (
            i + 1,
            sum + @threads.thread_join(platform, thread_ids[i]).unwrap(),
          )
      }
  }
  expect(total == expected)
  total
}

///|
async fn entry_dispatch_once_async(
  platform : @threads.MultithreadPlatform,
  threads : Int,
) -> Int {
  let thread_ids = Array::new(capacity=threads)
  let expected = loop (0, 0) {
    (i, sum) =>
      if i >= threads {
        break sum
      } else {
        let entry_id = i % 3
        let start_arg = i * 3 + 1
        let tid = (platform.thread.spawn)(
          @threads.spawn_spec(entry_id, start_arg),
        ).unwrap()
        thread_ids.push(tid)
        continue (i + 1, sum + dispatch_expected(entry_id, start_arg))
      }
  }
  let total = loop (0, 0) {
    (i, sum) =>
      if i >= thread_ids.length() {
        break sum
      } else {
        continue (
            i + 1,
            sum + @threads.thread_join_async(platform, thread_ids[i]).unwrap(),
          )
      }
  }
  expect(total == expected)
  total
}

///|
fn parallel_counter_once(
  platform : @threads.MultithreadPlatform,
  threads : Int,
  loops_per_thread : Int,
) -> Int {
  let memory_id = 201
  let memory = @threads.shared_memory(memory_id, 64).unwrap()
  let counter_addr = @threads.atomic_i32(memory, 0).unwrap()
  (platform.atomics.store_i32)(counter_addr, 0).unwrap()

  let thread_ids = Array::new(capacity=threads)
  let encoded = packed_bench_start_arg(memory_id, loops_per_thread)
  for _ in 0..<threads {
    let tid = (platform.thread.spawn)(@threads.spawn_spec(10, encoded)).unwrap()
    thread_ids.push(tid)
  }

  let join_total = loop (0, 0) {
    (i, sum) =>
      if i >= thread_ids.length() {
        break sum
      } else {
        continue (
            i + 1,
            sum + @threads.thread_join(platform, thread_ids[i]).unwrap(),
          )
      }
  }

  let expected = threads * loops_per_thread
  let actual = (platform.atomics.load_i32)(counter_addr).unwrap()
  expect(actual == expected)
  expect(join_total == expected)
  actual + join_total
}

///|
async fn parallel_counter_once_async(
  platform : @threads.MultithreadPlatform,
  threads : Int,
  loops_per_thread : Int,
) -> Int {
  let memory_id = 201
  let memory = @threads.shared_memory(memory_id, 64).unwrap()
  let counter_addr = @threads.atomic_i32(memory, 0).unwrap()
  (platform.atomics.store_i32)(counter_addr, 0).unwrap()

  let thread_ids = Array::new(capacity=threads)
  let encoded = packed_bench_start_arg(memory_id, loops_per_thread)
  for _ in 0..<threads {
    let tid = (platform.thread.spawn)(@threads.spawn_spec(10, encoded)).unwrap()
    thread_ids.push(tid)
  }

  let join_total = loop (0, 0) {
    (i, sum) =>
      if i >= thread_ids.length() {
        break sum
      } else {
        continue (
            i + 1,
            sum + @threads.thread_join_async(platform, thread_ids[i]).unwrap(),
          )
      }
  }

  let expected = threads * loops_per_thread
  let actual = (platform.atomics.load_i32)(counter_addr).unwrap()
  expect(actual == expected)
  expect(join_total == expected)
  actual + join_total
}

///|
fn mutex_contention_once(
  platform : @threads.MultithreadPlatform,
  threads : Int,
  loops_per_thread : Int,
) -> Int {
  let memory_id = 202
  let memory = @threads.shared_memory(memory_id, 64).unwrap()
  let counter_addr = @threads.atomic_i32(memory, 0).unwrap()
  let mutex_addr = @threads.atomic_i32(memory, 4).unwrap()

  (platform.atomics.store_i32)(counter_addr, 0).unwrap()
  (platform.atomics.store_i32)(mutex_addr, 0).unwrap()

  let thread_ids = Array::new(capacity=threads)
  let encoded = packed_bench_start_arg(memory_id, loops_per_thread)
  for _ in 0..<threads {
    let tid = (platform.thread.spawn)(@threads.spawn_spec(11, encoded)).unwrap()
    thread_ids.push(tid)
  }

  let join_total = loop (0, 0) {
    (i, sum) =>
      if i >= thread_ids.length() {
        break sum
      } else {
        continue (
            i + 1,
            sum + @threads.thread_join(platform, thread_ids[i]).unwrap(),
          )
      }
  }

  let expected = threads * loops_per_thread
  let actual = (platform.atomics.load_i32)(counter_addr).unwrap()
  expect(actual == expected)
  expect(join_total == expected)
  actual + join_total
}

///|
async fn mutex_contention_once_async(
  platform : @threads.MultithreadPlatform,
  threads : Int,
  loops_per_thread : Int,
) -> Int {
  let memory_id = 202
  let memory = @threads.shared_memory(memory_id, 64).unwrap()
  let counter_addr = @threads.atomic_i32(memory, 0).unwrap()
  let mutex_addr = @threads.atomic_i32(memory, 4).unwrap()

  (platform.atomics.store_i32)(counter_addr, 0).unwrap()
  (platform.atomics.store_i32)(mutex_addr, 0).unwrap()

  let thread_ids = Array::new(capacity=threads)
  let encoded = packed_bench_start_arg(memory_id, loops_per_thread)
  for _ in 0..<threads {
    let tid = (platform.thread.spawn)(@threads.spawn_spec(11, encoded)).unwrap()
    thread_ids.push(tid)
  }

  let join_total = loop (0, 0) {
    (i, sum) =>
      if i >= thread_ids.length() {
        break sum
      } else {
        continue (
            i + 1,
            sum + @threads.thread_join_async(platform, thread_ids[i]).unwrap(),
          )
      }
  }

  let expected = threads * loops_per_thread
  let actual = (platform.atomics.load_i32)(counter_addr).unwrap()
  expect(actual == expected)
  expect(join_total == expected)
  actual + join_total
}

///|
fn measure_scenario(
  scenario : String,
  warmup : Int,
  iterations : Int,
  run_once : () -> Int,
) -> BenchScenarioResult {
  for _ in 0..<warmup {
    let _ = run_once()
  }
  let started = bench_now_ms()
  let checksum = loop (0, 0) {
    (i, sum) =>
      if i >= iterations {
        break sum
      } else {
        continue (i + 1, sum + run_once())
      }
  }
  {
    scenario,
    warmup,
    iterations,
    elapsed_ms: bench_now_ms() - started,
    checksum,
  }
}

///|
async fn measure_scenario_async(
  scenario : String,
  warmup : Int,
  iterations : Int,
  run_once : async () -> Int,
) -> BenchScenarioResult {
  for _ in 0..<warmup {
    let _ = run_once()
  }
  let started = bench_now_ms()
  let checksum = loop (0, 0) {
    (i, sum) =>
      if i >= iterations {
        break sum
      } else {
        continue (i + 1, sum + run_once())
      }
  }
  {
    scenario,
    warmup,
    iterations,
    elapsed_ms: bench_now_ms() - started,
    checksum,
  }
}

///|
pub fn benchmark_all(
  backend : String,
  platform : @threads.MultithreadPlatform,
  threads? : Int = 8,
  warmup? : Int = 2,
  iterations? : Int = 10,
  loops_per_thread? : Int = 2_048,
) -> ThreadingBenchRunReport {
  expect(threads > 0)
  expect(warmup >= 0)
  expect(iterations > 0)
  expect(loops_per_thread > 0)
  expect(loops_per_thread <= packed_iterations_limit())

  let scenarios = Array::new(capacity=4)
  scenarios.push(
    measure_scenario("spawn_join_overhead", warmup, iterations, () => {
      spawn_join_once(platform, threads)
    }),
  )
  scenarios.push(
    measure_scenario("parallel_counter", warmup, iterations, () => {
      parallel_counter_once(platform, threads, loops_per_thread)
    }),
  )
  scenarios.push(
    measure_scenario("mutex_contention", warmup, iterations, () => {
      mutex_contention_once(platform, threads, loops_per_thread)
    }),
  )
  scenarios.push(
    measure_scenario("entry_dispatch_cost", warmup, iterations, () => {
      entry_dispatch_once(platform, threads)
    }),
  )

  {
    backend,
    threads,
    warmup,
    iterations,
    loops_per_thread,
    timestamp_ms: bench_now_ms(),
    scenarios,
  }
}

///|
pub async fn benchmark_all_async(
  backend : String,
  platform : @threads.MultithreadPlatform,
  threads? : Int = 8,
  warmup? : Int = 2,
  iterations? : Int = 10,
  loops_per_thread? : Int = 2_048,
) -> ThreadingBenchRunReport {
  expect(threads > 0)
  expect(warmup >= 0)
  expect(iterations > 0)
  expect(loops_per_thread > 0)
  expect(loops_per_thread <= packed_iterations_limit())

  let scenarios = Array::new(capacity=4)
  scenarios.push(
    measure_scenario_async("spawn_join_overhead", warmup, iterations, () => {
      spawn_join_once_async(platform, threads)
    }),
  )
  scenarios.push(
    measure_scenario_async("parallel_counter", warmup, iterations, () => {
      parallel_counter_once_async(platform, threads, loops_per_thread)
    }),
  )
  scenarios.push(
    measure_scenario_async("mutex_contention", warmup, iterations, () => {
      mutex_contention_once_async(platform, threads, loops_per_thread)
    }),
  )
  scenarios.push(
    measure_scenario_async("entry_dispatch_cost", warmup, iterations, () => {
      entry_dispatch_once_async(platform, threads)
    }),
  )

  {
    backend,
    threads,
    warmup,
    iterations,
    loops_per_thread,
    timestamp_ms: bench_now_ms(),
    scenarios,
  }
}
