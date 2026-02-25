///|
fn run_entry(entry_id : Int, start_arg : Int) -> Int {
  match entry_id {
    1 => start_arg + 1
    2 => start_arg * 2
    _ => start_arg
  }
}

///|
pub fn wasi_thread_start(tid : Int, start_arg : Int) -> Unit {
  let _ = @lib.wasi_thread_start_dispatch_i32(tid, start_arg, run_entry)
  ()
}

///|
pub fn wasi_example_spawn_join() -> Int {
  let platform = @lib.multithread_platform_wasi_threads()
  let thread_id = (platform.thread.spawn)(@lib.spawn_spec(1, 41)).unwrap()
  @lib.thread_join(platform, thread_id).unwrap()
}

///|
fn main {
  ()
}
