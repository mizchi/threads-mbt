///|
pub fn bench_package_touch() -> Unit {
  ()
}

///|
fn main {
  let config = bench_config_from_args(@env.args())
  let report = benchmark_all(
    "node_worker",
    @threads.multithread_platform_node_worker(),
    threads=config.threads,
    warmup=config.warmup,
    iterations=config.iterations,
    loops_per_thread=config.loops_per_thread,
  )
  print_report(report)
}
