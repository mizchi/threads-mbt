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
  let threads = @lib.threads_auto()
  println("unified backend=" + @lib.threads_backend_kind(threads).to_string())
  match @lib.threads_spawn_join(threads, 1, 41) {
    Ok(value) => println("unified result=" + value.to_string())
    Err(err) => print_thread_error("spawn/join: ", err)
  }
}
