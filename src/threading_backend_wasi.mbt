///|
fn wasi_thread_spawn(start_arg : Int) -> Int = "wasi" "thread-spawn"

///|
extern "wasm" fn wasi_memory_size_pages() -> Int =
  #|(func (result i32) (memory.size))

///|
extern "wasm" fn wasi_memory_grow_pages(delta_pages : Int) -> Int =
  #|(func (param i32) (result i32) (memory.grow (local.get 0)))

///|
extern "wasm" fn wasi_atomic_load_i32_raw(ptr : Int) -> Int =
  #|(func (param i32) (result i32) (i32.atomic.load (local.get 0)))

///|
extern "wasm" fn wasi_atomic_store_i32_raw(ptr : Int, next : Int) -> Int =
  #|(func (param i32 i32) (result i32) (i32.atomic.store (local.get 0) (local.get 1)) (i32.const 0))

///|
extern "wasm" fn wasi_atomic_add_i32_raw(ptr : Int, delta : Int) -> Int =
  #|(func (param i32 i32) (result i32) (i32.atomic.rmw.add (local.get 0) (local.get 1)))

///|
extern "wasm" fn wasi_atomic_compare_exchange_i32_raw(
  ptr : Int,
  expect : Int,
  next : Int,
) -> Int =
  #|(func (param i32 i32 i32) (result i32) (i32.atomic.rmw.cmpxchg (local.get 0) (local.get 1) (local.get 2)))

///|
extern "wasm" fn wasi_atomic_wait_i32_raw(
  ptr : Int,
  expect : Int,
  timeout_ns : Int64,
) -> Int =
  #|(func (param i32 i32 i64) (result i32) (memory.atomic.wait32 (local.get 0) (local.get 1) (local.get 2)))

///|
extern "wasm" fn wasi_atomic_notify_raw(ptr : Int, count : Int) -> Int =
  #|(func (param i32 i32) (result i32) (memory.atomic.notify (local.get 0) (local.get 1)))

///|
fn wasi_page_bytes() -> Int {
  65_536
}

///|
fn wasi_runtime_meta_page() -> Int {
  61
}

///|
fn wasi_current_tid_ptr() -> Int {
  wasi_runtime_meta_page() * wasi_page_bytes()
}

///|
fn wasi_spawn_meta_page() -> Int {
  63
}

///|
fn wasi_spawn_meta_counter_ptr() -> Int {
  wasi_spawn_meta_page() * wasi_page_bytes()
}

///|
fn wasi_spawn_meta_data_ptr(slot : Int) -> Int {
  wasi_spawn_meta_counter_ptr() + 4 + slot * 8
}

///|
fn wasi_spawn_meta_end_addr() -> Int {
  (wasi_spawn_meta_page() + 1) * wasi_page_bytes()
}

///|
fn wasi_spawn_meta_max_slots() -> Int {
  (wasi_page_bytes() - 4) / 8
}

///|
fn has_wasi_spawn_meta_memory() -> Bool {
  wasi_memory_size_pages() >= wasi_spawn_meta_page() + 1
}

///|
fn wasi_allocator_meta_page() -> Int {
  62
}

///|
fn wasi_allocator_meta_base_ptr() -> Int {
  wasi_allocator_meta_page() * wasi_page_bytes()
}

///|
fn wasi_allocator_lock_ptr() -> Int {
  wasi_allocator_meta_base_ptr()
}

///|
fn wasi_allocator_count_ptr() -> Int {
  wasi_allocator_meta_base_ptr() + 4
}

///|
fn wasi_allocator_next_free_page_ptr() -> Int {
  wasi_allocator_meta_base_ptr() + 8
}

///|
fn wasi_allocator_entry_ptr(index : Int) -> Int {
  wasi_allocator_meta_base_ptr() + 16 + index * 16
}

///|
fn wasi_allocator_max_entries() -> Int {
  (wasi_page_bytes() - 16) / 16
}

///|
fn wasi_allocator_meta_end_addr() -> Int {
  (wasi_allocator_meta_page() + 1) * wasi_page_bytes()
}

///|
fn wasi_allocator_first_data_page() -> Int {
  64
}

///|
fn wasi_lock_acquire(ptr : Int) -> Unit {
  if wasi_atomic_compare_exchange_i32_raw(ptr, 0, 1) == 0 {
    ()
  } else {
    let _ = wasi_atomic_wait_i32_raw(ptr, 1, -1L)
    wasi_lock_acquire(ptr)
  }
}

///|
fn wasi_lock_release(ptr : Int) -> Unit {
  let _ = wasi_atomic_store_i32_raw(ptr, 0)
  let _ = wasi_atomic_notify_raw(ptr, 1)
  ()
}

///|
fn ceil_div(numer : Int, denom : Int) -> Int {
  if numer <= 0 {
    0
  } else {
    (numer + denom - 1) / denom
  }
}

///|
fn wasi_spawn_error(code : Int) -> ThreadError {
  let errno = -code
  if errno == 48 {
    thread_error_resource_exhausted()
  } else {
    thread_error_host_failure(
      "thread.spawn: wasi thread-spawn failed (errno=" + errno.to_string() + ")",
    )
  }
}

///|
fn is_wasi_spawn_payload_ptr(encoded_start_arg : Int) -> Bool {
  let payload_min = wasi_spawn_meta_counter_ptr() + 4
  let payload_max = wasi_spawn_meta_end_addr()
  encoded_start_arg >= payload_min &&
  encoded_start_arg + 8 <= payload_max &&
  (encoded_start_arg - payload_min) % 8 == 0
}

///|
fn encode_wasi_spawn_spec(spec : SpawnSpec) -> Result[Int, ThreadError] {
  match
    ensure_wasi_memory_capacity(wasi_spawn_meta_end_addr(), "thread.spawn") {
    Ok(_) => {
      let slot = wasi_atomic_add_i32_raw(wasi_spawn_meta_counter_ptr(), 1)
      if slot < 0 || slot >= wasi_spawn_meta_max_slots() {
        Err(thread_error_resource_exhausted())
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
pub fn wasi_thread_start_bind(tid : ThreadId, encoded_start_arg : Int) -> Unit {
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
pub fn wasi_thread_start_decode_entry_id(encoded_start_arg : Int) -> Int {
  if has_wasi_spawn_meta_memory() &&
    is_wasi_spawn_payload_ptr(encoded_start_arg) {
    wasi_atomic_load_i32_raw(encoded_start_arg)
  } else {
    0
  }
}

///|
pub fn wasi_thread_start_decode_start_arg(encoded_start_arg : Int) -> Int {
  if has_wasi_spawn_meta_memory() &&
    is_wasi_spawn_payload_ptr(encoded_start_arg) {
    wasi_atomic_load_i32_raw(encoded_start_arg + 4)
  } else {
    encoded_start_arg
  }
}

///|
pub fn wasi_current_thread_id() -> Int {
  if wasi_memory_size_pages() >= wasi_runtime_meta_page() + 1 {
    wasi_atomic_load_i32_raw(wasi_current_tid_ptr())
  } else {
    0
  }
}

///|
fn ensure_wasi_memory_capacity(
  end_addr : Int,
  op_name : String,
) -> Result[Unit, ThreadError] {
  if end_addr <= 0 {
    Err(InvalidArgument(op_name + ": invalid shared memory end address"))
  } else {
    let required_pages = ceil_div(end_addr, wasi_page_bytes())
    let current_pages = wasi_memory_size_pages()
    if current_pages < required_pages {
      let delta_pages = required_pages - current_pages
      let grown_from = wasi_memory_grow_pages(delta_pages)
      if grown_from < 0 {
        Err(thread_error_resource_exhausted())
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
  memory : SharedMemory,
  op_name : String,
) -> Result[Int, ThreadError] {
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
          InvalidArgument(
            op_name + ": shared memory byte_length mismatch for memory_id",
          ),
        )
      } else {
        Ok(wasi_atomic_load_i32_raw(entry_ptr + 4) * wasi_page_bytes())
      }
    }
    None =>
      if count >= wasi_allocator_max_entries() {
        Err(thread_error_resource_exhausted())
      } else {
        let page_count = ceil_div(memory.byte_length, wasi_page_bytes())
        if page_count <= 0 {
          Err(InvalidArgument(op_name + ": invalid shared memory page count"))
        } else {
          let base_page = wasi_atomic_load_i32_raw(
            wasi_allocator_next_free_page_ptr(),
          )
          let end_page = base_page + page_count
          if end_page <= base_page {
            Err(InvalidArgument(op_name + ": shared memory page overflow"))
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
  memory : SharedMemory,
  op_name : String,
) -> Result[Int, ThreadError] {
  if memory.memory_id < 0 {
    Err(InvalidArgument(op_name + ": memory_id must be >= 0"))
  } else if memory.byte_length <= 0 {
    Err(InvalidArgument(op_name + ": shared memory byte_length must be > 0"))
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
  addr : AtomicI32Ref,
  op_name : String,
) -> Result[Int, ThreadError] {
  match resolve_wasi_shared_base(addr.memory, op_name) {
    Ok(base_addr) => Ok(base_addr + addr.offset)
    Err(err) => Err(err)
  }
}

///|
fn decode_wait_result_wasi(code : Int) -> Result[WaitResult, ThreadError] {
  match code {
    0 => Ok(wait_ok())
    1 => Ok(wait_not_equal())
    2 => Ok(wait_timed_out())
    _ =>
      Err(
        thread_error_host_failure(
          "atomic.wait_i32: wasi backend returned invalid wait result",
        ),
      )
  }
}

///|
fn thread_ops_wasi_threads() -> ThreadOps {
  {
    spawn: fn(spec : SpawnSpec) {
      match encode_wasi_spawn_spec(spec) {
        Ok(encoded_start_arg) => {
          let thread_id = wasi_thread_spawn(encoded_start_arg)
          if thread_id > 0 {
            Ok(thread_id)
          } else if thread_id < 0 {
            Err(wasi_spawn_error(thread_id))
          } else {
            Err(
              thread_error_host_failure(
                "thread.spawn: wasi thread-spawn returned invalid thread id 0",
              ),
            )
          }
        }
        Err(err) => Err(err)
      }
    },
    join: fn(_thread_id : ThreadId) {
      Err(Unsupported("thread.join is not supported by wasi threads backend"))
    },
    detach: fn(_thread_id : ThreadId) { Ok(()) },
    current_thread_id: fn() { wasi_current_thread_id() },
  }
}

///|
fn atomic_ops_wasi_threads() -> AtomicOps {
  {
    load_i32: fn(addr : AtomicI32Ref) {
      match resolve_wasi_i32_ptr(addr, "atomic.load_i32") {
        Ok(ptr) => Ok(wasi_atomic_load_i32_raw(ptr))
        Err(err) => Err(err)
      }
    },
    store_i32: fn(addr : AtomicI32Ref, next : Int) {
      match resolve_wasi_i32_ptr(addr, "atomic.store_i32") {
        Ok(ptr) => {
          let _ = wasi_atomic_store_i32_raw(ptr, next)
          Ok(())
        }
        Err(err) => Err(err)
      }
    },
    add_i32: fn(addr : AtomicI32Ref, delta : Int) {
      match resolve_wasi_i32_ptr(addr, "atomic.add_i32") {
        Ok(ptr) => Ok(wasi_atomic_add_i32_raw(ptr, delta))
        Err(err) => Err(err)
      }
    },
    compare_exchange_i32: fn(addr : AtomicI32Ref, expect : Int, next : Int) {
      match resolve_wasi_i32_ptr(addr, "atomic.compare_exchange_i32") {
        Ok(ptr) => Ok(wasi_atomic_compare_exchange_i32_raw(ptr, expect, next))
        Err(err) => Err(err)
      }
    },
    wait_i32: fn(addr : AtomicI32Ref, expect : Int, timeout_ns : Int64?) {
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
    notify_one_i32: fn(addr : AtomicI32Ref) {
      match resolve_wasi_i32_ptr(addr, "atomic.notify_one_i32") {
        Ok(ptr) => Ok(wasi_atomic_notify_raw(ptr, 1))
        Err(err) => Err(err)
      }
    },
    notify_all_i32: fn(addr : AtomicI32Ref) {
      match resolve_wasi_i32_ptr(addr, "atomic.notify_all_i32") {
        Ok(ptr) => Ok(wasi_atomic_notify_raw(ptr, 65_535))
        Err(err) => Err(err)
      }
    },
  }
}

///|
fn wasi_mutex_lock(ptr : Int) -> Unit {
  if wasi_atomic_compare_exchange_i32_raw(ptr, 0, 1) == 0 {
    ()
  } else {
    let _ = wasi_atomic_wait_i32_raw(ptr, 1, -1L)
    wasi_mutex_lock(ptr)
  }
}

///|
fn mutex_ops_wasi_threads() -> MutexOps {
  {
    lock: fn(mutex : MutexRef) {
      match resolve_wasi_i32_ptr(mutex.state, "mutex.lock") {
        Ok(ptr) => {
          wasi_mutex_lock(ptr)
          Ok(())
        }
        Err(err) => Err(err)
      }
    },
    try_lock: fn(mutex : MutexRef) {
      match resolve_wasi_i32_ptr(mutex.state, "mutex.try_lock") {
        Ok(ptr) => Ok(wasi_atomic_compare_exchange_i32_raw(ptr, 0, 1) == 0)
        Err(err) => Err(err)
      }
    },
    unlock: fn(mutex : MutexRef) {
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
pub fn multithread_platform_wasi_threads() -> MultithreadPlatform {
  multithread_platform(
    backend_wasi_threads(),
    thread_ops_wasi_threads(),
    atomic_ops_wasi_threads(),
    mutex_ops_wasi_threads(),
    capabilities=wasi_threads_capabilities(),
  )
}
