///|
fn platform_from_backend_kind(
  backend_kind : ThreadBackendKind,
) -> MultithreadPlatform {
  match backend_kind {
    BackendNative => multithread_platform_native_c()
    BackendNodeWorker => multithread_platform_node_worker()
    BackendWebWorker => multithread_platform_web_worker()
    BackendWasiThreads => multithread_platform_wasi_threads()
  }
}

///|
pub fn multithread_platform_for_backend(
  backend_kind : ThreadBackendKind,
) -> MultithreadPlatform {
  platform_from_backend_kind(backend_kind)
}

///|
pub fn multithread_platform_auto() -> MultithreadPlatform {
  platform_from_backend_kind(select_auto_backend_kind())
}

///|
pub async fn thread_join_portable(
  platform : MultithreadPlatform,
  thread_id : ThreadId,
  poll_interval_ms? : Int = 1,
) -> Result[Int, ThreadError] {
  if platform.backend_kind == backend_web_worker() {
    thread_join_async(platform, thread_id, poll_interval_ms~)
  } else {
    thread_join(platform, thread_id)
  }
}

///|
pub async fn thread_spawn_join_portable(
  platform : MultithreadPlatform,
  spec : SpawnSpec,
  poll_interval_ms? : Int = 1,
) -> Result[Int, ThreadError] {
  match (platform.thread.spawn)(spec) {
    Ok(thread_id) =>
      thread_join_portable(platform, thread_id, poll_interval_ms~)
    Err(err) => Err(err)
  }
}
