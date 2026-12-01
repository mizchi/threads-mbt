///|
test "native c backend: spawn and join" {
  let platform = @backend.multithread_platform_native_c()
  let thread_id = (platform.thread.spawn)(@types.spawn_spec(0, 41)).unwrap()
  let code = @types.thread_join(platform, thread_id).unwrap()
  assert_eq(code, 41)
}

///|
test "native c backend: atomic ops and mutex ops" {
  let platform = @backend.multithread_platform_native_c()
  let memory = @types.shared_memory(1, 64).unwrap()
  let value_addr = @types.atomic_i32(memory, 0).unwrap()
  let mutex_addr = @types.atomic_i32(memory, 4).unwrap()
  let mutex = @types.mutex_ref(mutex_addr)

  assert_eq((platform.atomics.load_i32)(value_addr).unwrap(), 0)
  (platform.atomics.store_i32)(value_addr, 3).unwrap()
  assert_eq((platform.atomics.add_i32)(value_addr, 2).unwrap(), 3)
  assert_eq((platform.atomics.load_i32)(value_addr).unwrap(), 5)
  assert_eq(
    (platform.atomics.compare_exchange_i32)(value_addr, 5, 9).unwrap(),
    5,
  )
  assert_eq((platform.atomics.load_i32)(value_addr).unwrap(), 9)

  let wait_result = @types.atomic_wait_i32(
    platform,
    value_addr,
    9,
    timeout_ns=1_000_000L,
    caller_context=@types.wait_caller_worker_thread(),
  ).unwrap()
  assert_eq(wait_result, @types.wait_timed_out())

  assert_true((platform.mutex.try_lock)(mutex).unwrap())
  assert_eq((platform.mutex.try_lock)(mutex).unwrap(), false)
  (platform.mutex.unlock)(mutex).unwrap()
  (platform.mutex.lock)(mutex).unwrap()
  (platform.mutex.unlock)(mutex).unwrap()
}
