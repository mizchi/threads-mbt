///|
pub fn multithread_platform_native_c() -> @types.MultithreadPlatform {
  @types.multithread_platform_unsupported(backend_kind=@types.backend_native())
}
