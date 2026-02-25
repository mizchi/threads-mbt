///|
fn main {
  run_shared_counter_example(
    "shared_counter(node_worker)",
    @lib.multithread_platform_node_worker(),
  )
}
