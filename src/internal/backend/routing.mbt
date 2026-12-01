///|
fn platform_from_backend_kind(
  backend_kind : @types.ThreadBackendKind,
) -> @types.MultithreadPlatform {
  match backend_kind {
    @types.BackendNative => multithread_platform_native_c()
    @types.BackendNodeWorker => multithread_platform_node_worker()
    @types.BackendWebWorker => multithread_platform_web_worker()
    @types.BackendWasiThreads => multithread_platform_wasi_threads()
  }
}

///|
pub fn multithread_platform_for_backend(
  backend_kind : @types.ThreadBackendKind,
) -> @types.MultithreadPlatform {
  platform_from_backend_kind(backend_kind)
}

///|
pub fn multithread_platform_auto() -> @types.MultithreadPlatform {
  platform_from_backend_kind(select_auto_backend_kind())
}

///|
pub async fn thread_join_portable(
  platform : @types.MultithreadPlatform,
  thread_id : @types.ThreadId,
  poll_interval_ms~ : Int32 = 1,
) -> Result[Int32, @types.ThreadError] {
  if platform.backend_kind == @types.backend_web_worker() {
    @types.thread_join_async(platform, thread_id, poll_interval_ms~)
  } else {
    @types.thread_join(platform, thread_id)
  }
}

///|
pub async fn thread_spawn_join_portable(
  platform : @types.MultithreadPlatform,
  spec : @types.SpawnSpec,
  poll_interval_ms~ : Int32 = 1,
) -> Result[Int32, @types.ThreadError] {
  match (platform.thread.spawn)(spec) {
    Ok(thread_id) =>
      thread_join_portable(platform, thread_id, poll_interval_ms~)
    Err(err) => Err(err)
  }
}
