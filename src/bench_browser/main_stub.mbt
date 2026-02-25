///|
fn main noraise {
  let _ = @threads.spawn_spec(0, 0)
  @bench.bench_package_touch()
  let _ = @async.is_being_cancelled()
  ()
}
