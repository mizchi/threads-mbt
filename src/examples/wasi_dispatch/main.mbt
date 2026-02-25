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
  let _ = @threads.wasi_thread_start_dispatch_i32(tid, start_arg, run_entry)
  ()
}

///|
pub fn wasi_example_spawn_join() -> Int {
  let threads = @threads.threads_auto()
  @threads.threads_spawn_join_registered_blocking(
    threads,
    @threads.registered_entry_increment(),
    41,
  ).unwrap()
}

///|
fn main {
  ()
}
