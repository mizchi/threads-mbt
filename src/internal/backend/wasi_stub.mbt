///|
pub fn multithread_platform_wasi_threads() -> @types.MultithreadPlatform {
  @types.multithread_platform_unsupported(
    backend_kind=@types.backend_wasi_threads(),
  )
}
