///|
extern "wasm" fn trap_unreachable_i32() -> Int32 =
  #|(func (result i32) unreachable)

///|
extern "wasm" fn raw_atomic_add_i32(ptr : Int32, delta : Int32) -> Int32 =
  #|(func (param i32 i32) (result i32) (i32.atomic.rmw.add (local.get 0) (local.get 1)))

///|
extern "wasm" fn raw_atomic_compare_exchange_i32(
  ptr : Int32,
  expect : Int32,
  next : Int32,
) -> Int32 =
  #|(func (param i32 i32 i32) (result i32) (i32.atomic.rmw.cmpxchg (local.get 0) (local.get 1) (local.get 2)))

///|
extern "wasm" fn raw_atomic_load_i32(ptr : Int32) -> Int32 =
  #|(func (param i32) (result i32) (i32.atomic.load (local.get 0)))

///|
extern "wasm" fn raw_atomic_store_i32(ptr : Int32, next : Int32) -> Int32 =
  #|(func (param i32 i32) (result i32) (i32.atomic.store (local.get 0) (local.get 1)) (i32.const 0))

///|
extern "wasm" fn raw_atomic_notify(ptr : Int32, count : Int32) -> Int32 =
  #|(func (param i32 i32) (result i32) (memory.atomic.notify (local.get 0) (local.get 1)))

///|
extern "wasm" fn raw_atomic_wait_i32(
  ptr : Int32,
  expect : Int32,
  timeout_ns : Int64,
) -> Int32 =
  #|(func (param i32 i32 i64) (result i32) (memory.atomic.wait32 (local.get 0) (local.get 1) (local.get 2)))

///|
fn expect(condition : Bool) -> Unit {
  if condition {
    ()
  } else {
    let _ = trap_unreachable_i32()
    ()
  }
}

///|
fn shared_slot0_base_ptr() -> Int32 {
  64 * 65_536
}

///|
fn shared_counter_ptr() -> Int32 {
  shared_slot0_base_ptr()
}

///|
fn shared_tid_ptr() -> Int32 {
  shared_slot0_base_ptr() + 4
}

///|
fn scenario2_counter_ptr() -> Int32 {
  65 * 65_536
}

///|
fn scenario3_counter_ptr() -> Int32 {
  66 * 65_536
}

///|
fn scenario3_mutex_ptr() -> Int32 {
  66 * 65_536 + 4
}

///|
fn spawn_meta_counter_ptr() -> Int32 {
  63 * 65_536
}

///|
fn packed_iterations_limit() -> Int32 {
  1_048_575
}

///|
fn packed_bench_start_arg(memory_id : Int32, iterations : Int32) -> Int32 {
  memory_id * 1_048_576 + iterations
}

///|
fn packed_memory_id(start_arg : Int32) -> Int32 {
  start_arg / 1_048_576
}

///|
fn packed_iterations(start_arg : Int32) -> Int32 {
  start_arg % 1_048_576
}

///|
fn dispatch_expected(entry_id : Int32, start_arg : Int32) -> Int32 {
  match entry_id {
    0 => start_arg
    1 => start_arg + 1
    2 => start_arg * 2
    _ => 0
  }
}

///|
fn run_entry(entry_id : Int32, start_arg : Int32) -> Int32 {
  match entry_id {
    0 => start_arg
    1 => start_arg + 1
    2 => start_arg * 2
    10 => {
      let memory_id = packed_memory_id(start_arg)
      let iterations = packed_iterations(start_arg)
      if memory_id != 301 {
        0
      } else {
        for _ in 0..<iterations {
          let _ = raw_atomic_add_i32(scenario2_counter_ptr(), 1)
        }
        iterations
      }
    }
    11 => {
      let memory_id = packed_memory_id(start_arg)
      let iterations = packed_iterations(start_arg)
      if memory_id != 302 {
        0
      } else {
        for _ in 0..<iterations {
          lock_scenario3_mutex()
          let current = raw_atomic_load_i32(scenario3_counter_ptr())
          let _ = raw_atomic_store_i32(scenario3_counter_ptr(), current + 1)
          let _ = raw_atomic_store_i32(scenario3_mutex_ptr(), 0)
          let _ = raw_atomic_notify(scenario3_mutex_ptr(), 1)
        }
        iterations
      }
    }
    _ => 0
  }
}

///|
fn wait_until_raw(ptr : Int32, target : Int32) -> Unit {
  loop 0 {
    i => {
      let seen = raw_atomic_load_i32(ptr)
      if seen >= target {
        break ()
      } else {
        let _waited = raw_atomic_wait_i32(ptr, seen, -1L)
        let _ = _waited
        continue i + 1
      }
    }
  }
}

///|
fn wait_until_non_zero_raw(ptr : Int32) -> Unit {
  loop 0 {
    i =>
      if raw_atomic_load_i32(ptr) > 0 {
        break ()
      } else {
        let _waited = raw_atomic_wait_i32(ptr, 0, -1L)
        let _ = _waited
        continue i + 1
      }
  }
}

///|
fn lock_scenario3_mutex() -> Unit {
  loop 0 {
    i =>
      if raw_atomic_compare_exchange_i32(scenario3_mutex_ptr(), 0, 1) == 0 {
        break ()
      } else {
        let _waited = raw_atomic_wait_i32(scenario3_mutex_ptr(), 1, -1L)
        let _ = _waited
        continue i + 1
      }
  }
}

///|
fn spawn_wait_scenario_once(
  platform : @threads.MultithreadPlatform,
  scenario_id : Int32,
  threads : Int32,
  loops_per_thread : Int32,
) -> Int32 {
  let _ = raw_atomic_store_i32(shared_counter_ptr(), 0)
  let _ = raw_atomic_store_i32(shared_tid_ptr(), 0)

  if scenario_id == 2 {
    let _ = raw_atomic_store_i32(scenario2_counter_ptr(), 0)
  } else if scenario_id == 3 {
    let _ = raw_atomic_store_i32(scenario3_counter_ptr(), 0)
    let _ = raw_atomic_store_i32(scenario3_mutex_ptr(), 0)
  } else {
    ()
  }

  let expected = loop (0, 0) {
    (i, sum) =>
      if i >= threads {
        break sum
      } else {
        let entry_id = if scenario_id == 0 {
          1
        } else if scenario_id == 1 {
          i % 3
        } else if scenario_id == 2 {
          10
        } else if scenario_id == 3 {
          11
        } else {
          1
        }

        let start_arg = if scenario_id == 0 {
          i
        } else if scenario_id == 1 {
          i * 3 + 1
        } else if scenario_id == 2 {
          packed_bench_start_arg(301, loops_per_thread)
        } else if scenario_id == 3 {
          packed_bench_start_arg(302, loops_per_thread)
        } else {
          i
        }

        let delta = if scenario_id == 0 || scenario_id == 1 {
          dispatch_expected(entry_id, start_arg)
        } else {
          loops_per_thread
        }

        match
          (platform.thread.spawn)(@threads.spawn_spec(entry_id, start_arg)) {
          Ok(tid) => {
            expect(tid > 0)
            continue (i + 1, sum + delta)
          }
          Err(ResourceExhausted) => break -4000
          Err(HostFailure(message)) => break -(1000 + message.length())
          Err(InvalidArgument(message)) => break -(2000 + message.length())
          Err(Unsupported(message)) => break -(3000 + message.length())
        }
      }
  }

  if expected < 0 {
    expected
  } else {
    wait_until_raw(shared_counter_ptr(), expected)
    wait_until_non_zero_raw(shared_tid_ptr())

    let actual = raw_atomic_load_i32(shared_counter_ptr())
    expect(actual == expected)
    expect(raw_atomic_load_i32(shared_tid_ptr()) > 0)

    if scenario_id == 2 || scenario_id == 3 {
      let scenario_counter = if scenario_id == 2 {
        raw_atomic_load_i32(scenario2_counter_ptr())
      } else {
        raw_atomic_load_i32(scenario3_counter_ptr())
      }
      let expected_counter = threads * loops_per_thread
      expect(scenario_counter == expected_counter)
      actual + scenario_counter
    } else {
      actual
    }
  }
}

///|
pub fn wasi_thread_start(tid : Int32, start_arg : Int32) -> Unit {
  let delta = @threads.wasi_thread_start_dispatch_i32(tid, start_arg, fn(
    entry_id : Int32,
    decoded_start_arg : Int32,
  ) {
    let current_tid = @threads.wasi_current_thread_id()
    if current_tid <= 0 {
      let _ = trap_unreachable_i32()
      0
    } else {
      let _ = raw_atomic_store_i32(shared_tid_ptr(), current_tid)
      run_entry(entry_id, decoded_start_arg)
    }
  })
  let _ = raw_atomic_add_i32(shared_counter_ptr(), delta)
  let _ = raw_atomic_notify(shared_counter_ptr(), 65_535)
  ()
}

///|
pub fn wasi_bench_run_scenario(
  scenario_id : Int32,
  threads : Int32,
  warmup : Int32,
  iterations : Int32,
  loops_per_thread : Int32,
) -> Int32 {
  let _ = raw_atomic_store_i32(spawn_meta_counter_ptr(), 0)
  let thread_count = if threads > 0 { threads } else { 1 }
  let warmup_count = if warmup >= 0 { warmup } else { 0 }
  let iteration_count = if iterations > 0 { iterations } else { 1 }
  let loops = if loops_per_thread <= 0 {
    1
  } else if loops_per_thread > packed_iterations_limit() {
    packed_iterations_limit()
  } else {
    loops_per_thread
  }

  for _ in 0..<warmup_count {
    let _ = spawn_wait_scenario_once(
      @threads.multithread_platform_wasi_threads(),
      scenario_id,
      thread_count,
      loops,
    )
  }

  loop (0, 0) {
    (i, checksum) =>
      if i >= iteration_count {
        break checksum
      } else {
        continue (
            i + 1,
            checksum +
            spawn_wait_scenario_once(
              @threads.multithread_platform_wasi_threads(),
              scenario_id,
              thread_count,
              loops,
            ),
          )
      }
  }
}

///|
fn main {
  ()
}
