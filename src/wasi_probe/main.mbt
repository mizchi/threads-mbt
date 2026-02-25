///|
extern "wasm" fn trap_unreachable_i32() -> Int =
  #|(func (result i32) unreachable)

///|
extern "wasm" fn raw_atomic_load_i32(ptr : Int) -> Int =
  #|(func (param i32) (result i32) (i32.atomic.load (local.get 0)))

///|
extern "wasm" fn raw_atomic_add_i32(ptr : Int, delta : Int) -> Int =
  #|(func (param i32 i32) (result i32) (i32.atomic.rmw.add (local.get 0) (local.get 1)))

///|
extern "wasm" fn raw_atomic_notify(ptr : Int, count : Int) -> Int =
  #|(func (param i32 i32) (result i32) (memory.atomic.notify (local.get 0) (local.get 1)))

///|
extern "wasm" fn raw_atomic_store_i32(ptr : Int, next : Int) -> Int =
  #|(func (param i32 i32) (result i32) (i32.atomic.store (local.get 0) (local.get 1)) (i32.const 0))

///|
extern "wasm" fn raw_atomic_wait_i32(
  ptr : Int,
  expect : Int,
  timeout_ns : Int64,
) -> Int =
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
fn assert_int(actual : Int, expected : Int) -> Unit {
  expect(actual == expected)
}

///|
fn shared_slot0_base_ptr() -> Int {
  64 * 65_536
}

///|
fn shared_slot0_counter_ptr() -> Int {
  shared_slot0_base_ptr()
}

///|
fn shared_slot0_tid_ptr() -> Int {
  shared_slot0_base_ptr() + 4
}

///|
fn shared_decode_entry1_ptr() -> Int {
  shared_slot0_base_ptr() + 8
}

///|
fn shared_decode_start1_ptr() -> Int {
  shared_slot0_base_ptr() + 12
}

///|
fn shared_decode_entry2_ptr() -> Int {
  shared_slot0_base_ptr() + 16
}

///|
fn shared_decode_start2_ptr() -> Int {
  shared_slot0_base_ptr() + 20
}

///|
fn shared_tls_a_ptr() -> Int {
  shared_slot0_base_ptr() + 24
}

///|
fn shared_tls_b_ptr() -> Int {
  shared_slot0_base_ptr() + 28
}

///|
fn shared_gate_ptr() -> Int {
  shared_slot0_base_ptr() + 32
}

///|
fn shared_done_ptr() -> Int {
  shared_slot0_base_ptr() + 36
}

///|
fn shared_ready_a_ptr() -> Int {
  shared_slot0_base_ptr() + 40
}

///|
fn spawn_meta_counter_ptr() -> Int {
  63 * 65_536
}

///|
fn spawn_meta_max_slots() -> Int {
  (65_536 - 4) / 8
}

///|
fn run_entry(entry_id : Int, start_arg : Int) -> Int {
  match entry_id {
    0 => start_arg
    1 => start_arg + 1
    2 => start_arg * 2
    _ => 0
  }
}

///|
fn wait_until(
  platform : @lib.MultithreadPlatform,
  counter_addr : @lib.AtomicI32Ref,
  target : Int,
) -> Bool {
  loop 0 {
    i =>
      match (platform.atomics.load_i32)(counter_addr) {
        Ok(value) =>
          if value >= target {
            break true
          } else if i >= 2_000_000 {
            break false
          } else {
            continue i + 1
          }
        Err(_) => break false
      }
  }
}

///|
fn wait_until_non_zero(
  platform : @lib.MultithreadPlatform,
  addr : @lib.AtomicI32Ref,
) -> Bool {
  loop 0 {
    i =>
      match (platform.atomics.load_i32)(addr) {
        Ok(value) =>
          if value > 0 {
            break true
          } else if i >= 2_000_000 {
            break false
          } else {
            continue i + 1
          }
        Err(_) => break false
      }
  }
}

///|
fn wait_gate_open() -> Unit {
  if raw_atomic_load_i32(shared_gate_ptr()) == 1 {
    ()
  } else {
    let _ = raw_atomic_wait_i32(shared_gate_ptr(), 0, -1L)
    wait_gate_open()
  }
}

///|
pub fn wasi_thread_start(tid : Int, start_arg : Int) -> Unit {
  @lib.wasi_thread_start_bind(tid, start_arg)
  let bound_tid = @lib.wasi_current_thread_id()
  if bound_tid <= 0 {
    let _ = trap_unreachable_i32()
    ()
  } else {
    let _ = raw_atomic_store_i32(shared_slot0_tid_ptr(), bound_tid)

    let decoded_entry_id = @lib.wasi_thread_start_decode_entry_id(start_arg)
    let decoded_start_arg = @lib.wasi_thread_start_decode_start_arg(start_arg)

    if decoded_entry_id == 1 {
      let _ = raw_atomic_store_i32(shared_decode_entry1_ptr(), decoded_entry_id)
      let _ = raw_atomic_store_i32(
        shared_decode_start1_ptr(),
        decoded_start_arg,
      )
    } else {
      ()
    }

    if decoded_entry_id == 2 {
      let _ = raw_atomic_store_i32(shared_decode_entry2_ptr(), decoded_entry_id)
      let _ = raw_atomic_store_i32(
        shared_decode_start2_ptr(),
        decoded_start_arg,
      )
    } else {
      ()
    }

    match decoded_entry_id {
      90 => {
        let _ = raw_atomic_store_i32(shared_ready_a_ptr(), 1)
        let _ = raw_atomic_notify(shared_ready_a_ptr(), 65_535)
        wait_gate_open()
        let _ = raw_atomic_store_i32(
          shared_tls_a_ptr(),
          @lib.wasi_current_thread_id(),
        )
        let _ = raw_atomic_add_i32(shared_done_ptr(), 1)
        let _ = raw_atomic_notify(shared_done_ptr(), 65_535)
        ()
      }
      91 => {
        let _ = raw_atomic_store_i32(
          shared_tls_b_ptr(),
          @lib.wasi_current_thread_id(),
        )
        let _ = raw_atomic_store_i32(shared_gate_ptr(), 1)
        let _ = raw_atomic_notify(shared_gate_ptr(), 65_535)
        let _ = raw_atomic_add_i32(shared_done_ptr(), 1)
        let _ = raw_atomic_notify(shared_done_ptr(), 65_535)
        ()
      }
      _ => {
        let delta = run_entry(decoded_entry_id, decoded_start_arg)
        @lib.wasi_thread_complete(start_arg, delta)
        let _ = raw_atomic_add_i32(shared_slot0_counter_ptr(), delta)
        let _ = raw_atomic_notify(shared_slot0_counter_ptr(), 65_535)
        ()
      }
    }
  }
}

///|
fn main {
  let platform = @lib.multithread_platform_wasi_threads()
  let memory = @lib.shared_memory(0, 64).unwrap()
  let counter_addr = @lib.atomic_i32(memory, 0).unwrap()
  let tid_addr = @lib.atomic_i32(memory, 4).unwrap()
  let decode_entry1_addr = @lib.atomic_i32(memory, 8).unwrap()
  let decode_start1_addr = @lib.atomic_i32(memory, 12).unwrap()
  let decode_entry2_addr = @lib.atomic_i32(memory, 16).unwrap()
  let decode_start2_addr = @lib.atomic_i32(memory, 20).unwrap()
  let tls_a_addr = @lib.atomic_i32(memory, 24).unwrap()
  let tls_b_addr = @lib.atomic_i32(memory, 28).unwrap()
  let gate_addr = @lib.atomic_i32(memory, 32).unwrap()
  let done_addr = @lib.atomic_i32(memory, 36).unwrap()
  let ready_a_addr = @lib.atomic_i32(memory, 40).unwrap()

  (platform.atomics.store_i32)(counter_addr, 0).unwrap()
  (platform.atomics.store_i32)(tid_addr, 0).unwrap()
  (platform.atomics.store_i32)(decode_entry1_addr, 0).unwrap()
  (platform.atomics.store_i32)(decode_start1_addr, 0).unwrap()
  (platform.atomics.store_i32)(decode_entry2_addr, 0).unwrap()
  (platform.atomics.store_i32)(decode_start2_addr, 0).unwrap()
  (platform.atomics.store_i32)(tls_a_addr, 0).unwrap()
  (platform.atomics.store_i32)(tls_b_addr, 0).unwrap()
  (platform.atomics.store_i32)(gate_addr, 0).unwrap()
  (platform.atomics.store_i32)(done_addr, 0).unwrap()
  (platform.atomics.store_i32)(ready_a_addr, 0).unwrap()

  assert_int((platform.thread.current_thread_id)(), 0)
  @lib.wasi_thread_start_bind(7, 0)
  assert_int(@lib.wasi_current_thread_id(), 7)
  @lib.wasi_thread_start_bind(0, 0)
  assert_int(@lib.wasi_current_thread_id(), 0)
  expect(platform.capabilities.supports_join)

  let thread_0 = (platform.thread.spawn)(@lib.spawn_spec(0, 1)).unwrap()
  let thread_1 = (platform.thread.spawn)(@lib.spawn_spec(1, 2)).unwrap()
  let thread_2 = (platform.thread.spawn)(@lib.spawn_spec(2, 3)).unwrap()

  match @lib.thread_join(platform, thread_0) {
    Ok(value) => assert_int(value, 1)
    Err(_) => expect(false)
  }
  match @lib.thread_join(platform, thread_1) {
    Ok(value) => assert_int(value, 3)
    Err(_) => expect(false)
  }
  match @lib.thread_join(platform, thread_2) {
    Ok(value) => assert_int(value, 6)
    Err(_) => expect(false)
  }

  expect(wait_until(platform, counter_addr, 10))
  expect(wait_until_non_zero(platform, tid_addr))
  expect(wait_until_non_zero(platform, decode_start2_addr))

  assert_int((platform.atomics.load_i32)(counter_addr).unwrap(), 10)
  expect((platform.atomics.load_i32)(tid_addr).unwrap() > 0)

  assert_int((platform.atomics.load_i32)(decode_entry1_addr).unwrap(), 1)
  assert_int((platform.atomics.load_i32)(decode_start1_addr).unwrap(), 2)
  assert_int((platform.atomics.load_i32)(decode_entry2_addr).unwrap(), 2)
  assert_int((platform.atomics.load_i32)(decode_start2_addr).unwrap(), 3)

  // allocator layout: large memory_id and >64KiB region should work.
  let huge_id_memory = @lib.shared_memory(5_000, 64).unwrap()
  let huge_id_addr = @lib.atomic_i32(huge_id_memory, 0).unwrap()
  (platform.atomics.store_i32)(huge_id_addr, 55).unwrap()
  assert_int((platform.atomics.load_i32)(huge_id_addr).unwrap(), 55)

  let large_memory = @lib.shared_memory(7, 131_072).unwrap()
  let tail_addr = @lib.atomic_i32(large_memory, 131_068).unwrap()
  (platform.atomics.store_i32)(tail_addr, 33).unwrap()
  assert_int((platform.atomics.load_i32)(tail_addr).unwrap(), 33)

  let mismatched_memory = @lib.shared_memory(7, 64).unwrap()
  let mismatched_addr = @lib.atomic_i32(mismatched_memory, 0).unwrap()
  match (platform.atomics.load_i32)(mismatched_addr) {
    Err(InvalidArgument(_)) => ()
    _ => expect(false)
  }

  // encode_wasi_spawn_spec overflow behavior.
  let _ = raw_atomic_store_i32(spawn_meta_counter_ptr(), spawn_meta_max_slots())
  match (platform.thread.spawn)(@lib.spawn_spec(0, 9)) {
    Err(_) => ()
    _ => expect(false)
  }

  // current_thread_id is best-effort on wasi backend.
  // The value is intentionally not asserted for strict uniqueness.
}
