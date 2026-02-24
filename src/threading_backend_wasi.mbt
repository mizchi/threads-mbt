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
fn wasi_slot_bytes() -> Int {
  65_536
}

///|
fn wasi_base_pages() -> Int {
  64
}

///|
fn wasi_max_memory_id() -> Int {
  4_095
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
fn resolve_wasi_shared_base(
  memory : SharedMemory,
  op_name : String,
) -> Result[Int, ThreadError] {
  if memory.memory_id > wasi_max_memory_id() {
    Err(
      InvalidArgument(
        op_name + ": memory_id must be <= " + wasi_max_memory_id().to_string(),
      ),
    )
  } else if memory.byte_length > wasi_slot_bytes() {
    Err(
      InvalidArgument(
        op_name + ": shared memory byte_length exceeds wasi slot size",
      ),
    )
  } else {
    let base_page = wasi_base_pages() + memory.memory_id
    let base_addr = base_page * wasi_page_bytes()
    let end_addr = base_addr + memory.byte_length
    if end_addr < base_addr {
      Err(InvalidArgument(op_name + ": shared memory address overflow"))
    } else {
      match ensure_wasi_memory_capacity(end_addr, op_name) {
        Ok(_) => Ok(base_addr)
        Err(err) => Err(err)
      }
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
      if spec.entry_id != 0 {
        Err(
          Unsupported(
            "thread.spawn: wasi backend currently supports entry_id = 0 only",
          ),
        )
      } else {
        let thread_id = wasi_thread_spawn(spec.start_arg)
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
    },
    join: fn(_thread_id : ThreadId) {
      Err(Unsupported("thread.join is not supported by wasi threads backend"))
    },
    detach: fn(_thread_id : ThreadId) { Ok(()) },
    current_thread_id: fn() {
      // WASI threads ABI passes tid to `wasi_thread_start`; this backend does
      // not wire that callback yet, so only main-thread id is exposed.
      0
    },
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
