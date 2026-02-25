///|
fn expect(condition : Bool, message : String) -> Unit {
  if condition {
    ()
  } else {
    abort(message)
  }
}

///|
pub async fn run_shared_counter_example(
  threads? : Int = 4,
  loops_per_thread? : Int = 1_000,
) -> Unit {
  let mt = @threads.threads_auto()
  let label = @threads.threads_backend_kind(mt).to_string()
  let memory_id = 700
  let memory = @threads.shared_memory(memory_id, 64).unwrap()
  let counter = @threads.atomic_i32(memory, 0).unwrap()
  (mt.atomics.store_i32)(counter, 0).unwrap()

  let start_arg = @threads.shared_start_arg_encode(memory_id, loops_per_thread).unwrap()
  let thread_ids = Array::new(capacity=threads)
  for _ in 0..<threads {
    let thread_id = @threads.threads_spawn_registered(
      mt,
      @threads.registered_entry_shared_counter_add(),
      start_arg,
    ).unwrap()
    thread_ids.push(thread_id)
  }

  let joined_total = loop (0, 0) {
    (i, sum) =>
      if i >= thread_ids.length() {
        break sum
      } else {
        continue (
            i + 1,
            sum + @threads.threads_join(mt, thread_ids[i]).unwrap(),
          )
      }
  }

  let current = (mt.atomics.load_i32)(counter).unwrap()
  let expected = threads * loops_per_thread
  expect(
    joined_total == expected,
    label + ": joined_total mismatch, expected " + expected.to_string(),
  )
  expect(
    current == expected,
    label + ": counter mismatch, expected " + expected.to_string(),
  )
  println(
    "shared_counter(" +
    label +
    ")" +
    " counter=" +
    current.to_string() +
    " joined_total=" +
    joined_total.to_string(),
  )
}
