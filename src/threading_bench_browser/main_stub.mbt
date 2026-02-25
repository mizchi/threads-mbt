///|
fn main noraise {
  let _ = @lib.fib(1)
  let _ = @bench.bench_now_ms()
  let _ = @async.is_being_cancelled()
  ()
}
