///|
pub fn multithread_platform_wasi_threads() -> MultithreadPlatform {
  multithread_platform_unsupported(backend_kind=backend_wasi_threads())
}
