///|
test "threads_for_backend preserves backend kind" {
  let native = threads_for_backend(backend_native())
  let node = threads_for_backend(backend_node_worker())
  let web = threads_for_backend(backend_web_worker())
  let wasi = threads_for_backend(backend_wasi_threads())

  assert_eq(threads_backend_kind(native), backend_native())
  assert_eq(threads_backend_kind(node), backend_node_worker())
  assert_eq(threads_backend_kind(web), backend_web_worker())
  assert_eq(threads_backend_kind(wasi), backend_wasi_threads())
}

///|
async test "threads_spawn_join uses portable join for web backend" {
  let threads = multithread_platform(
    backend_web_worker(),
    thread_ops(
      fn(_spec : SpawnSpec) { Ok(7) },
      fn(_thread_id : ThreadId) {
        Err(thread_error_host_failure("thread.join should not be used"))
      },
      fn(_thread_id : ThreadId) { Ok(Some(44)) },
      fn(_thread_id : ThreadId) { Ok(()) },
      fn() { 0 },
    ),
    atomic_ops_unsupported(),
    mutex_ops_unsupported(),
  )

  match threads_spawn_join(threads, 1, 41) {
    Ok(value) => assert_eq(value, 44)
    Err(_) => assert_true(false)
  }
}

///|
test "threads_spawn_join_blocking uses blocking join path" {
  let threads = multithread_platform(
    backend_native(),
    thread_ops(
      fn(_spec : SpawnSpec) { Ok(3) },
      fn(_thread_id : ThreadId) { Ok(55) },
      fn(_thread_id : ThreadId) { Ok(None) },
      fn(_thread_id : ThreadId) { Ok(()) },
      fn() { 0 },
    ),
    atomic_ops_unsupported(),
    mutex_ops_unsupported(),
  )
  match threads_spawn_join_blocking(threads, 1, 41) {
    Ok(value) => assert_eq(value, 55)
    Err(_) => assert_true(false)
  }
}

///|
test "threads_join_blocking rejects web backend" {
  let threads = multithread_platform(
    backend_web_worker(),
    thread_ops(
      fn(_spec : SpawnSpec) { Ok(1) },
      fn(_thread_id : ThreadId) { Ok(1) },
      fn(_thread_id : ThreadId) { Ok(None) },
      fn(_thread_id : ThreadId) { Ok(()) },
      fn() { 0 },
    ),
    atomic_ops_unsupported(),
    mutex_ops_unsupported(),
  )
  match threads_join_blocking(threads, 1) {
    Err(Unsupported(_)) => assert_true(true)
    _ => assert_true(false)
  }
}

///|
test "shared_start_arg encode/decode round trip" {
  let encoded = shared_start_arg_encode(700, 1234).unwrap()
  let decoded = shared_start_arg_decode(encoded)
  assert_eq(decoded.memory_id, 700)
  assert_eq(decoded.local_arg, 1234)
}

///|
test "shared_start_arg encode validates input range" {
  match shared_start_arg_encode(-1, 0) {
    Err(InvalidArgument(_)) => assert_true(true)
    _ => assert_true(false)
  }

  match shared_start_arg_encode(1, -1) {
    Err(InvalidArgument(_)) => assert_true(true)
    _ => assert_true(false)
  }

  match shared_start_arg_encode(1, 1_048_576) {
    Err(InvalidArgument(_)) => assert_true(true)
    _ => assert_true(false)
  }
}

///|
test "threads_spawn_registered maps entry via static registry" {
  let threads = multithread_platform(
    backend_native(),
    thread_ops(
      fn(spec : SpawnSpec) { Ok(spec.entry_id) },
      fn(_thread_id : ThreadId) { Ok(0) },
      fn(_thread_id : ThreadId) { Ok(None) },
      fn(_thread_id : ThreadId) { Ok(()) },
      fn() { 0 },
    ),
    atomic_ops_unsupported(),
    mutex_ops_unsupported(),
  )

  match threads_spawn_registered(threads, registered_entry_double(), 7) {
    Ok(thread_id) => assert_eq(thread_id, 2)
    Err(_) => assert_true(false)
  }
}

///|
async test "threads_spawn_join_registered uses portable join flow" {
  let threads = multithread_platform(
    backend_web_worker(),
    thread_ops(
      fn(spec : SpawnSpec) { Ok(spec.entry_id) },
      fn(_thread_id : ThreadId) {
        Err(thread_error_host_failure("thread.join should not be used"))
      },
      fn(_thread_id : ThreadId) { Ok(Some(42)) },
      fn(_thread_id : ThreadId) { Ok(()) },
      fn() { 0 },
    ),
    atomic_ops_unsupported(),
    mutex_ops_unsupported(),
  )

  match
    threads_spawn_join_registered(threads, registered_entry_increment(), 41) {
    Ok(value) => assert_eq(value, 42)
    Err(_) => assert_true(false)
  }
}
