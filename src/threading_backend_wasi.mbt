///|
fn wasi_thread_spawn(start_arg : Int) -> Int = "wasi" "thread-spawn"

///|
fn wasi_spawn_error(code : Int) -> ThreadError {
  let errno = -code
  if errno == 48 {
    thread_error_resource_exhausted()
  } else {
    thread_error_host_failure(
      "thread.spawn: wasi thread-spawn failed (errno=" + errno.to_string() + ")",
    )
  }
}

///|
fn thread_ops_wasi_threads() -> ThreadOps {
  {
    spawn: fn(spec : SpawnSpec) {
      let thread_id = wasi_thread_spawn(spec.start_arg)
      if thread_id > 0 {
        Ok(thread_id)
      } else if thread_id < 0 {
        Err(wasi_spawn_error(thread_id))
      } else {
        Err(
          thread_error_host_failure(
            "thread.spawn: wasi thread-spawn returned invalid thread id 0",
          ),
        )
      }
    },
    join: fn(_thread_id : ThreadId) {
      Err(Unsupported("thread.join is not supported by wasi threads backend"))
    },
    detach: fn(_thread_id : ThreadId) { Ok(()) },
    current_thread_id: fn() {
      // WASI threads ABI passes tid to `wasi_thread_start`; this backend does
      // not wire that callback yet, so only main-thread id is exposed.
      0
    },
  }
}

///|
pub fn multithread_platform_wasi_threads() -> MultithreadPlatform {
  multithread_platform(
    backend_wasi_threads(),
    thread_ops_wasi_threads(),
    atomic_ops_unsupported(),
    mutex_ops_unsupported(),
    capabilities=wasi_threads_capabilities(),
  )
}
