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
pub async fn run_unified_basic_auto() -> Unit {
  let platform = @lib.multithread_platform_auto()
  println("unified backend=" + platform.backend_kind.to_string())
  match @lib.thread_spawn_join_portable(platform, @lib.spawn_spec(1, 41)) {
    Ok(value) => println("unified result=" + value.to_string())
    Err(err) => print_thread_error("spawn/join: ", err)
  }
}
