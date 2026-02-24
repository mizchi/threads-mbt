///|
test "wasi backend: capability baseline" {
  let platform = multithread_platform_wasi_threads()
  assert_eq(platform.backend_kind, backend_wasi_threads())
  assert_eq(platform.capabilities.supports_join, false)
  assert_eq(platform.capabilities.supports_detach, true)
  assert_eq(platform.capabilities.supports_wait_timeout, true)
  assert_eq(platform.capabilities.supports_blocking_wait_on_main_thread, true)
}

///|
test "wasi backend: join is unsupported by contract" {
  let platform = multithread_platform_wasi_threads()

  inspect(
    thread_join(platform, 1),
    content="Err(Unsupported(\"thread.join is not supported by this backend\"))",
  )
}
