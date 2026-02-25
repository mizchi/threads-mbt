///|
extern "C" fn bench_now_ms_native_raw() -> UInt64 = "atomics_native_now_ms"

///|
pub fn bench_now_ms() -> UInt64 {
  bench_now_ms_native_raw()
}
