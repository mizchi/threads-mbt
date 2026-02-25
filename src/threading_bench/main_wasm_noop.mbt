///|
pub fn bench_package_touch() -> Unit {
  ()
}

///|
fn main {
  let _ = @lib.spawn_spec(0, 0)
  let _ = @env.now()
  let _ = @strconv.parse_int("1") catch { _ => 1 }
  ()
}
