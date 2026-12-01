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
extern "js" fn test_patch_browser_without_worker() -> Unit =
  #| () => {
  #|   const g = globalThis;
  #|   if (g.__atomics_test_runtime_patch) {
  #|     return;
  #|   }
  #|   g.__atomics_test_runtime_patch = {
  #|     window: g.window,
  #|     Worker: g.Worker,
  #|   };
  #|   g.window = { document: {} };
  #|   g.Worker = undefined;
  #| }

///|
extern "js" fn test_restore_runtime_patch() -> Unit =
  #| () => {
  #|   const g = globalThis;
  #|   const saved = g.__atomics_test_runtime_patch;
  #|   if (!saved) {
  #|     return;
  #|   }
  #|   if (saved.window === undefined) {
  #|     delete g.window;
  #|   } else {
  #|     g.window = saved.window;
  #|   }
  #|   if (saved.Worker === undefined) {
  #|     delete g.Worker;
  #|   } else {
  #|     g.Worker = saved.Worker;
  #|   }
  #|   delete g.__atomics_test_runtime_patch;
  #| }

///|
extern "js" fn test_reset_web_backend() -> Unit =
  #| () => {
  #|   delete globalThis.__atomics_web_backend;
  #| }

///|
test "web worker backend exposes expected capability flags" {
  let platform = @backend.multithread_platform_web_worker()
  assert_eq(platform.backend_kind, @types.backend_web_worker())
  assert_eq(platform.capabilities.supports_join, true)
  assert_eq(platform.capabilities.supports_detach, true)
  assert_eq(platform.capabilities.supports_wait_timeout, true)
  assert_eq(platform.capabilities.supports_blocking_wait_on_main_thread, false)
}

///|
test "web worker backend supports browser and deno runtimes" {
  if runtime_is_browser() || runtime_is_deno() {
    let platform = @backend.multithread_platform_web_worker()
    let thread_id = (platform.thread.spawn)(@types.spawn_spec(1, 41)).unwrap()
    let code = @types.thread_join(platform, thread_id).unwrap()
    assert_eq(code, 42)
  } else {
    let platform = @backend.multithread_platform_web_worker()
    match (platform.thread.spawn)(@types.spawn_spec(1, 41)) {
      Err(@types.Unsupported(_)) => assert_true(true)
      _ => assert_true(false)
    }
  }
}

///|
test "web worker backend rejects browser main thread when Worker is missing" {
  if runtime_is_browser() || runtime_is_deno() {
    assert_true(true)
  } else {
    test_patch_browser_without_worker()
    test_reset_web_backend()
    let platform = @backend.multithread_platform_web_worker()
    let spawn_result = (platform.thread.spawn)(@types.spawn_spec(1, 41))
    test_restore_runtime_patch()
    test_reset_web_backend()
    match spawn_result {
      Err(@types.Unsupported(_)) => assert_true(true)
      _ => assert_true(false)
    }
  }
}
