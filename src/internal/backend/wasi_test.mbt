///|
test "wasi backend: capability baseline" {
  let platform = @backend.multithread_platform_wasi_threads()
  assert_eq(platform.backend_kind, @types.backend_wasi_threads())
  assert_eq(platform.capabilities.supports_join, true)
  assert_eq(platform.capabilities.supports_detach, true)
  assert_eq(platform.capabilities.supports_wait_timeout, true)
  assert_eq(platform.capabilities.supports_blocking_wait_on_main_thread, true)
}

///|
test "wasi backend: join delegates to backend operation" {
  let platform = @backend.multithread_platform_wasi_threads()

  debug_inspect(
    @types.thread_join(platform, 1),
    content="Err(Unsupported(\"thread.join is not configured\"))",
  )
}
