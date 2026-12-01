///|
test "threads_for_backend preserves backend kind" {
  let native = @threads.threads_for_backend(@threads.backend_native())
  let node = @threads.threads_for_backend(@threads.backend_node_worker())
  let web = @threads.threads_for_backend(@threads.backend_web_worker())
  let wasi = @threads.threads_for_backend(@threads.backend_wasi_threads())

  assert_eq(@threads.threads_backend_kind(native), @threads.backend_native())
  assert_eq(@threads.threads_backend_kind(node), @threads.backend_node_worker())
  assert_eq(@threads.threads_backend_kind(web), @threads.backend_web_worker())
  assert_eq(
    @threads.threads_backend_kind(wasi),
    @threads.backend_wasi_threads(),
  )
}

///|
async test "threads_spawn_join uses portable join for web backend" {
  let threads = @threads.multithread_platform(
    @threads.backend_web_worker(),
    @threads.thread_ops(
      fn(_spec : @threads.SpawnSpec) { Ok(7) },
      fn(_thread_id : @threads.ThreadId) {
        Err(
          @threads.thread_error_host_failure("thread.join should not be used"),
        )
      },
      fn(_thread_id : @threads.ThreadId) { Ok(Some(44)) },
      fn(_thread_id : @threads.ThreadId) { Ok(()) },
      fn() { 0 },
    ),
    @threads.atomic_ops_unsupported(),
    @threads.mutex_ops_unsupported(),
  )

  match @threads.threads_spawn_join(threads, 1, 41) {
    Ok(value) => assert_eq(value, 44)
    Err(_) => assert_true(false)
  }
}

///|
test "threads_spawn_join_blocking uses blocking join path" {
  let threads = @threads.multithread_platform(
    @threads.backend_native(),
    @threads.thread_ops(
      fn(_spec : @threads.SpawnSpec) { Ok(3) },
      fn(_thread_id : @threads.ThreadId) { Ok(55) },
      fn(_thread_id : @threads.ThreadId) { Ok(None) },
      fn(_thread_id : @threads.ThreadId) { Ok(()) },
      fn() { 0 },
    ),
    @threads.atomic_ops_unsupported(),
    @threads.mutex_ops_unsupported(),
  )
  match @threads.threads_spawn_join_blocking(threads, 1, 41) {
    Ok(value) => assert_eq(value, 55)
    Err(_) => assert_true(false)
  }
}

///|
test "threads_join_blocking rejects web backend" {
  let threads = @threads.multithread_platform(
    @threads.backend_web_worker(),
    @threads.thread_ops(
      fn(_spec : @threads.SpawnSpec) { Ok(1) },
      fn(_thread_id : @threads.ThreadId) { Ok(1) },
      fn(_thread_id : @threads.ThreadId) { Ok(None) },
      fn(_thread_id : @threads.ThreadId) { Ok(()) },
      fn() { 0 },
    ),
    @threads.atomic_ops_unsupported(),
    @threads.mutex_ops_unsupported(),
  )
  match @threads.threads_join_blocking(threads, 1) {
    Err(Unsupported(_)) => assert_true(true)
    _ => assert_true(false)
  }
}

///|
test "shared_start_arg encode/decode round trip" {
  let encoded = @threads.shared_start_arg_encode(700, 1234).unwrap()
  let decoded = @threads.shared_start_arg_decode(encoded)
  assert_eq(decoded.memory_id, 700)
  assert_eq(decoded.local_arg, 1234)
}

///|
test "shared_start_arg encode validates input range" {
  match @threads.shared_start_arg_encode(-1, 0) {
    Err(InvalidArgument(_)) => assert_true(true)
    _ => assert_true(false)
  }

  match @threads.shared_start_arg_encode(1, -1) {
    Err(InvalidArgument(_)) => assert_true(true)
    _ => assert_true(false)
  }

  match @threads.shared_start_arg_encode(1, 1_048_576) {
    Err(InvalidArgument(_)) => assert_true(true)
    _ => assert_true(false)
  }
}

///|
test "threads_spawn_registered maps entry via static registry" {
  let threads = @threads.multithread_platform(
    @threads.backend_native(),
    @threads.thread_ops(
      fn(spec : @threads.SpawnSpec) { Ok(spec.entry_id) },
      fn(_thread_id : @threads.ThreadId) { Ok(0) },
      fn(_thread_id : @threads.ThreadId) { Ok(None) },
      fn(_thread_id : @threads.ThreadId) { Ok(()) },
      fn() { 0 },
    ),
    @threads.atomic_ops_unsupported(),
    @threads.mutex_ops_unsupported(),
  )

  match
    @threads.threads_spawn_registered(
      threads,
      @threads.registered_entry_double(),
      7,
    ) {
    Ok(thread_id) => assert_eq(thread_id, 2)
    Err(_) => assert_true(false)
  }
}

///|
async test "threads_spawn_join_registered uses portable join flow" {
  let threads = @threads.multithread_platform(
    @threads.backend_web_worker(),
    @threads.thread_ops(
      fn(spec : @threads.SpawnSpec) { Ok(spec.entry_id) },
      fn(_thread_id : @threads.ThreadId) {
        Err(
          @threads.thread_error_host_failure("thread.join should not be used"),
        )
      },
      fn(_thread_id : @threads.ThreadId) { Ok(Some(42)) },
      fn(_thread_id : @threads.ThreadId) { Ok(()) },
      fn() { 0 },
    ),
    @threads.atomic_ops_unsupported(),
    @threads.mutex_ops_unsupported(),
  )

  match
    @threads.threads_spawn_join_registered(
      threads,
      @threads.registered_entry_increment(),
      41,
    ) {
    Ok(value) => assert_eq(value, 42)
    Err(_) => assert_true(false)
  }
}
