///|
extern "js" fn runtime_is_browser() -> Bool =
  #| () => {
  #|   return typeof window === "object" &&
  #|     window !== null &&
  #|     typeof window.document === "object";
  #| }

///|
extern "js" fn runtime_is_deno() -> Bool =
  #| () => {
  #|   return typeof Deno === "object" && Deno !== null;
  #| }

///|
test "web worker backend exposes expected capability flags" {
  let platform = multithread_platform_web_worker()
  assert_eq(platform.backend_kind, backend_web_worker())
  assert_eq(platform.capabilities.supports_join, true)
  assert_eq(platform.capabilities.supports_detach, true)
  assert_eq(platform.capabilities.supports_wait_timeout, true)
  assert_eq(platform.capabilities.supports_blocking_wait_on_main_thread, false)
}

///|
test "web worker backend supports browser and deno runtimes" {
  if runtime_is_browser() || runtime_is_deno() {
    let platform = multithread_platform_web_worker()
    let thread_id = (platform.thread.spawn)(spawn_spec(1, 41)).unwrap()
    let code = thread_join(platform, thread_id).unwrap()
    assert_eq(code, 42)
  } else {
    let platform = multithread_platform_web_worker()
    match (platform.thread.spawn)(spawn_spec(1, 41)) {
      Err(Unsupported(_)) => assert_true(true)
      _ => assert_true(false)
    }
  }
}
