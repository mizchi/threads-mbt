///|
extern "wasm" fn trap_unreachable_i32() -> Int =
  #|(func (result i32) unreachable)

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
fn main {
  let platform = @lib.multithread_platform_wasi_threads()
  let memory = @lib.shared_memory(0, 64).unwrap()
  let value_addr = @lib.atomic_i32(memory, 0).unwrap()

  assert_int((platform.atomics.load_i32)(value_addr).unwrap(), 0)
  (platform.atomics.store_i32)(value_addr, 3).unwrap()
  assert_int((platform.atomics.add_i32)(value_addr, 2).unwrap(), 3)
  assert_int((platform.atomics.load_i32)(value_addr).unwrap(), 5)
  assert_int(
    (platform.atomics.compare_exchange_i32)(value_addr, 5, 9).unwrap(),
    5,
  )
  assert_int((platform.atomics.load_i32)(value_addr).unwrap(), 9)
}
