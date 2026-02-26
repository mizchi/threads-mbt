///|
pub fn multithread_platform_node_worker() -> @types.MultithreadPlatform {
  @types.multithread_platform_unsupported(
    backend_kind=@types.backend_node_worker(),
  )
}

///|
pub fn multithread_platform_web_worker() -> @types.MultithreadPlatform {
  @types.multithread_platform_unsupported(
    backend_kind=@types.backend_web_worker(),
  )
}
