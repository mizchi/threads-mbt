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
pub fn wasi_thread_start(_tid : Int, _start_arg : Int) -> Unit {
  let counter_ptr = shared_slot0_counter_ptr()
  let _ = raw_atomic_add_i32(counter_ptr, 1)
  let _ = raw_atomic_notify(counter_ptr, 65_535)
}

///|
fn main {
  let platform = @lib.multithread_platform_wasi_threads()
  let memory = @lib.shared_memory(0, 64).unwrap()
  let counter_addr = @lib.atomic_i32(memory, 0).unwrap()

  (platform.atomics.store_i32)(counter_addr, 0).unwrap()
  let spawn_count = 4
  for _ in 0..<spawn_count {
    let tid = (platform.thread.spawn)(@lib.spawn_spec(0, 0)).unwrap()
    expect(tid > 0)
  }
  wait_until(platform, counter_addr, spawn_count)
  assert_int((platform.atomics.load_i32)(counter_addr).unwrap(), spawn_count)
}
