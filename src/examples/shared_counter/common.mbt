///|
fn expect(condition : Bool, message : String) -> Unit {
  if condition {
    ()
  } else {
    abort(message)
  }
}

///|
fn pack_counter_arg(memory_id : Int, loops_per_thread : Int) -> Int {
  memory_id * 1_048_576 + loops_per_thread
}

///|
pub async fn run_shared_counter_example(
  threads? : Int = 4,
  loops_per_thread? : Int = 1_000,
) -> Unit {
  let platform = @lib.multithread_platform_auto()
  let label = platform.backend_kind.to_string()
  let memory_id = 700
  let memory = @lib.shared_memory(memory_id, 64).unwrap()
  let counter_addr = @lib.atomic_i32(memory, 0).unwrap()
  (platform.atomics.store_i32)(counter_addr, 0).unwrap()

  let start_arg = pack_counter_arg(memory_id, loops_per_thread)
  let thread_ids = Array::new(capacity=threads)
  for _ in 0..<threads {
    let thread_id = (platform.thread.spawn)(@lib.spawn_spec(10, start_arg)).unwrap()
    thread_ids.push(thread_id)
  }

  let joined_total = loop (0, 0) {
    (i, sum) =>
      if i >= thread_ids.length() {
        break sum
      } else {
        continue (
            i + 1,
            sum + @lib.thread_join_portable(platform, thread_ids[i]).unwrap(),
          )
      }
  }

  let counter = (platform.atomics.load_i32)(counter_addr).unwrap()
  let expected = threads * loops_per_thread
  expect(
    joined_total == expected,
    label + ": joined_total mismatch, expected " + expected.to_string(),
  )
  expect(
    counter == expected,
    label + ": counter mismatch, expected " + expected.to_string(),
  )
  println(
    "shared_counter(" +
    label +
    ")" +
    " counter=" +
    counter.to_string() +
    " joined_total=" +
    joined_total.to_string(),
  )
}
