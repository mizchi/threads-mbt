///|
fn main noraise {
  let _ = @threads.spawn_spec(0, 0)
  println("{\"backend\":\"wasi_threads\",\"scenario\":\"stub\"}")
}
