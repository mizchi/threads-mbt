///|
extern "wasm" fn trap_unreachable_i32() -> Int =
  #|(func (result i32) unreachable)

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
fn shared_slot0_counter_ptr() -> Int {
  64 * 65_536
}

///|
fn shared_slot0_tid_ptr() -> Int {
  shared_slot0_counter_ptr() + 4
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
) -> Unit {
  let seen = (platform.atomics.load_i32)(counter_addr).unwrap()
  if seen >= target {
    ()
  } else {
    let _ = (platform.atomics.wait_i32)(counter_addr, seen, None).unwrap()
    wait_until(platform, counter_addr, target)
  }
}

///|
pub fn wasi_thread_start(tid : Int, start_arg : Int) -> Unit {
  @lib.wasi_thread_start_bind(tid, start_arg)
  let current_tid = @lib.wasi_current_thread_id()
  if current_tid <= 0 {
    let _ = trap_unreachable_i32()
    ()
  } else {
    let _ = raw_atomic_store_i32(shared_slot0_tid_ptr(), current_tid)
    let delta = run_entry(
      @lib.wasi_thread_start_decode_entry_id(start_arg),
      @lib.wasi_thread_start_decode_start_arg(start_arg),
    )
    let _ = raw_atomic_add_i32(shared_slot0_counter_ptr(), delta)
    let _ = raw_atomic_notify(shared_slot0_counter_ptr(), 65_535)
    ()
  }
}

///|
fn wait_until_non_zero(
  platform : @lib.MultithreadPlatform,
  addr : @lib.AtomicI32Ref,
) -> Unit {
  if (platform.atomics.load_i32)(addr).unwrap() > 0 {
    ()
  } else {
    let _ = (platform.atomics.wait_i32)(addr, 0, None).unwrap()
    wait_until_non_zero(platform, addr)
  }
}

///|
fn main {
  let platform = @lib.multithread_platform_wasi_threads()
  let memory = @lib.shared_memory(0, 64).unwrap()
  let counter_addr = @lib.atomic_i32(memory, 0).unwrap()
  let tid_addr = @lib.atomic_i32(memory, 4).unwrap()

  (platform.atomics.store_i32)(counter_addr, 0).unwrap()
  (platform.atomics.store_i32)(tid_addr, 0).unwrap()
  assert_int((platform.thread.current_thread_id)(), 0)
  let _ = (platform.thread.spawn)(@lib.spawn_spec(0, 1)).unwrap()
  let _ = (platform.thread.spawn)(@lib.spawn_spec(1, 2)).unwrap()
  let _ = (platform.thread.spawn)(@lib.spawn_spec(2, 3)).unwrap()
  wait_until(platform, counter_addr, 10)
  wait_until_non_zero(platform, tid_addr)
  assert_int((platform.atomics.load_i32)(counter_addr).unwrap(), 10)
  expect((platform.atomics.load_i32)(tid_addr).unwrap() > 0)
}
