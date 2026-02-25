///|
test "atomic_i32 validates 4-byte alignment" {
  let mem = shared_memory(0, 64).unwrap()
  let ok = atomic_i32(mem, 8)
  assert_true(ok is Ok(_))

  let bad = atomic_i32(mem, 6)
  match bad {
    Err(InvalidArgument(message)) =>
      assert_eq(message, "atomic offset must be >= 0 and 4-byte aligned")
    _ => assert_true(false)
  }
}

///|
test "spawn_spec has sane defaults" {
  let spec = spawn_spec(7, 128)
  assert_eq(spec.entry_id, 7)
  assert_eq(spec.start_arg, 128)
  assert_eq(spec.options.detached, false)
  assert_true(spec.options.stack_size is None)
  assert_true(spec.options.name is None)
}

///|
test "registered entry mapping is stable" {
  assert_eq(registered_entry_to_id(registered_entry_passthrough()), 0)
  assert_eq(registered_entry_to_id(registered_entry_increment()), 1)
  assert_eq(registered_entry_to_id(registered_entry_double()), 2)
  assert_eq(registered_entry_to_id(registered_entry_shared_counter_add()), 10)
  assert_eq(registered_entry_to_id(registered_entry_shared_counter_mutex()), 11)

  assert_eq(
    registered_entry_from_id(0).unwrap(),
    registered_entry_passthrough(),
  )
  assert_eq(registered_entry_from_id(1).unwrap(), registered_entry_increment())
  assert_eq(registered_entry_from_id(2).unwrap(), registered_entry_double())
  assert_eq(
    registered_entry_from_id(10).unwrap(),
    registered_entry_shared_counter_add(),
  )
  assert_eq(
    registered_entry_from_id(11).unwrap(),
    registered_entry_shared_counter_mutex(),
  )
  assert_true(registered_entry_from_id(999) is None)
}

///|
test "spawn_spec_registered encodes mapped entry id" {
  let spec = spawn_spec_registered(registered_entry_increment(), 41)
  assert_eq(spec.entry_id, 1)
  assert_eq(spec.start_arg, 41)
}

///|
test "unsupported platform returns Unsupported errors" {
  let platform = multithread_platform_unsupported(
    backend_kind=backend_node_worker(),
  )
  let spawn_result = (platform.thread.spawn)(spawn_spec(1, 0))
  let mem = shared_memory(0, 64).unwrap()
  let lock_result = (platform.mutex.lock)(
    mutex_ref(atomic_i32(mem, 0).unwrap()),
  )

  inspect(
    spawn_result,
    content="Err(Unsupported(\"thread.spawn is not configured\"))",
  )
  inspect(
    lock_result,
    content="Err(Unsupported(\"mutex.lock is not configured\"))",
  )
}

///|
test "shared memory validates byte length constraints" {
  match shared_memory(0, 63) {
    Err(InvalidArgument(message)) =>
      assert_eq(message, "shared memory byte_length must be 4-byte aligned")
    _ => assert_true(false)
  }

  match shared_memory(0, 0) {
    Err(InvalidArgument(message)) =>
      assert_eq(message, "shared memory byte_length must be > 0")
    _ => assert_true(false)
  }
}

///|
test "atomic_i32 validates in-memory bounds" {
  let mem = shared_memory(0, 64).unwrap()
  let ok = atomic_i32(mem, 60)
  assert_true(ok is Ok(_))

  match atomic_i32(mem, 64) {
    Err(InvalidArgument(message)) =>
      assert_eq(message, "atomic i32 requires offset + 4 <= shared memory size")
    _ => assert_true(false)
  }
}

///|
test "backend default capabilities are explicit" {
  let native = default_capabilities_for_backend(backend_native())
  assert_eq(native.supports_join, true)
  assert_eq(native.supports_blocking_wait_on_main_thread, true)

  let node = default_capabilities_for_backend(backend_node_worker())
  assert_eq(node.supports_join, true)
  assert_eq(node.supports_blocking_wait_on_main_thread, false)

  let web = default_capabilities_for_backend(backend_web_worker())
  assert_eq(web.supports_join, true)
  assert_eq(web.supports_blocking_wait_on_main_thread, false)

  let wasi = default_capabilities_for_backend(backend_wasi_threads())
  assert_eq(wasi.supports_join, true)
}

///|
test "thread_join checks capability before backend op" {
  let platform = multithread_platform(
    backend_wasi_threads(),
    thread_ops_unsupported(),
    atomic_ops_unsupported(),
    mutex_ops_unsupported(),
    capabilities=platform_capabilities(supports_join=false),
  )
  inspect(
    thread_join(platform, 1),
    content="Err(Unsupported(\"thread.join is not supported by this backend\"))",
  )
}

///|
test "atomic_wait_i32 guards main-thread blocking semantics" {
  let platform = multithread_platform_unsupported(
    backend_kind=backend_node_worker(),
  )
  let mem = shared_memory(0, 64).unwrap()
  let addr = atomic_i32(mem, 0).unwrap()

  inspect(
    atomic_wait_i32(platform, addr, 0, caller_context=wait_caller_main_thread()),
    content="Err(Unsupported(\"atomic.wait_i32 is not allowed on main thread for this backend\"))",
  )

  inspect(
    atomic_wait_i32(
      platform,
      addr,
      0,
      caller_context=wait_caller_worker_thread(),
    ),
    content="Err(Unsupported(\"atomic.wait_i32 is not configured\"))",
  )
}

///|
async test "thread_join_async resolves via try_join without blocking" {
  let platform = multithread_platform(
    backend_web_worker(),
    thread_ops(
      fn(_spec : SpawnSpec) {
        Err(thread_error_host_failure("thread.spawn is not configured"))
      },
      fn(_thread_id : ThreadId) {
        Err(thread_error_host_failure("thread.join is not configured"))
      },
      fn(_thread_id : ThreadId) { Ok(Some(42)) },
      fn(_thread_id : ThreadId) {
        Err(thread_error_host_failure("thread.detach is not configured"))
      },
      fn() { 0 },
    ),
    atomic_ops_unsupported(),
    mutex_ops_unsupported(),
  )
  match thread_join_async(platform, 1) {
    Ok(value) => assert_eq(value, 42)
    Err(_) => assert_true(false)
  }
}

///|
async test "thread_join_async yields while try_join is pending" {
  let platform = multithread_platform(
    backend_web_worker(),
    thread_ops(
      fn(_spec : SpawnSpec) {
        Err(thread_error_host_failure("thread.spawn is not configured"))
      },
      fn(_thread_id : ThreadId) {
        Err(thread_error_host_failure("thread.join is not configured"))
      },
      fn(_thread_id : ThreadId) { Ok(None) },
      fn(_thread_id : ThreadId) {
        Err(thread_error_host_failure("thread.detach is not configured"))
      },
      fn() { 0 },
    ),
    atomic_ops_unsupported(),
    mutex_ops_unsupported(),
  )
  let timed_out = @async.with_timeout_opt(10, () => {
    thread_join_async(platform, 1, poll_interval_ms=1)
  })
  assert_true(timed_out is None)
}
