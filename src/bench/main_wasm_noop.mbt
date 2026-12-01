///|
pub fn bench_package_touch() -> Unit {
  ()
}

///|
fn main {
  let _ = @threads.spawn_spec(0, 0)
  let _ = @env.now()
  let _ = @string.parse_int("1") catch { _ => 1 }
  ()
}
