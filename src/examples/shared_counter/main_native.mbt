///|
fn main {
  run_shared_counter_example(
    "shared_counter(native)",
    @lib.multithread_platform_native_c(),
  )
}
