///|
fn main noraise {
  let _ = @lib.fib(1)
  @bench.bench_package_touch()
  let _ = @async.is_being_cancelled()
  ()
}
