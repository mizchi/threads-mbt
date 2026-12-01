///|
extern "js" fn browser_bench_config_int(
  key : String,
  fallback : Int32,
  min_value : Int32,
) -> Int32 =
  #| (key, fallback, min_value) => {
  #|   const cfg = globalThis.__atomics_bench_config;
  #|   if (cfg === null || typeof cfg !== "object") {
  #|     return fallback | 0;
  #|   }
  #|   const raw = cfg[key];
  #|   const value = Number(raw);
  #|   if (!Number.isFinite(value)) {
  #|     return fallback | 0;
  #|   }
  #|   const intValue = value | 0;
  #|   if (intValue < (min_value | 0)) {
  #|     return fallback | 0;
  #|   }
  #|   return intValue;
  #| }

///|
fn main {
  @async.run_async_main(() => {
    let report = @bench.benchmark_all_async(
      "web_worker",
      @threads.multithread_platform_web_worker(),
      threads=browser_bench_config_int("threads", 8, 1),
      warmup=browser_bench_config_int("warmup", 2, 0),
      iterations=browser_bench_config_int("iterations", 10, 1),
      loops_per_thread=browser_bench_config_int("loops_per_thread", 2_048, 1),
    )
    @bench.print_report(report)
  })
}
