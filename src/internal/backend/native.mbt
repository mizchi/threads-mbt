///|
extern "C" fn atomics_native_error_clear() -> Unit = "atomics_native_error_clear"

///|
extern "C" fn atomics_native_error_code() -> Int32 = "atomics_native_error_code"

///|
extern "C" fn atomics_native_spawn(
  entry_id : Int32,
  start_arg : Int32,
) -> Int32 = "atomics_native_spawn"

///|
extern "C" fn atomics_native_join(thread_id : Int32) -> Int32 = "atomics_native_join"

///|
extern "C" fn atomics_native_detach(thread_id : Int32) -> Int32 = "atomics_native_detach"

///|
extern "C" fn atomics_native_current_thread_id() -> Int32 = "atomics_native_current_thread_id"

///|
extern "C" fn atomics_native_load_i32(
  memory_id : Int32,
  byte_length : Int32,
  offset : Int32,
) -> Int32 = "atomics_native_load_i32"

///|
extern "C" fn atomics_native_store_i32(
  memory_id : Int32,
  byte_length : Int32,
  offset : Int32,
  value : Int32,
) -> Int32 = "atomics_native_store_i32"

///|
extern "C" fn atomics_native_add_i32(
  memory_id : Int32,
  byte_length : Int32,
  offset : Int32,
  delta : Int32,
) -> Int32 = "atomics_native_add_i32"

///|
extern "C" fn atomics_native_compare_exchange_i32(
  memory_id : Int32,
  byte_length : Int32,
  offset : Int32,
  expect : Int32,
  next : Int32,
) -> Int32 = "atomics_native_compare_exchange_i32"

///|
extern "C" fn atomics_native_wait_i32(
  memory_id : Int32,
  byte_length : Int32,
  offset : Int32,
  expect : Int32,
  timeout_ns : Int64,
) -> Int32 = "atomics_native_wait_i32"

///|
extern "C" fn atomics_native_notify_one_i32(
  memory_id : Int32,
  byte_length : Int32,
  offset : Int32,
) -> Int32 = "atomics_native_notify_one_i32"

///|
extern "C" fn atomics_native_notify_all_i32(
  memory_id : Int32,
  byte_length : Int32,
  offset : Int32,
) -> Int32 = "atomics_native_notify_all_i32"

///|
extern "C" fn atomics_native_mutex_lock(
  memory_id : Int32,
  byte_length : Int32,
  offset : Int32,
) -> Int32 = "atomics_native_mutex_lock"

///|
extern "C" fn atomics_native_mutex_try_lock(
  memory_id : Int32,
  byte_length : Int32,
  offset : Int32,
) -> Int32 = "atomics_native_mutex_try_lock"

///|
extern "C" fn atomics_native_mutex_unlock(
  memory_id : Int32,
  byte_length : Int32,
  offset : Int32,
) -> Int32 = "atomics_native_mutex_unlock"

///|
fn native_error(op_name : String, code : Int32) -> @types.ThreadError {
  match code {
    101 => @types.InvalidArgument(op_name + ": invalid memory id")
    102 => @types.InvalidArgument(op_name + ": invalid shared memory size")
    103 => @types.InvalidArgument(op_name + ": invalid atomic offset")
    104 => @types.thread_error_resource_exhausted()
    105 => @types.thread_error_resource_exhausted()
    206 => @types.thread_error_resource_exhausted()
    _ =>
      @types.thread_error_host_failure(
        op_name + ": native call failed (code=" + code.to_string() + ")",
      )
  }
}

///|
fn[T] run_native_value(
  op_name : String,
  run : () -> T,
) -> Result[T, @types.ThreadError] {
  atomics_native_error_clear()
  let out = run()
  let code = atomics_native_error_code()
  if code == 0 {
    Ok(out)
  } else {
    Err(native_error(op_name, code))
  }
}

///|
fn run_native_unit(
  op_name : String,
  run : () -> Int32,
) -> Result[Unit, @types.ThreadError] {
  match run_native_value(op_name, run) {
    Ok(_) => Ok(())
    Err(err) => Err(err)
  }
}

///|
fn run_native_bool(
  op_name : String,
  run : () -> Int32,
) -> Result[Bool, @types.ThreadError] {
  match run_native_value(op_name, run) {
    Ok(value) => Ok(value != 0)
    Err(err) => Err(err)
  }
}

///|
fn decode_wait_result(
  code : Int32,
) -> Result[@types.WaitResult, @types.ThreadError] {
  match code {
    0 => Ok(@types.wait_ok())
    1 => Ok(@types.wait_not_equal())
    2 => Ok(@types.wait_timed_out())
    _ =>
      Err(
        @types.thread_error_host_failure("atomic.wait_i32: invalid wait result"),
      )
  }
}

///|
fn thread_ops_native_c() -> @types.ThreadOps {
  {
    spawn: fn(spec : @types.SpawnSpec) {
      match
        run_native_value("thread.spawn", fn() {
          atomics_native_spawn(spec.entry_id, spec.start_arg)
        }) {
        Ok(thread_id) =>
          if spec.options.detached {
            match
              run_native_unit("thread.detach", fn() {
                atomics_native_detach(thread_id)
              }) {
              Ok(_) => Ok(thread_id)
              Err(err) => Err(err)
            }
          } else {
            Ok(thread_id)
          }
        Err(err) => Err(err)
      }
    },
    join: fn(thread_id : @types.ThreadId) {
      run_native_value("thread.join", fn() { atomics_native_join(thread_id) })
    },
    try_join: fn(thread_id : @types.ThreadId) {
      match
        run_native_value("thread.try_join", fn() {
          atomics_native_join(thread_id)
        }) {
        Ok(value) => Ok(Some(value))
        Err(err) => Err(err)
      }
    },
    detach: fn(thread_id : @types.ThreadId) {
      run_native_unit("thread.detach", fn() { atomics_native_detach(thread_id) })
    },
    current_thread_id: fn() { atomics_native_current_thread_id() },
  }
}

///|
fn atomic_ops_native_c() -> @types.AtomicOps {
  {
    load_i32: fn(addr : @types.AtomicI32Ref) {
      run_native_value("atomic.load_i32", fn() {
        atomics_native_load_i32(
          addr.memory.memory_id,
          addr.memory.byte_length,
          addr.offset,
        )
      })
    },
    store_i32: fn(addr : @types.AtomicI32Ref, next : Int32) {
      run_native_unit("atomic.store_i32", fn() {
        atomics_native_store_i32(
          addr.memory.memory_id,
          addr.memory.byte_length,
          addr.offset,
          next,
        )
      })
    },
    add_i32: fn(addr : @types.AtomicI32Ref, delta : Int32) {
      run_native_value("atomic.add_i32", fn() {
        atomics_native_add_i32(
          addr.memory.memory_id,
          addr.memory.byte_length,
          addr.offset,
          delta,
        )
      })
    },
    compare_exchange_i32: fn(
      addr : @types.AtomicI32Ref,
      expect : Int32,
      next : Int32,
    ) {
      run_native_value("atomic.compare_exchange_i32", fn() {
        atomics_native_compare_exchange_i32(
          addr.memory.memory_id,
          addr.memory.byte_length,
          addr.offset,
          expect,
          next,
        )
      })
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
      match
        run_native_value("atomic.wait_i32", fn() {
          atomics_native_wait_i32(
            addr.memory.memory_id,
            addr.memory.byte_length,
            addr.offset,
            expect,
            raw_timeout,
          )
        }) {
        Ok(code) => decode_wait_result(code)
        Err(err) => Err(err)
      }
    },
    notify_one_i32: fn(addr : @types.AtomicI32Ref) {
      run_native_value("atomic.notify_one_i32", fn() {
        atomics_native_notify_one_i32(
          addr.memory.memory_id,
          addr.memory.byte_length,
          addr.offset,
        )
      })
    },
    notify_all_i32: fn(addr : @types.AtomicI32Ref) {
      run_native_value("atomic.notify_all_i32", fn() {
        atomics_native_notify_all_i32(
          addr.memory.memory_id,
          addr.memory.byte_length,
          addr.offset,
        )
      })
    },
  }
}

///|
fn mutex_ops_native_c() -> @types.MutexOps {
  {
    lock: fn(mutex : @types.MutexRef) {
      run_native_unit("mutex.lock", fn() {
        atomics_native_mutex_lock(
          mutex.state.memory.memory_id,
          mutex.state.memory.byte_length,
          mutex.state.offset,
        )
      })
    },
    try_lock: fn(mutex : @types.MutexRef) {
      run_native_bool("mutex.try_lock", fn() {
        atomics_native_mutex_try_lock(
          mutex.state.memory.memory_id,
          mutex.state.memory.byte_length,
          mutex.state.offset,
        )
      })
    },
    unlock: fn(mutex : @types.MutexRef) {
      run_native_unit("mutex.unlock", fn() {
        atomics_native_mutex_unlock(
          mutex.state.memory.memory_id,
          mutex.state.memory.byte_length,
          mutex.state.offset,
        )
      })
    },
  }
}

///|
pub fn multithread_platform_native_c() -> @types.MultithreadPlatform {
  @types.multithread_platform(
    @types.backend_native(),
    thread_ops_native_c(),
    atomic_ops_native_c(),
    mutex_ops_native_c(),
    capabilities=@types.native_capabilities(),
  )
}
