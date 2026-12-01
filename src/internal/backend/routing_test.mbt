///|
test "multithread_platform_for_backend preserves backend kind" {
  let native = @backend.multithread_platform_for_backend(
    @types.backend_native(),
  )
  let node = @backend.multithread_platform_for_backend(
    @types.backend_node_worker(),
  )
  let web = @backend.multithread_platform_for_backend(
    @types.backend_web_worker(),
  )
  let wasi = @backend.multithread_platform_for_backend(
    @types.backend_wasi_threads(),
  )

  assert_eq(native.backend_kind, @types.backend_native())
  assert_eq(node.backend_kind, @types.backend_node_worker())
  assert_eq(web.backend_kind, @types.backend_web_worker())
  assert_eq(wasi.backend_kind, @types.backend_wasi_threads())
}

///|
async test "thread_join_portable uses thread.join on non-web backend" {
  let platform = @types.multithread_platform(
    @types.backend_native(),
    @types.thread_ops(
      fn(_spec : @types.SpawnSpec) { Ok(1) },
      fn(_thread_id : @types.ThreadId) { Ok(7) },
      fn(_thread_id : @types.ThreadId) { Ok(Some(9)) },
      fn(_thread_id : @types.ThreadId) { Ok(()) },
      fn() { 0 },
    ),
    @types.atomic_ops_unsupported(),
    @types.mutex_ops_unsupported(),
  )
  match @backend.thread_join_portable(platform, 1) {
    Ok(value) => assert_eq(value, 7)
    Err(_) => assert_true(false)
  }
}

///|
async test "thread_join_portable uses async join path on web backend" {
  let platform = @types.multithread_platform(
    @types.backend_web_worker(),
    @types.thread_ops(
      fn(_spec : @types.SpawnSpec) { Ok(1) },
      fn(_thread_id : @types.ThreadId) {
        Err(@types.thread_error_host_failure("thread.join should not be used"))
      },
      fn(_thread_id : @types.ThreadId) { Ok(Some(11)) },
      fn(_thread_id : @types.ThreadId) { Ok(()) },
      fn() { 0 },
    ),
    @types.atomic_ops_unsupported(),
    @types.mutex_ops_unsupported(),
  )
  match @backend.thread_join_portable(platform, 1) {
    Ok(value) => assert_eq(value, 11)
    Err(_) => assert_true(false)
  }
}

///|
async test "thread_spawn_join_portable propagates spawn error" {
  let platform = @types.multithread_platform(
    @types.backend_native(),
    @types.thread_ops(
      fn(_spec : @types.SpawnSpec) {
        Err(@types.thread_error_resource_exhausted())
      },
      fn(_thread_id : @types.ThreadId) { Ok(0) },
      fn(_thread_id : @types.ThreadId) { Ok(None) },
      fn(_thread_id : @types.ThreadId) { Ok(()) },
      fn() { 0 },
    ),
    @types.atomic_ops_unsupported(),
    @types.mutex_ops_unsupported(),
  )
  match @backend.thread_spawn_join_portable(platform, @types.spawn_spec(1, 0)) {
    Err(@types.ResourceExhausted) => assert_true(true)
    _ => assert_true(false)
  }
}
