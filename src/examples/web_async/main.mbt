///|
fn print_thread_error(prefix : String, err : @lib.ThreadError) -> Unit {
  match err {
    Unsupported(message) => println(prefix + "Unsupported: " + message)
    InvalidArgument(message) => println(prefix + "InvalidArgument: " + message)
    ResourceExhausted => println(prefix + "ResourceExhausted")
    HostFailure(message) => println(prefix + "HostFailure: " + message)
  }
}

///|
fn main {
  @async.run_async_main(() => {
    let platform = @lib.multithread_platform_web_worker()
    match (platform.thread.spawn)(@lib.spawn_spec(1, 41)) {
      Ok(thread_id) =>
        match @lib.thread_join_async(platform, thread_id) {
          Ok(value) => println("web_async result=" + value.to_string())
          Err(err) => print_thread_error("join_async: ", err)
        }
      Err(err) => print_thread_error("spawn: ", err)
    }
  })
}
