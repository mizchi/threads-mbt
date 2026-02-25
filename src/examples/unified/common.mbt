///|
fn print_thread_error(prefix : String, err : @threads.ThreadError) -> Unit {
  match err {
    Unsupported(message) => println(prefix + "Unsupported: " + message)
    InvalidArgument(message) => println(prefix + "InvalidArgument: " + message)
    ResourceExhausted => println(prefix + "ResourceExhausted")
    HostFailure(message) => println(prefix + "HostFailure: " + message)
  }
}

///|
pub async fn run_unified_basic_auto() -> Unit {
  let threads = @threads.threads_auto()
  println(
    "unified backend=" + @threads.threads_backend_kind(threads).to_string(),
  )
  match
    @threads.threads_spawn_join_registered(
      threads,
      @threads.registered_entry_increment(),
      41,
    ) {
    Ok(value) => println("unified result=" + value.to_string())
    Err(err) => print_thread_error("spawn/join: ", err)
  }
}
