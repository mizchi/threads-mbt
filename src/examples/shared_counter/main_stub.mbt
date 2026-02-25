///|
fn main noraise {
  let _ = @threads.spawn_spec(0, 0)
  let _ = @async.is_being_cancelled()
  ()
}
