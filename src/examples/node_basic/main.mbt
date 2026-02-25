///|
fn main {
  let platform = @lib.multithread_platform_node_worker()
  let thread_id = (platform.thread.spawn)(@lib.spawn_spec(1, 41)).unwrap()
  let value = @lib.thread_join(platform, thread_id).unwrap()
  println("node_basic result=" + value.to_string())
}
