///|
fn wasi_thread_spawn(start_arg : Int32) -> Int32 = "wasi" "thread-spawn"

///|
extern "wasm" fn wasi_memory_size_pages() -> Int32 =
  #|(func (result i32) (memory.size))

///|
extern "wasm" fn wasi_memory_grow_pages(delta_pages : Int32) -> Int32 =
  #|(func (param i32) (result i32) (memory.grow (local.get 0)))

///|
extern "wasm" fn wasi_atomic_load_i32_raw(ptr : Int32) -> Int32 =
  #|(func (param i32) (result i32) (i32.atomic.load (local.get 0)))

///|
extern "wasm" fn wasi_atomic_store_i32_raw(ptr : Int32, next : Int32) -> Int32 =
  #|(func (param i32 i32) (result i32) (i32.atomic.store (local.get 0) (local.get 1)) (i32.const 0))

///|
extern "wasm" fn wasi_atomic_add_i32_raw(ptr : Int32, delta : Int32) -> Int32 =
  #|(func (param i32 i32) (result i32) (i32.atomic.rmw.add (local.get 0) (local.get 1)))

///|
extern "wasm" fn wasi_atomic_compare_exchange_i32_raw(
  ptr : Int32,
  expect : Int32,
  next : Int32,
) -> Int32 =
  #|(func (param i32 i32 i32) (result i32) (i32.atomic.rmw.cmpxchg (local.get 0) (local.get 1) (local.get 2)))

///|
extern "wasm" fn wasi_atomic_wait_i32_raw(
  ptr : Int32,
  expect : Int32,
  timeout_ns : Int64,
) -> Int32 =
  #|(func (param i32 i32 i64) (result i32) (memory.atomic.wait32 (local.get 0) (local.get 1) (local.get 2)))

///|
extern "wasm" fn wasi_atomic_notify_raw(ptr : Int32, count : Int32) -> Int32 =
  #|(func (param i32 i32) (result i32) (memory.atomic.notify (local.get 0) (local.get 1)))

///|
fn wasi_page_bytes() -> Int32 {
  65_536
}

///|
fn wasi_runtime_meta_page() -> Int32 {
  60
}

///|
fn wasi_current_tid_ptr() -> Int32 {
  wasi_runtime_meta_page() * wasi_page_bytes()
}

///|
fn wasi_join_meta_page() -> Int32 {
  61
}

///|
fn wasi_join_meta_base_ptr() -> Int32 {
  wasi_join_meta_page() * wasi_page_bytes()
}

///|
fn wasi_join_meta_end_addr() -> Int32 {
  (wasi_join_meta_page() + 1) * wasi_page_bytes()
}

///|
fn wasi_join_entry_ptr(slot : Int32) -> Int32 {
  wasi_join_meta_base_ptr() + slot * 8
}

///|
fn wasi_join_state_running() -> Int32 {
  1
}

///|
fn wasi_join_state_done() -> Int32 {
  2
}

///|
fn wasi_join_state_consumed() -> Int32 {
  3
}

///|
fn wasi_spawn_meta_page() -> Int32 {
  63
}

///|
fn wasi_spawn_meta_counter_ptr() -> Int32 {
  wasi_spawn_meta_page() * wasi_page_bytes()
}

///|
fn wasi_spawn_meta_data_ptr(slot : Int32) -> Int32 {
  wasi_spawn_meta_counter_ptr() + 4 + slot * 8
}

///|
fn wasi_spawn_meta_end_addr() -> Int32 {
  (wasi_spawn_meta_page() + 1) * wasi_page_bytes()
}

///|
fn wasi_spawn_meta_max_slots() -> Int32 {
  (wasi_page_bytes() - 4) / 8
}

///|
fn has_wasi_spawn_meta_memory() -> Bool {
  wasi_memory_size_pages() >= wasi_spawn_meta_page() + 1
}

///|
fn wasi_allocator_meta_page() -> Int32 {
  62
}

///|
fn wasi_allocator_meta_base_ptr() -> Int32 {
  wasi_allocator_meta_page() * wasi_page_bytes()
}

///|
fn wasi_allocator_lock_ptr() -> Int32 {
  wasi_allocator_meta_base_ptr()
}

///|
fn wasi_allocator_count_ptr() -> Int32 {
  wasi_allocator_meta_base_ptr() + 4
}

///|
fn wasi_allocator_next_free_page_ptr() -> Int32 {
  wasi_allocator_meta_base_ptr() + 8
}

///|
fn wasi_allocator_entry_ptr(index : Int32) -> Int32 {
  wasi_allocator_meta_base_ptr() + 16 + index * 16
}

///|
fn wasi_allocator_max_entries() -> Int32 {
  (wasi_page_bytes() - 16) / 16
}

///|
fn wasi_allocator_meta_end_addr() -> Int32 {
  (wasi_allocator_meta_page() + 1) * wasi_page_bytes()
}

///|
fn wasi_allocator_first_data_page() -> Int32 {
  64
}

///|
fn wasi_lock_acquire(ptr : Int32) -> Unit {
  if wasi_atomic_compare_exchange_i32_raw(ptr, 0, 1) == 0 {
    ()
  } else {
    let _ = wasi_atomic_wait_i32_raw(ptr, 1, -1L)
    wasi_lock_acquire(ptr)
  }
}

///|
fn wasi_lock_release(ptr : Int32) -> Unit {
  let _ = wasi_atomic_store_i32_raw(ptr, 0)
  let _ = wasi_atomic_notify_raw(ptr, 1)
  ()
}

///|
fn ceil_div(numer : Int32, denom : Int32) -> Int32 {
  if numer <= 0 {
    0
  } else {
    (numer + denom - 1) / denom
  }
}

///|
fn ensure_wasi_memory_capacity_raw(end_addr : Int32) -> Bool {
  if end_addr <= 0 {
    false
  } else {
    let required_pages = ceil_div(end_addr, wasi_page_bytes())
    let current_pages = wasi_memory_size_pages()
    if current_pages < required_pages {
      let delta_pages = required_pages - current_pages
      wasi_memory_grow_pages(delta_pages) >= 0
    } else {
      true
    }
  }
}

///|
fn wasi_spawn_error(code : Int32) -> @types.ThreadError {
  let errno = -code
  if errno == 48 {
    @types.thread_error_resource_exhausted()
  } else {
    @types.thread_error_host_failure(
      "thread.spawn: wasi thread-spawn failed (errno=" + errno.to_string() + ")",
    )
  }
}

///|
fn is_wasi_spawn_payload_ptr(encoded_start_arg : Int32) -> Bool {
  let payload_min = wasi_spawn_meta_counter_ptr() + 4
  let payload_max = wasi_spawn_meta_end_addr()
  encoded_start_arg >= payload_min &&
  encoded_start_arg + 8 <= payload_max &&
  (encoded_start_arg - payload_min) % 8 == 0
}

///|
fn decode_wasi_spawn_slot_raw(encoded_start_arg : Int32) -> Int32 {
  if is_wasi_spawn_payload_ptr(encoded_start_arg) {
    (encoded_start_arg - (wasi_spawn_meta_counter_ptr() + 4)) / 8
  } else {
    -1
  }
}

///|
fn decode_wasi_spawn_slot(
  encoded_start_arg : Int32,
) -> Result[Int32, @types.ThreadError] {
  let slot = decode_wasi_spawn_slot_raw(encoded_start_arg)
  if slot >= 0 {
    Ok(slot)
  } else {
    Err(@types.InvalidArgument("thread.spawn: invalid encoded start argument"))
  }
}

///|
fn ensure_wasi_join_meta_capacity(
  op_name : String,
) -> Result[Unit, @types.ThreadError] {
  ensure_wasi_memory_capacity(wasi_join_meta_end_addr(), op_name)
}

///|
fn initialize_wasi_join_entry(
  encoded_start_arg : Int32,
  detached : Bool,
) -> Result[Int32, @types.ThreadError] {
  match decode_wasi_spawn_slot(encoded_start_arg) {
    Ok(slot) =>
      if slot < 0 || slot >= wasi_spawn_meta_max_slots() {
        Err(@types.InvalidArgument("thread.spawn: invalid join slot"))
      } else {
        match ensure_wasi_join_meta_capacity("thread.spawn") {
          Ok(_) => {
            let state_ptr = wasi_join_entry_ptr(slot)
            let _ = wasi_atomic_store_i32_raw(state_ptr + 4, 0)
            let _ = wasi_atomic_store_i32_raw(
              state_ptr,
              if detached {
                wasi_join_state_consumed()
              } else {
                wasi_join_state_running()
              },
            )
            Ok(slot + 1)
          }
          Err(err) => Err(err)
        }
      }
    Err(err) => Err(err)
  }
}

///|
fn clear_wasi_join_entry(thread_id : @types.ThreadId) -> Unit {
  if thread_id > 0 && thread_id <= wasi_spawn_meta_max_slots() {
    let slot = thread_id - 1
    match ensure_wasi_join_meta_capacity("thread.spawn") {
      Ok(_) => {
        let state_ptr = wasi_join_entry_ptr(slot)
        let _ = wasi_atomic_store_i32_raw(state_ptr + 4, 0)
        let _ = wasi_atomic_store_i32_raw(state_ptr, 0)
        let _ = wasi_atomic_notify_raw(state_ptr, 65_535)
        ()
      }
      Err(_) => ()
    }
  } else {
    ()
  }
}

///|
fn resolve_wasi_join_entry(
  thread_id : @types.ThreadId,
  op_name : String,
) -> Result[Int32, @types.ThreadError] {
  if thread_id <= 0 {
    Err(@types.InvalidArgument(op_name + ": thread_id must be > 0"))
  } else {
    let slot = thread_id - 1
    if slot >= wasi_spawn_meta_max_slots() {
      Err(@types.InvalidArgument(op_name + ": thread_id is out of join range"))
    } else {
      match ensure_wasi_join_meta_capacity(op_name) {
        Ok(_) => Ok(wasi_join_entry_ptr(slot))
        Err(err) => Err(err)
      }
    }
  }
}

///|
fn thread_join_state_invalid(op_name : String) -> @types.ThreadError {
  @types.InvalidArgument(op_name + ": thread is detached or already joined")
}

///|
fn wait_wasi_join_done(state_ptr : Int32) -> Result[Unit, @types.ThreadError] {
  loop 0 {
    i =>
      if i >= 1_000_000 {
        break Err(
          @types.thread_error_host_failure("thread.join: wait loop overflow"),
        )
      } else {
        let state = wasi_atomic_load_i32_raw(state_ptr)
        if state == 0 {
          break Err(@types.InvalidArgument("thread.join: thread not found"))
        } else if state == wasi_join_state_running() {
          let _ = wasi_atomic_wait_i32_raw(
            state_ptr,
            wasi_join_state_running(),
            -1L,
          )
          continue i + 1
        } else if state == wasi_join_state_done() {
          break Ok(())
        } else if state == wasi_join_state_consumed() {
          break Err(thread_join_state_invalid("thread.join"))
        } else {
          break Err(
            @types.thread_error_host_failure("thread.join: invalid join state"),
          )
        }
      }
  }
}

///|
fn encode_wasi_spawn_spec(
  spec : @types.SpawnSpec,
) -> Result[Int32, @types.ThreadError] {
  match
    ensure_wasi_memory_capacity(wasi_spawn_meta_end_addr(), "thread.spawn") {
    Ok(_) => {
      let slot = wasi_atomic_add_i32_raw(wasi_spawn_meta_counter_ptr(), 1)
      if slot < 0 || slot >= wasi_spawn_meta_max_slots() {
        Err(@types.thread_error_resource_exhausted())
      } else {
        let payload_ptr = wasi_spawn_meta_data_ptr(slot)
        let _ = wasi_atomic_store_i32_raw(payload_ptr, spec.entry_id)
        let _ = wasi_atomic_store_i32_raw(payload_ptr + 4, spec.start_arg)
        Ok(payload_ptr)
      }
    }
    Err(err) => Err(err)
  }
}

///|
pub fn wasi_thread_start_bind(
  tid : @types.ThreadId,
  encoded_start_arg : Int32,
) -> Unit {
  let required_pages = wasi_runtime_meta_page() + 1
  let current_pages = wasi_memory_size_pages()
  if current_pages < required_pages {
    let _grown_from = wasi_memory_grow_pages(required_pages - current_pages)
    ()
  } else {
    ()
  }
  if wasi_memory_size_pages() >= required_pages {
    let _stored = wasi_atomic_store_i32_raw(wasi_current_tid_ptr(), tid)
    let _ = _stored
    ()
  } else {
    ()
  }
  let _ = encoded_start_arg
}

///|
pub fn wasi_thread_start_decode_entry_id(encoded_start_arg : Int32) -> Int32 {
  if has_wasi_spawn_meta_memory() &&
    is_wasi_spawn_payload_ptr(encoded_start_arg) {
    wasi_atomic_load_i32_raw(encoded_start_arg)
  } else {
    0
  }
}

///|
pub fn wasi_thread_start_decode_start_arg(encoded_start_arg : Int32) -> Int32 {
  if has_wasi_spawn_meta_memory() &&
    is_wasi_spawn_payload_ptr(encoded_start_arg) {
    wasi_atomic_load_i32_raw(encoded_start_arg + 4)
  } else {
    encoded_start_arg
  }
}

///|
pub fn wasi_thread_start_dispatch_i32(
  tid : @types.ThreadId,
  encoded_start_arg : Int32,
  dispatch : (@types.EntryId, @types.StartArg) -> Int32,
) -> Int32 {
  wasi_thread_start_bind(tid, encoded_start_arg)
  let entry_id = wasi_thread_start_decode_entry_id(encoded_start_arg)
  let start_arg = wasi_thread_start_decode_start_arg(encoded_start_arg)
  let result = dispatch(entry_id, start_arg)
  wasi_thread_complete(encoded_start_arg, result)
  result
}

///|
pub fn wasi_current_thread_id() -> Int32 {
  if wasi_memory_size_pages() >= wasi_runtime_meta_page() + 1 {
    wasi_atomic_load_i32_raw(wasi_current_tid_ptr())
  } else {
    0
  }
}

///|
pub fn wasi_thread_complete(encoded_start_arg : Int32, result : Int32) -> Unit {
  let slot = decode_wasi_spawn_slot_raw(encoded_start_arg)
  if slot < 0 || slot >= wasi_spawn_meta_max_slots() {
    ()
  } else if !ensure_wasi_memory_capacity_raw(wasi_join_meta_end_addr()) {
    ()
  } else {
    let state_ptr = wasi_join_entry_ptr(slot)
    let state = wasi_atomic_load_i32_raw(state_ptr)
    if state == wasi_join_state_running() {
      let _ = wasi_atomic_store_i32_raw(state_ptr + 4, result)
      let _ = wasi_atomic_store_i32_raw(state_ptr, wasi_join_state_done())
      let _ = wasi_atomic_notify_raw(state_ptr, 65_535)
      ()
    } else {
      ()
    }
  }
}

///|
fn ensure_wasi_memory_capacity(
  end_addr : Int32,
  op_name : String,
) -> Result[Unit, @types.ThreadError] {
  if end_addr <= 0 {
    Err(@types.InvalidArgument(op_name + ": invalid shared memory end address"))
  } else {
    let required_pages = ceil_div(end_addr, wasi_page_bytes())
    let current_pages = wasi_memory_size_pages()
    if current_pages < required_pages {
      let delta_pages = required_pages - current_pages
      let grown_from = wasi_memory_grow_pages(delta_pages)
      if grown_from < 0 {
        Err(@types.thread_error_resource_exhausted())
      } else {
        Ok(())
      }
    } else {
      Ok(())
    }
  }
}

///|
fn ensure_wasi_allocator_initialized_locked() -> Unit {
  if wasi_atomic_load_i32_raw(wasi_allocator_next_free_page_ptr()) == 0 {
    let _ = wasi_atomic_store_i32_raw(
      wasi_allocator_next_free_page_ptr(),
      wasi_allocator_first_data_page(),
    )
    ()
  } else {
    ()
  }
}

///|
fn resolve_wasi_shared_base_locked(
  memory : @types.SharedMemory,
  op_name : String,
) -> Result[Int32, @types.ThreadError] {
  ensure_wasi_allocator_initialized_locked()

  let count = wasi_atomic_load_i32_raw(wasi_allocator_count_ptr())
  let found_entry_ptr = loop 0 {
    i =>
      if i >= count {
        break None
      } else {
        let entry_ptr = wasi_allocator_entry_ptr(i)
        if wasi_atomic_load_i32_raw(entry_ptr) == memory.memory_id {
          break Some(entry_ptr)
        } else {
          continue i + 1
        }
      }
  }

  match found_entry_ptr {
    Some(entry_ptr) => {
      let existing_byte_length = wasi_atomic_load_i32_raw(entry_ptr + 8)
      if existing_byte_length != memory.byte_length {
        Err(
          @types.InvalidArgument(
            op_name + ": shared memory byte_length mismatch for memory_id",
          ),
        )
      } else {
        Ok(wasi_atomic_load_i32_raw(entry_ptr + 4) * wasi_page_bytes())
      }
    }
    None =>
      if count >= wasi_allocator_max_entries() {
        Err(@types.thread_error_resource_exhausted())
      } else {
        let page_count = ceil_div(memory.byte_length, wasi_page_bytes())
        if page_count <= 0 {
          Err(
            @types.InvalidArgument(
              op_name + ": invalid shared memory page count",
            ),
          )
        } else {
          let base_page = wasi_atomic_load_i32_raw(
            wasi_allocator_next_free_page_ptr(),
          )
          let end_page = base_page + page_count
          if end_page <= base_page {
            Err(
              @types.InvalidArgument(op_name + ": shared memory page overflow"),
            )
          } else {
            let end_addr = end_page * wasi_page_bytes()
            match ensure_wasi_memory_capacity(end_addr, op_name) {
              Ok(_) => {
                let new_entry_ptr = wasi_allocator_entry_ptr(count)
                let _ = wasi_atomic_store_i32_raw(
                  new_entry_ptr,
                  memory.memory_id,
                )
                let _ = wasi_atomic_store_i32_raw(new_entry_ptr + 4, base_page)
                let _ = wasi_atomic_store_i32_raw(
                  new_entry_ptr + 8,
                  memory.byte_length,
                )
                let _ = wasi_atomic_store_i32_raw(
                  new_entry_ptr + 12,
                  page_count,
                )
                let _ = wasi_atomic_store_i32_raw(
                  wasi_allocator_count_ptr(),
                  count + 1,
                )
                let _ = wasi_atomic_store_i32_raw(
                  wasi_allocator_next_free_page_ptr(),
                  end_page,
                )
                Ok(base_page * wasi_page_bytes())
              }
              Err(err) => Err(err)
            }
          }
        }
      }
  }
}

///|
fn resolve_wasi_shared_base(
  memory : @types.SharedMemory,
  op_name : String,
) -> Result[Int32, @types.ThreadError] {
  if memory.memory_id < 0 {
    Err(@types.InvalidArgument(op_name + ": memory_id must be >= 0"))
  } else if memory.byte_length <= 0 {
    Err(
      @types.InvalidArgument(
        op_name + ": shared memory byte_length must be > 0",
      ),
    )
  } else {
    match ensure_wasi_memory_capacity(wasi_allocator_meta_end_addr(), op_name) {
      Ok(_) => {
        wasi_lock_acquire(wasi_allocator_lock_ptr())
        let resolved = resolve_wasi_shared_base_locked(memory, op_name)
        wasi_lock_release(wasi_allocator_lock_ptr())
        resolved
      }
      Err(err) => Err(err)
    }
  }
}

///|
fn resolve_wasi_i32_ptr(
  addr : @types.AtomicI32Ref,
  op_name : String,
) -> Result[Int32, @types.ThreadError] {
  match resolve_wasi_shared_base(addr.memory, op_name) {
    Ok(base_addr) => Ok(base_addr + addr.offset)
    Err(err) => Err(err)
  }
}

///|
fn decode_wait_result_wasi(
  code : Int32,
) -> Result[@types.WaitResult, @types.ThreadError] {
  match code {
    0 => Ok(@types.wait_ok())
    1 => Ok(@types.wait_not_equal())
    2 => Ok(@types.wait_timed_out())
    _ =>
      Err(
        @types.thread_error_host_failure(
          "atomic.wait_i32: wasi backend returned invalid wait result",
        ),
      )
  }
}

///|
fn thread_ops_wasi_threads() -> @types.ThreadOps {
  {
    spawn: fn(spec : @types.SpawnSpec) {
      match encode_wasi_spawn_spec(spec) {
        Ok(encoded_start_arg) =>
          match
            initialize_wasi_join_entry(encoded_start_arg, spec.options.detached) {
            Ok(pseudo_thread_id) => {
              let host_thread_id = wasi_thread_spawn(encoded_start_arg)
              if host_thread_id > 0 {
                Ok(pseudo_thread_id)
              } else if host_thread_id < 0 {
                clear_wasi_join_entry(pseudo_thread_id)
                Err(wasi_spawn_error(host_thread_id))
              } else {
                clear_wasi_join_entry(pseudo_thread_id)
                Err(
                  @types.thread_error_host_failure(
                    "thread.spawn: wasi thread-spawn returned invalid thread id 0",
                  ),
                )
              }
            }
            Err(err) => Err(err)
          }
        Err(err) => Err(err)
      }
    },
    join: fn(thread_id : @types.ThreadId) {
      match resolve_wasi_join_entry(thread_id, "thread.join") {
        Ok(state_ptr) =>
          match wait_wasi_join_done(state_ptr) {
            Ok(_) => {
              let result = wasi_atomic_load_i32_raw(state_ptr + 4)
              let consumed = loop 0 {
                i =>
                  if i >= 1024 {
                    break Err(
                      @types.thread_error_host_failure(
                        "thread.join: failed to mark join state consumed",
                      ),
                    )
                  } else {
                    let prev = wasi_atomic_compare_exchange_i32_raw(
                      state_ptr,
                      wasi_join_state_done(),
                      wasi_join_state_consumed(),
                    )
                    if prev == wasi_join_state_done() {
                      break Ok(())
                    } else if prev == wasi_join_state_consumed() {
                      break Err(thread_join_state_invalid("thread.join"))
                    } else if prev == wasi_join_state_running() {
                      let _ = wasi_atomic_wait_i32_raw(
                        state_ptr,
                        wasi_join_state_running(),
                        -1L,
                      )
                      continue i + 1
                    } else if prev == 0 {
                      break Err(
                        @types.InvalidArgument("thread.join: thread not found"),
                      )
                    } else {
                      break Err(
                        @types.thread_error_host_failure(
                          "thread.join: invalid join state",
                        ),
                      )
                    }
                  }
              }
              match consumed {
                Ok(_) => Ok(result)
                Err(err) => Err(err)
              }
            }
            Err(err) => Err(err)
          }
        Err(err) => Err(err)
      }
    },
    try_join: fn(thread_id : @types.ThreadId) {
      match resolve_wasi_join_entry(thread_id, "thread.try_join") {
        Ok(state_ptr) =>
          match wait_wasi_join_done(state_ptr) {
            Ok(_) => {
              let result = wasi_atomic_load_i32_raw(state_ptr + 4)
              let consumed = loop 0 {
                i =>
                  if i >= 1024 {
                    break Err(
                      @types.thread_error_host_failure(
                        "thread.try_join: failed to mark join state consumed",
                      ),
                    )
                  } else {
                    let prev = wasi_atomic_compare_exchange_i32_raw(
                      state_ptr,
                      wasi_join_state_done(),
                      wasi_join_state_consumed(),
                    )
                    if prev == wasi_join_state_done() {
                      break Ok(())
                    } else if prev == wasi_join_state_consumed() {
                      break Err(thread_join_state_invalid("thread.try_join"))
                    } else if prev == wasi_join_state_running() {
                      let _ = wasi_atomic_wait_i32_raw(
                        state_ptr,
                        wasi_join_state_running(),
                        -1L,
                      )
                      continue i + 1
                    } else if prev == 0 {
                      break Err(
                        @types.InvalidArgument(
                          "thread.try_join: thread not found",
                        ),
                      )
                    } else {
                      break Err(
                        @types.thread_error_host_failure(
                          "thread.try_join: invalid join state",
                        ),
                      )
                    }
                  }
              }
              match consumed {
                Ok(_) => Ok(Some(result))
                Err(err) => Err(err)
              }
            }
            Err(err) => Err(err)
          }
        Err(err) => Err(err)
      }
    },
    detach: fn(thread_id : @types.ThreadId) {
      match resolve_wasi_join_entry(thread_id, "thread.detach") {
        Ok(state_ptr) => {
          let detached = loop 0 {
            i =>
              if i >= 1024 {
                break Err(
                  @types.thread_error_host_failure(
                    "thread.detach: failed to mark detach state",
                  ),
                )
              } else {
                let state = wasi_atomic_load_i32_raw(state_ptr)
                if state == 0 {
                  break Err(
                    @types.InvalidArgument("thread.detach: thread not found"),
                  )
                } else if state == wasi_join_state_consumed() {
                  break Err(
                    @types.InvalidArgument(
                      "thread.detach: thread is already detached or joined",
                    ),
                  )
                } else if state == wasi_join_state_running() ||
                  state == wasi_join_state_done() {
                  let prev = wasi_atomic_compare_exchange_i32_raw(
                    state_ptr,
                    state,
                    wasi_join_state_consumed(),
                  )
                  if prev == state {
                    let _ = wasi_atomic_notify_raw(state_ptr, 65_535)
                    break Ok(())
                  } else {
                    continue i + 1
                  }
                } else {
                  break Err(
                    @types.thread_error_host_failure(
                      "thread.detach: invalid join state",
                    ),
                  )
                }
              }
          }
          detached
        }
        Err(err) => Err(err)
      }
    },
    current_thread_id: fn() { wasi_current_thread_id() },
  }
}

///|
fn atomic_ops_wasi_threads() -> @types.AtomicOps {
  {
    load_i32: fn(addr : @types.AtomicI32Ref) {
      match resolve_wasi_i32_ptr(addr, "atomic.load_i32") {
        Ok(ptr) => Ok(wasi_atomic_load_i32_raw(ptr))
        Err(err) => Err(err)
      }
    },
    store_i32: fn(addr : @types.AtomicI32Ref, next : Int32) {
      match resolve_wasi_i32_ptr(addr, "atomic.store_i32") {
        Ok(ptr) => {
          let _ = wasi_atomic_store_i32_raw(ptr, next)
          Ok(())
        }
        Err(err) => Err(err)
      }
    },
    add_i32: fn(addr : @types.AtomicI32Ref, delta : Int32) {
      match resolve_wasi_i32_ptr(addr, "atomic.add_i32") {
        Ok(ptr) => Ok(wasi_atomic_add_i32_raw(ptr, delta))
        Err(err) => Err(err)
      }
    },
    compare_exchange_i32: fn(
      addr : @types.AtomicI32Ref,
      expect : Int32,
      next : Int32,
    ) {
      match resolve_wasi_i32_ptr(addr, "atomic.compare_exchange_i32") {
        Ok(ptr) => Ok(wasi_atomic_compare_exchange_i32_raw(ptr, expect, next))
        Err(err) => Err(err)
      }
    },
    wait_i32: fn(
      addr : @types.AtomicI32Ref,
      expect : Int32,
      timeout_ns : Int64?,
    ) {
      let raw_timeout = match timeout_ns {
        Some(value) => value
        None => -1L
      }
      match resolve_wasi_i32_ptr(addr, "atomic.wait_i32") {
        Ok(ptr) =>
          decode_wait_result_wasi(
            wasi_atomic_wait_i32_raw(ptr, expect, raw_timeout),
          )
        Err(err) => Err(err)
      }
    },
    notify_one_i32: fn(addr : @types.AtomicI32Ref) {
      match resolve_wasi_i32_ptr(addr, "atomic.notify_one_i32") {
        Ok(ptr) => Ok(wasi_atomic_notify_raw(ptr, 1))
        Err(err) => Err(err)
      }
    },
    notify_all_i32: fn(addr : @types.AtomicI32Ref) {
      match resolve_wasi_i32_ptr(addr, "atomic.notify_all_i32") {
        Ok(ptr) => Ok(wasi_atomic_notify_raw(ptr, 65_535))
        Err(err) => Err(err)
      }
    },
  }
}

///|
fn wasi_mutex_lock(ptr : Int32) -> Unit {
  if wasi_atomic_compare_exchange_i32_raw(ptr, 0, 1) == 0 {
    ()
  } else {
    let _ = wasi_atomic_wait_i32_raw(ptr, 1, -1L)
    wasi_mutex_lock(ptr)
  }
}

///|
fn mutex_ops_wasi_threads() -> @types.MutexOps {
  {
    lock: fn(mutex : @types.MutexRef) {
      match resolve_wasi_i32_ptr(mutex.state, "mutex.lock") {
        Ok(ptr) => {
          wasi_mutex_lock(ptr)
          Ok(())
        }
        Err(err) => Err(err)
      }
    },
    try_lock: fn(mutex : @types.MutexRef) {
      match resolve_wasi_i32_ptr(mutex.state, "mutex.try_lock") {
        Ok(ptr) => Ok(wasi_atomic_compare_exchange_i32_raw(ptr, 0, 1) == 0)
        Err(err) => Err(err)
      }
    },
    unlock: fn(mutex : @types.MutexRef) {
      match resolve_wasi_i32_ptr(mutex.state, "mutex.unlock") {
        Ok(ptr) => {
          let _ = wasi_atomic_store_i32_raw(ptr, 0)
          let _ = wasi_atomic_notify_raw(ptr, 1)
          Ok(())
        }
        Err(err) => Err(err)
      }
    },
  }
}

///|
pub fn multithread_platform_wasi_threads() -> @types.MultithreadPlatform {
  @types.multithread_platform(
    @types.backend_wasi_threads(),
    thread_ops_wasi_threads(),
    atomic_ops_wasi_threads(),
    mutex_ops_wasi_threads(),
    capabilities=@types.wasi_threads_capabilities(),
  )
}
