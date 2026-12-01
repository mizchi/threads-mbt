///|
pub type ThreadId = Int32

///|
pub type EntryId = Int32

///|
pub type StartArg = Int32

///|
pub type SharedMemoryId = Int32

///|
pub type AtomicOffset = Int32

///|
#derive(Debug, Eq)
pub(all) enum ThreadBackendKind {
  BackendNative
  BackendNodeWorker
  BackendWebWorker
  BackendWasiThreads
}

///|
pub fn backend_native() -> ThreadBackendKind {
  BackendNative
}

///|
pub fn backend_node_worker() -> ThreadBackendKind {
  BackendNodeWorker
}

///|
pub fn backend_web_worker() -> ThreadBackendKind {
  BackendWebWorker
}

///|
pub fn backend_wasi_threads() -> ThreadBackendKind {
  BackendWasiThreads
}

///|
#derive(Debug, Eq)
pub(all) enum ThreadError {
  Unsupported(String)
  InvalidArgument(String)
  ResourceExhausted
  HostFailure(String)
}

///|
pub fn thread_error_resource_exhausted() -> ThreadError {
  ResourceExhausted
}

///|
pub fn thread_error_host_failure(message : String) -> ThreadError {
  HostFailure(message)
}

///|
#derive(Debug, Eq)
pub enum WaitResult {
  WaitOk
  WaitNotEqual
  WaitTimedOut
}

///|
pub fn wait_ok() -> WaitResult {
  WaitOk
}

///|
pub fn wait_not_equal() -> WaitResult {
  WaitNotEqual
}

///|
pub fn wait_timed_out() -> WaitResult {
  WaitTimedOut
}

///|
#derive(Debug, Eq)
pub(all) enum WaitCallerContext {
  CallerMainThread
  CallerWorkerThread
}

///|
pub fn wait_caller_main_thread() -> WaitCallerContext {
  CallerMainThread
}

///|
pub fn wait_caller_worker_thread() -> WaitCallerContext {
  CallerWorkerThread
}

///|
pub struct SpawnOptions {
  detached : Bool
  stack_size : Int32?
  name : String?
}

///|
pub fn spawn_options(
  detached~ : Bool = false,
  stack_size? : Int32,
  name? : String,
) -> SpawnOptions {
  { detached, stack_size, name, }
}

///|
pub struct SpawnSpec {
  entry_id : EntryId
  start_arg : StartArg
  options : SpawnOptions
}

///|
#derive(Debug, Eq)
pub enum RegisteredEntry {
  EntryPassthrough
  EntryIncrement
  EntryDouble
  EntrySharedCounterAdd
  EntrySharedCounterMutex
}

///|
pub fn registered_entry_passthrough() -> RegisteredEntry {
  EntryPassthrough
}

///|
pub fn registered_entry_increment() -> RegisteredEntry {
  EntryIncrement
}

///|
pub fn registered_entry_double() -> RegisteredEntry {
  EntryDouble
}

///|
pub fn registered_entry_shared_counter_add() -> RegisteredEntry {
  EntrySharedCounterAdd
}

///|
pub fn registered_entry_shared_counter_mutex() -> RegisteredEntry {
  EntrySharedCounterMutex
}

///|
pub fn registered_entry_to_id(entry : RegisteredEntry) -> EntryId {
  match entry {
    EntryPassthrough => 0
    EntryIncrement => 1
    EntryDouble => 2
    EntrySharedCounterAdd => 10
    EntrySharedCounterMutex => 11
  }
}

///|
pub fn registered_entry_from_id(entry_id : EntryId) -> RegisteredEntry? {
  match entry_id {
    0 => Some(EntryPassthrough)
    1 => Some(EntryIncrement)
    2 => Some(EntryDouble)
    10 => Some(EntrySharedCounterAdd)
    11 => Some(EntrySharedCounterMutex)
    _ => None
  }
}

///|
pub fn spawn_spec(
  entry_id : EntryId,
  start_arg : StartArg,
  options~ : SpawnOptions = spawn_options(),
) -> SpawnSpec {
  { entry_id, start_arg, options, }
}

///|
pub fn spawn_spec_registered(
  entry : RegisteredEntry,
  start_arg : StartArg,
  options~ : SpawnOptions = spawn_options(),
) -> SpawnSpec {
  spawn_spec(registered_entry_to_id(entry), start_arg, options~)
}

///|
pub struct SharedMemory {
  memory_id : SharedMemoryId
  byte_length : Int32
}

///|
pub fn shared_memory(
  memory_id : SharedMemoryId,
  byte_length : Int32,
) -> Result[SharedMemory, ThreadError] {
  if memory_id < 0 {
    Err(InvalidArgument("memory_id must be >= 0"))
  } else if byte_length <= 0 {
    Err(InvalidArgument("shared memory byte_length must be > 0"))
  } else if byte_length % 4 != 0 {
    Err(InvalidArgument("shared memory byte_length must be 4-byte aligned"))
  } else {
    Ok(SharedMemory::{ memory_id, byte_length, })
  }
}

///|
pub struct AtomicI32Ref {
  memory : SharedMemory
  offset : AtomicOffset
}

///|
pub fn atomic_i32(
  memory : SharedMemory,
  offset : AtomicOffset,
) -> Result[AtomicI32Ref, ThreadError] {
  if offset < 0 || offset % 4 != 0 {
    Err(InvalidArgument("atomic offset must be >= 0 and 4-byte aligned"))
  } else if offset + 4 > memory.byte_length {
    Err(InvalidArgument("atomic i32 requires offset + 4 <= shared memory size"))
  } else {
    Ok(AtomicI32Ref::{ memory, offset, })
  }
}

///|
pub struct MutexRef {
  state : AtomicI32Ref
}

///|
pub fn mutex_ref(state : AtomicI32Ref) -> MutexRef {
  { state, }
}

///|
pub(all) struct ThreadOps {
  spawn : (SpawnSpec) -> Result[ThreadId, ThreadError]
  join : (ThreadId) -> Result[Int32, ThreadError]
  try_join : (ThreadId) -> Result[Int32?, ThreadError]
  detach : (ThreadId) -> Result[Unit, ThreadError]
  current_thread_id : () -> ThreadId
}

///|
pub(all) struct AtomicOps {
  load_i32 : (AtomicI32Ref) -> Result[Int32, ThreadError]
  store_i32 : (AtomicI32Ref, Int32) -> Result[Unit, ThreadError]
  add_i32 : (AtomicI32Ref, Int32) -> Result[Int32, ThreadError]
  compare_exchange_i32 : (AtomicI32Ref, Int32, Int32) -> Result[
    Int32,
    ThreadError,
  ]
  wait_i32 : (AtomicI32Ref, Int32, Int64?) -> Result[WaitResult, ThreadError]
  notify_one_i32 : (AtomicI32Ref) -> Result[Int32, ThreadError]
  notify_all_i32 : (AtomicI32Ref) -> Result[Int32, ThreadError]
}

///|
pub(all) struct MutexOps {
  lock : (MutexRef) -> Result[Unit, ThreadError]
  try_lock : (MutexRef) -> Result[Bool, ThreadError]
  unlock : (MutexRef) -> Result[Unit, ThreadError]
}

///|
pub struct PlatformCapabilities {
  supports_join : Bool
  supports_detach : Bool
  supports_wait_timeout : Bool
  supports_blocking_wait_on_main_thread : Bool
}

///|
pub fn platform_capabilities(
  supports_join~ : Bool = true,
  supports_detach~ : Bool = true,
  supports_wait_timeout~ : Bool = true,
  supports_blocking_wait_on_main_thread~ : Bool = true,
) -> PlatformCapabilities {
  {
    supports_join,
    supports_detach,
    supports_wait_timeout,
    supports_blocking_wait_on_main_thread,
  }
}

///|
pub fn native_capabilities() -> PlatformCapabilities {
  platform_capabilities()
}

///|
pub fn node_worker_capabilities() -> PlatformCapabilities {
  platform_capabilities(supports_blocking_wait_on_main_thread=false)
}

///|
pub fn web_worker_capabilities() -> PlatformCapabilities {
  platform_capabilities(supports_blocking_wait_on_main_thread=false)
}

///|
pub fn wasi_threads_capabilities() -> PlatformCapabilities {
  platform_capabilities()
}

///|
pub fn default_capabilities_for_backend(
  backend_kind : ThreadBackendKind,
) -> PlatformCapabilities {
  match backend_kind {
    BackendNative => native_capabilities()
    BackendNodeWorker => node_worker_capabilities()
    BackendWebWorker => web_worker_capabilities()
    BackendWasiThreads => wasi_threads_capabilities()
  }
}

///|
pub struct MultithreadPlatform {
  backend_kind : ThreadBackendKind
  thread : ThreadOps
  atomics : AtomicOps
  mutex : MutexOps
  capabilities : PlatformCapabilities
}

///|
fn[T] unsupported_result(message : String) -> Result[T, ThreadError] {
  Err(Unsupported(message))
}

///|
pub fn thread_ops(
  spawn : (SpawnSpec) -> Result[ThreadId, ThreadError],
  join : (ThreadId) -> Result[Int32, ThreadError],
  try_join : (ThreadId) -> Result[Int32?, ThreadError],
  detach : (ThreadId) -> Result[Unit, ThreadError],
  current_thread_id : () -> ThreadId,
) -> ThreadOps {
  { spawn, join, try_join, detach, current_thread_id, }
}

///|
pub fn thread_ops_unsupported() -> ThreadOps {
  thread_ops(
    fn(_spec : SpawnSpec) {
      unsupported_result("thread.spawn is not configured")
    },
    fn(_thread_id : ThreadId) {
      unsupported_result("thread.join is not configured")
    },
    fn(_thread_id : ThreadId) {
      unsupported_result("thread.try_join is not configured")
    },
    fn(_thread_id : ThreadId) {
      unsupported_result("thread.detach is not configured")
    },
    fn() { 0 },
  )
}

///|
pub async fn thread_join_async(
  platform : MultithreadPlatform,
  thread_id : ThreadId,
  poll_interval_ms~ : Int32 = 1,
) -> Result[Int32, ThreadError] {
  if !platform.capabilities.supports_join {
    Err(Unsupported("thread.join is not supported by this backend"))
  } else if poll_interval_ms < 0 {
    Err(InvalidArgument("thread.join_async: poll_interval_ms must be >= 0"))
  } else {
    for ;; {
      match (platform.thread.try_join)(thread_id) {
        Ok(Some(value)) => break Ok(value)
        Ok(None) =>
          if poll_interval_ms == 0 {
            @async.pause()
          } else {
            @async.sleep(poll_interval_ms)
          }
        Err(err) => break Err(err)
      }
    }
  }
}

///|
pub fn atomic_ops_unsupported() -> AtomicOps {
  {
    load_i32: fn(_addr : AtomicI32Ref) {
      unsupported_result("atomic.load_i32 is not configured")
    },
    store_i32: fn(_addr : AtomicI32Ref, _next : Int32) {
      unsupported_result("atomic.store_i32 is not configured")
    },
    add_i32: fn(_addr : AtomicI32Ref, _delta : Int32) {
      unsupported_result("atomic.add_i32 is not configured")
    },
    compare_exchange_i32: fn(
      _addr : AtomicI32Ref,
      _expect : Int32,
      _next : Int32,
    ) {
      unsupported_result("atomic.compare_exchange_i32 is not configured")
    },
    wait_i32: fn(_addr : AtomicI32Ref, _expect : Int32, _timeout_ns : Int64?) {
      unsupported_result("atomic.wait_i32 is not configured")
    },
    notify_one_i32: fn(_addr : AtomicI32Ref) {
      unsupported_result("atomic.notify_one_i32 is not configured")
    },
    notify_all_i32: fn(_addr : AtomicI32Ref) {
      unsupported_result("atomic.notify_all_i32 is not configured")
    },
  }
}

///|
pub fn mutex_ops_unsupported() -> MutexOps {
  {
    lock: fn(_m : MutexRef) {
      unsupported_result("mutex.lock is not configured")
    },
    try_lock: fn(_m : MutexRef) {
      unsupported_result("mutex.try_lock is not configured")
    },
    unlock: fn(_m : MutexRef) {
      unsupported_result("mutex.unlock is not configured")
    },
  }
}

///|
pub fn multithread_platform(
  backend_kind : ThreadBackendKind,
  thread : ThreadOps,
  atomics : AtomicOps,
  mutex : MutexOps,
  capabilities~ : PlatformCapabilities = default_capabilities_for_backend(
    backend_kind,
  ),
) -> MultithreadPlatform {
  { backend_kind, thread, atomics, mutex, capabilities, }
}

///|
pub fn multithread_platform_unsupported(
  backend_kind~ : ThreadBackendKind = BackendWasiThreads,
) -> MultithreadPlatform {
  multithread_platform(
    backend_kind,
    thread_ops_unsupported(),
    atomic_ops_unsupported(),
    mutex_ops_unsupported(),
  )
}

///|
pub fn thread_join(
  platform : MultithreadPlatform,
  thread_id : ThreadId,
) -> Result[Int32, ThreadError] {
  if !platform.capabilities.supports_join {
    Err(Unsupported("thread.join is not supported by this backend"))
  } else {
    (platform.thread.join)(thread_id)
  }
}

///|
pub fn thread_detach(
  platform : MultithreadPlatform,
  thread_id : ThreadId,
) -> Result[Unit, ThreadError] {
  if !platform.capabilities.supports_detach {
    Err(Unsupported("thread.detach is not supported by this backend"))
  } else {
    (platform.thread.detach)(thread_id)
  }
}

///|
pub fn atomic_wait_i32(
  platform : MultithreadPlatform,
  addr : AtomicI32Ref,
  expect : Int32,
  timeout_ns? : Int64,
  caller_context~ : WaitCallerContext = CallerWorkerThread,
) -> Result[WaitResult, ThreadError] {
  if timeout_ns is Some(_) && !platform.capabilities.supports_wait_timeout {
    Err(Unsupported("atomic.wait_i32 timeout is not supported by this backend"))
  } else if caller_context == CallerMainThread &&
    !platform.capabilities.supports_blocking_wait_on_main_thread {
    Err(
      Unsupported(
        "atomic.wait_i32 is not allowed on main thread for this backend",
      ),
    )
  } else {
    (platform.atomics.wait_i32)(addr, expect, timeout_ns)
  }
}

///|
pub extend ThreadBackendKind with Show::{to_string}

///|
pub impl Show for ThreadBackendKind with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
pub impl Show for ThreadError with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
pub impl Show for WaitResult with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
pub impl Show for WaitCallerContext with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
pub impl Show for RegisteredEntry with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}
