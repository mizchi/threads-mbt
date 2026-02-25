///|
test "multithread_platform_for_backend preserves backend kind" {
  let native = multithread_platform_for_backend(backend_native())
  let node = multithread_platform_for_backend(backend_node_worker())
  let web = multithread_platform_for_backend(backend_web_worker())
  let wasi = multithread_platform_for_backend(backend_wasi_threads())

  assert_eq(native.backend_kind, backend_native())
  assert_eq(node.backend_kind, backend_node_worker())
  assert_eq(web.backend_kind, backend_web_worker())
  assert_eq(wasi.backend_kind, backend_wasi_threads())
}

///|
async test "thread_join_portable uses thread.join on non-web backend" {
  let platform = multithread_platform(
    backend_native(),
    thread_ops(
      fn(_spec : SpawnSpec) { Ok(1) },
      fn(_thread_id : ThreadId) { Ok(7) },
      fn(_thread_id : ThreadId) { Ok(Some(9)) },
      fn(_thread_id : ThreadId) { Ok(()) },
      fn() { 0 },
    ),
    atomic_ops_unsupported(),
    mutex_ops_unsupported(),
  )
  match thread_join_portable(platform, 1) {
    Ok(value) => assert_eq(value, 7)
    Err(_) => assert_true(false)
  }
}

///|
async test "thread_join_portable uses async join path on web backend" {
  let platform = multithread_platform(
    backend_web_worker(),
    thread_ops(
      fn(_spec : SpawnSpec) { Ok(1) },
      fn(_thread_id : ThreadId) {
        Err(thread_error_host_failure("thread.join should not be used"))
      },
      fn(_thread_id : ThreadId) { Ok(Some(11)) },
      fn(_thread_id : ThreadId) { Ok(()) },
      fn() { 0 },
    ),
    atomic_ops_unsupported(),
    mutex_ops_unsupported(),
  )
  match thread_join_portable(platform, 1) {
    Ok(value) => assert_eq(value, 11)
    Err(_) => assert_true(false)
  }
}

///|
async test "thread_spawn_join_portable propagates spawn error" {
  let platform = multithread_platform(
    backend_native(),
    thread_ops(
      fn(_spec : SpawnSpec) { Err(thread_error_resource_exhausted()) },
      fn(_thread_id : ThreadId) { Ok(0) },
      fn(_thread_id : ThreadId) { Ok(None) },
      fn(_thread_id : ThreadId) { Ok(()) },
      fn() { 0 },
    ),
    atomic_ops_unsupported(),
    mutex_ops_unsupported(),
  )
  match thread_spawn_join_portable(platform, spawn_spec(1, 0)) {
    Err(ResourceExhausted) => assert_true(true)
    _ => assert_true(false)
  }
}
