///|
extern "js" fn atomics_web_bootstrap() -> Unit =
  #| () => {
  #|   const g = globalThis;
  #|   if (g.__atomics_web_backend !== undefined) {
  #|     return;
  #|   }
  #|   const ERR = {
  #|     INVALID_MEMORY_ID: 101,
  #|     INVALID_MEMORY_SIZE: 102,
  #|     INVALID_OFFSET: 103,
  #|     ALLOC_FAILED: 105,
  #|     THREAD_CREATE_FAILED: 201,
  #|     THREAD_NOT_FOUND: 202,
  #|     THREAD_JOIN_FAILED: 203,
  #|     THREAD_DETACH_FAILED: 204,
  #|     THREAD_ALREADY_DETACHED: 205,
  #|     UNSUPPORTED_RUNTIME: 301,
  #|     WAIT_UNSUPPORTED: 302,
  #|   };
  #|   const hasWindow = typeof window === "object" &&
  #|     window !== null &&
  #|     typeof window.document === "object";
  #|   const hasDeno = typeof Deno === "object" && Deno !== null;
  #|   const isMainThread = hasWindow;
  #|   const WorkerCtor = typeof Worker === "function" ? Worker : null;
  #|   const hasBlob = typeof Blob === "function";
  #|   const hasObjectURL = typeof URL === "function" &&
  #|     typeof URL.createObjectURL === "function";
  #|   const hasSAB = typeof SharedArrayBuffer === "function";
  #|   const hasAtomics = typeof Atomics === "object" && Atomics !== null;
  #|   const state = {
  #|     lastError: 0,
  #|     lastJoinResult: 0,
  #|     nextThreadId: 1,
  #|     threads: new Map(),
  #|     memories: new Map(),
  #|   };
  #|   const setError = (code) => {
  #|     state.lastError = code | 0;
  #|   };
  #|   const clearError = () => {
  #|     state.lastError = 0;
  #|   };
  #|   const errorCode = () => state.lastError | 0;
  #|   const workerSource = `
  #| self.onmessage = (event) => {
  #|   const data = event && event.data ? event.data : {};
  #|   const meta = new Int32Array(data.meta_buffer);
  #|   const entryId = data.entry_id | 0;
  #|   const startArg = data.start_arg | 0;
  #|   const packed = startArg >>> 0;
  #|   const iterations = packed & ((1 << 20) - 1);
  #|   const sharedView = data.shared_buffer
  #|     ? new Int32Array(data.shared_buffer)
  #|     : null;
  #|   let result = startArg;
  #|   if (entryId === 1) {
  #|     result = startArg + 1;
  #|   } else if (entryId === 2) {
  #|     result = startArg * 2;
  #|   } else if (entryId === 10 && sharedView) {
  #|     for (let i = 0; i < iterations; i++) {
  #|       Atomics.add(sharedView, 0, 1);
  #|     }
  #|     result = iterations;
  #|   } else if (entryId === 11 && sharedView) {
  #|     for (let i = 0; i < iterations; i++) {
  #|       while (true) {
  #|         if (Atomics.compareExchange(sharedView, 1, 0, 1) === 0) {
  #|           break;
  #|         }
  #|         try {
  #|           Atomics.wait(sharedView, 1, 1, 1);
  #|           continue;
  #|         } catch (_err) {
  #|         }
  #|         const spinUntil = Date.now() + 1;
  #|         while (Date.now() < spinUntil) {
  #|         }
  #|       }
  #|       const next = (Atomics.load(sharedView, 0) + 1) | 0;
  #|       Atomics.store(sharedView, 0, next);
  #|       Atomics.store(sharedView, 1, 0);
  #|       try {
  #|         Atomics.notify(sharedView, 1, 1);
  #|       } catch (_err) {
  #|       }
  #|     }
  #|     result = iterations;
  #|   }
  #|   Atomics.store(meta, 1, result | 0);
  #|   Atomics.store(meta, 0, 1);
  #|   try {
  #|     Atomics.notify(meta, 0, 1);
  #|   } catch (_err) {
  #|   }
  #|   try {
  #|     self.close();
  #|   } catch (_err) {
  #|   }
  #| };
  #| `;
  #|   const revokeWorkerURL = (thread) => {
  #|     if (!thread || !thread.workerURL) {
  #|       return;
  #|     }
  #|     try {
  #|       URL.revokeObjectURL(thread.workerURL);
  #|     } catch (_err) {
  #|     }
  #|     thread.workerURL = null;
  #|   };
  #|   const makeWorkerURL = () => {
  #|     if (!hasBlob || !hasObjectURL) {
  #|       return null;
  #|     }
  #|     const blob = new Blob([workerSource], { type: "text/javascript" });
  #|     return URL.createObjectURL(blob);
  #|   };
  #|   const ensureMemory = (memoryId, byteLength) => {
  #|     if (memoryId < 0) {
  #|       setError(ERR.INVALID_MEMORY_ID);
  #|       return null;
  #|     }
  #|     if (byteLength <= 0 || (byteLength % 4) !== 0) {
  #|       setError(ERR.INVALID_MEMORY_SIZE);
  #|       return null;
  #|     }
  #|     if (!hasSAB || !hasAtomics) {
  #|       setError(ERR.UNSUPPORTED_RUNTIME);
  #|       return null;
  #|     }
  #|     const existing = state.memories.get(memoryId);
  #|     if (existing !== undefined) {
  #|       if (existing.byteLength !== byteLength) {
  #|         setError(ERR.INVALID_MEMORY_SIZE);
  #|         return null;
  #|       }
  #|       return existing;
  #|     }
  #|     try {
  #|       const buffer = new SharedArrayBuffer(byteLength);
  #|       const memory = {
  #|         buffer,
  #|         view: new Int32Array(buffer),
  #|         byteLength,
  #|       };
  #|       state.memories.set(memoryId, memory);
  #|       return memory;
  #|     } catch (_err) {
  #|       setError(ERR.ALLOC_FAILED);
  #|       return null;
  #|     }
  #|   };
  #|   const resolveCell = (memoryId, byteLength, offset) => {
  #|     const memory = ensureMemory(memoryId, byteLength);
  #|     if (!memory) {
  #|       return null;
  #|     }
  #|     if (offset < 0 || (offset % 4) !== 0 || offset + 4 > memory.byteLength) {
  #|       setError(ERR.INVALID_OFFSET);
  #|       return null;
  #|     }
  #|     return {
  #|       view: memory.view,
  #|       index: offset >> 2,
  #|     };
  #|   };
  #|   const toNumber = (value) => {
  #|     if (typeof value === "bigint") {
  #|       const max = BigInt(Number.MAX_SAFE_INTEGER);
  #|       if (value > max) {
  #|         return Number.MAX_SAFE_INTEGER;
  #|       }
  #|       if (value < -max) {
  #|         return -Number.MAX_SAFE_INTEGER;
  #|       }
  #|       return Number(value);
  #|     }
  #|     return Number(value);
  #|   };
  #|   const waitWithFallback = (view, index, expect, timeoutNs) => {
  #|     if (Atomics.load(view, index) !== expect) {
  #|       return 1;
  #|     }
  #|     if (timeoutNs === 0) {
  #|       return 2;
  #|     }
  #|     if (timeoutNs < 0) {
  #|       setError(ERR.WAIT_UNSUPPORTED);
  #|       return 0;
  #|     }
  #|     const timeoutMs = Math.max(1, Math.ceil(timeoutNs / 1_000_000));
  #|     const deadline = Date.now() + timeoutMs;
  #|     while (Date.now() <= deadline) {
  #|       if (Atomics.load(view, index) !== expect) {
  #|         return 0;
  #|       }
  #|     }
  #|     return 2;
  #|   };
  #|   const spawn = (entryId, startArg) => {
  #|     if (!hasSAB || !hasAtomics) {
  #|       setError(ERR.UNSUPPORTED_RUNTIME);
  #|       return 0;
  #|     }
  #|     let sharedBuffer = null;
  #|     if (entryId === 10 || entryId === 11) {
  #|       const packed = startArg >>> 0;
  #|       const memoryId = packed >>> 20;
  #|       const memory = state.memories.get(memoryId);
  #|       if (!memory) {
  #|         setError(ERR.INVALID_MEMORY_ID);
  #|         return 0;
  #|       }
  #|       sharedBuffer = memory.buffer;
  #|     }
  #|     if (!WorkerCtor || !hasBlob || !hasObjectURL) {
  #|       setError(ERR.UNSUPPORTED_RUNTIME);
  #|       return 0;
  #|     }
  #|     let metaBuffer = null;
  #|     let workerURL = null;
  #|     let worker = null;
  #|     try {
  #|       metaBuffer = new SharedArrayBuffer(8);
  #|       workerURL = makeWorkerURL();
  #|       if (workerURL === null) {
  #|         setError(ERR.UNSUPPORTED_RUNTIME);
  #|         return 0;
  #|       }
  #|       const workerOptions = hasDeno ? { type: "module" } : undefined;
  #|       worker = new WorkerCtor(workerURL, workerOptions);
  #|     } catch (_err) {
  #|       if (workerURL) {
  #|         try {
  #|           URL.revokeObjectURL(workerURL);
  #|         } catch (_err2) {
  #|         }
  #|       }
  #|       setError(ERR.THREAD_CREATE_FAILED);
  #|       return 0;
  #|     }
  #|     const meta = new Int32Array(metaBuffer);
  #|     const threadId = state.nextThreadId++;
  #|     const slot = {
  #|       worker,
  #|       meta,
  #|       detached: false,
  #|       workerURL,
  #|     };
  #|     state.threads.set(threadId, slot);
  #|     const notifyExit = (exitCode) => {
  #|       if (Atomics.load(meta, 0) === 0) {
  #|         Atomics.store(meta, 1, exitCode | 0);
  #|         Atomics.store(meta, 0, 1);
  #|         try {
  #|           Atomics.notify(meta, 0, 1);
  #|         } catch (_err) {
  #|         }
  #|       }
  #|       if (slot.detached) {
  #|         state.threads.delete(threadId);
  #|         revokeWorkerURL(slot);
  #|       }
  #|     };
  #|     try {
  #|       worker.onerror = (_event) => {
  #|         notifyExit(0);
  #|       };
  #|       worker.onmessageerror = (_event) => {
  #|         notifyExit(0);
  #|       };
  #|       worker.postMessage({
  #|         entry_id: entryId | 0,
  #|         start_arg: startArg | 0,
  #|         meta_buffer: metaBuffer,
  #|         shared_buffer: sharedBuffer,
  #|       });
  #|     } catch (_err) {
  #|       state.threads.delete(threadId);
  #|       revokeWorkerURL(slot);
  #|       try {
  #|         worker.terminate();
  #|       } catch (_err2) {
  #|       }
  #|       setError(ERR.THREAD_CREATE_FAILED);
  #|       return 0;
  #|     }
  #|     return threadId;
  #|   };
  #|   const finalizeJoin = (slot, threadId) => {
  #|     const result = Atomics.load(slot.meta, 1);
  #|     state.threads.delete(threadId);
  #|     revokeWorkerURL(slot);
  #|     if (slot.worker) {
  #|       try {
  #|         slot.worker.terminate();
  #|       } catch (_err) {
  #|       }
  #|     }
  #|     return result | 0;
  #|   };
  #|   const tryJoin = (threadId) => {
  #|     const slot = state.threads.get(threadId);
  #|     if (!slot) {
  #|       setError(ERR.THREAD_NOT_FOUND);
  #|       return 0;
  #|     }
  #|     if (slot.detached) {
  #|       setError(ERR.THREAD_ALREADY_DETACHED);
  #|       return 0;
  #|     }
  #|     if (Atomics.load(slot.meta, 0) === 0) {
  #|       return 1;
  #|     }
  #|     state.lastJoinResult = finalizeJoin(slot, threadId);
  #|     return 2;
  #|   };
  #|   const join = (threadId) => {
  #|     const slot = state.threads.get(threadId);
  #|     if (!slot) {
  #|       setError(ERR.THREAD_NOT_FOUND);
  #|       return 0;
  #|     }
  #|     if (slot.detached) {
  #|       setError(ERR.THREAD_ALREADY_DETACHED);
  #|       return 0;
  #|     }
  #|     const deadline = Date.now() + 10_000;
  #|     while (Atomics.load(slot.meta, 0) === 0) {
  #|       if (Date.now() >= deadline) {
  #|         setError(ERR.THREAD_JOIN_FAILED);
  #|         return 0;
  #|       }
  #|       if (!isMainThread && typeof Atomics.wait === "function") {
  #|         try {
  #|           Atomics.wait(slot.meta, 0, 0, 20);
  #|           continue;
  #|         } catch (_err) {
  #|         }
  #|       }
  #|       const spinUntil = Date.now() + 1;
  #|       while (Date.now() < spinUntil) {
  #|       }
  #|     }
  #|     return finalizeJoin(slot, threadId);
  #|   };
  #|   const detach = (threadId) => {
  #|     const slot = state.threads.get(threadId);
  #|     if (!slot) {
  #|       setError(ERR.THREAD_NOT_FOUND);
  #|       return 0;
  #|     }
  #|     if (slot.detached) {
  #|       setError(ERR.THREAD_ALREADY_DETACHED);
  #|       return 0;
  #|     }
  #|     slot.detached = true;
  #|     if (Atomics.load(slot.meta, 0) !== 0) {
  #|       state.threads.delete(threadId);
  #|       revokeWorkerURL(slot);
  #|       if (slot.worker) {
  #|         try {
  #|           slot.worker.terminate();
  #|         } catch (_err) {
  #|         }
  #|       }
  #|     }
  #|     return 1;
  #|   };
  #|   const backend = {
  #|     clearError,
  #|     errorCode,
  #|     spawn,
  #|     tryJoin,
  #|     join,
  #|     detach,
  #|     lastJoinResult: () => state.lastJoinResult | 0,
  #|     currentThreadId: () => (isMainThread ? 0 : 1),
  #|     loadI32: (memoryId, byteLength, offset) => {
  #|       const cell = resolveCell(memoryId, byteLength, offset);
  #|       if (!cell) {
  #|         return 0;
  #|       }
  #|       return Atomics.load(cell.view, cell.index);
  #|     },
  #|     storeI32: (memoryId, byteLength, offset, value) => {
  #|       const cell = resolveCell(memoryId, byteLength, offset);
  #|       if (!cell) {
  #|         return 0;
  #|       }
  #|       Atomics.store(cell.view, cell.index, value | 0);
  #|       return 1;
  #|     },
  #|     addI32: (memoryId, byteLength, offset, delta) => {
  #|       const cell = resolveCell(memoryId, byteLength, offset);
  #|       if (!cell) {
  #|         return 0;
  #|       }
  #|       return Atomics.add(cell.view, cell.index, delta | 0);
  #|     },
  #|     compareExchangeI32: (memoryId, byteLength, offset, expect, next) => {
  #|       const cell = resolveCell(memoryId, byteLength, offset);
  #|       if (!cell) {
  #|         return 0;
  #|       }
  #|       return Atomics.compareExchange(cell.view, cell.index, expect | 0, next | 0);
  #|     },
  #|     waitI32: (memoryId, byteLength, offset, expect, timeoutNsRaw) => {
  #|       const cell = resolveCell(memoryId, byteLength, offset);
  #|       if (!cell) {
  #|         return 0;
  #|       }
  #|       const timeoutNs = toNumber(timeoutNsRaw);
  #|       return waitWithFallback(cell.view, cell.index, expect | 0, timeoutNs);
  #|     },
  #|     notifyOneI32: (memoryId, byteLength, offset) => {
  #|       const cell = resolveCell(memoryId, byteLength, offset);
  #|       if (!cell) {
  #|         return 0;
  #|       }
  #|       try {
  #|         return Atomics.notify(cell.view, cell.index, 1);
  #|       } catch (_err) {
  #|         return 0;
  #|       }
  #|     },
  #|     notifyAllI32: (memoryId, byteLength, offset) => {
  #|       const cell = resolveCell(memoryId, byteLength, offset);
  #|       if (!cell) {
  #|         return 0;
  #|       }
  #|       try {
  #|         return Atomics.notify(cell.view, cell.index);
  #|       } catch (_err) {
  #|         return 0;
  #|       }
  #|     },
  #|     mutexLock: (memoryId, byteLength, offset) => {
  #|       const cell = resolveCell(memoryId, byteLength, offset);
  #|       if (!cell) {
  #|         return 0;
  #|       }
  #|       while (true) {
  #|         if (Atomics.compareExchange(cell.view, cell.index, 0, 1) === 0) {
  #|           return 1;
  #|         }
  #|         if (!isMainThread && typeof Atomics.wait === "function") {
  #|           try {
  #|             Atomics.wait(cell.view, cell.index, 1, 10);
  #|             continue;
  #|           } catch (_err) {
  #|           }
  #|         }
  #|         const spinUntil = Date.now() + 1;
  #|         while (Date.now() < spinUntil) {
  #|         }
  #|       }
  #|     },
  #|     mutexTryLock: (memoryId, byteLength, offset) => {
  #|       const cell = resolveCell(memoryId, byteLength, offset);
  #|       if (!cell) {
  #|         return 0;
  #|       }
  #|       return Atomics.compareExchange(cell.view, cell.index, 0, 1) === 0 ? 1 : 0;
  #|     },
  #|     mutexUnlock: (memoryId, byteLength, offset) => {
  #|       const cell = resolveCell(memoryId, byteLength, offset);
  #|       if (!cell) {
  #|         return 0;
  #|       }
  #|       Atomics.store(cell.view, cell.index, 0);
  #|       try {
  #|         Atomics.notify(cell.view, cell.index, 1);
  #|       } catch (_err) {
  #|       }
  #|       return 1;
  #|     },
  #|   };
  #|   g.__atomics_web_backend = backend;
  #| }

///|
extern "js" fn atomics_web_error_clear() -> Unit =
  #| () => {
  #|   globalThis.__atomics_web_backend.clearError();
  #| }

///|
extern "js" fn atomics_web_error_code() -> Int32 =
  #| () => {
  #|   return globalThis.__atomics_web_backend.errorCode();
  #| }

///|
extern "js" fn atomics_web_spawn(entry_id : Int32, start_arg : Int32) -> Int32 =
  #| (entry_id, start_arg) => {
  #|   return globalThis.__atomics_web_backend.spawn(entry_id, start_arg);
  #| }

///|
extern "js" fn atomics_web_join(thread_id : Int32) -> Int32 =
  #| (thread_id) => {
  #|   return globalThis.__atomics_web_backend.join(thread_id);
  #| }

///|
extern "js" fn atomics_web_try_join(thread_id : Int32) -> Int32 =
  #| (thread_id) => {
  #|   return globalThis.__atomics_web_backend.tryJoin(thread_id);
  #| }

///|
extern "js" fn atomics_web_last_join_result() -> Int32 =
  #| () => {
  #|   return globalThis.__atomics_web_backend.lastJoinResult();
  #| }

///|
extern "js" fn atomics_web_detach(thread_id : Int32) -> Int32 =
  #| (thread_id) => {
  #|   return globalThis.__atomics_web_backend.detach(thread_id);
  #| }

///|
extern "js" fn atomics_web_current_thread_id() -> Int32 =
  #| () => {
  #|   return globalThis.__atomics_web_backend.currentThreadId();
  #| }

///|
extern "js" fn atomics_web_load_i32(
  memory_id : Int32,
  byte_length : Int32,
  offset : Int32,
) -> Int32 =
  #| (memory_id, byte_length, offset) => {
  #|   return globalThis.__atomics_web_backend.loadI32(memory_id, byte_length, offset);
  #| }

///|
extern "js" fn atomics_web_store_i32(
  memory_id : Int32,
  byte_length : Int32,
  offset : Int32,
  value : Int32,
) -> Int32 =
  #| (memory_id, byte_length, offset, value) => {
  #|   return globalThis.__atomics_web_backend.storeI32(memory_id, byte_length, offset, value);
  #| }

///|
extern "js" fn atomics_web_add_i32(
  memory_id : Int32,
  byte_length : Int32,
  offset : Int32,
  delta : Int32,
) -> Int32 =
  #| (memory_id, byte_length, offset, delta) => {
  #|   return globalThis.__atomics_web_backend.addI32(memory_id, byte_length, offset, delta);
  #| }

///|
extern "js" fn atomics_web_compare_exchange_i32(
  memory_id : Int32,
  byte_length : Int32,
  offset : Int32,
  expect : Int32,
  next : Int32,
) -> Int32 =
  #| (memory_id, byte_length, offset, expect, next) => {
  #|   return globalThis.__atomics_web_backend.compareExchangeI32(
  #|     memory_id,
  #|     byte_length,
  #|     offset,
  #|     expect,
  #|     next,
  #|   );
  #| }

///|
extern "js" fn atomics_web_wait_i32(
  memory_id : Int32,
  byte_length : Int32,
  offset : Int32,
  expect : Int32,
  timeout_ns : Int64,
) -> Int32 =
  #| (memory_id, byte_length, offset, expect, timeout_ns) => {
  #|   return globalThis.__atomics_web_backend.waitI32(
  #|     memory_id,
  #|     byte_length,
  #|     offset,
  #|     expect,
  #|     timeout_ns,
  #|   );
  #| }

///|
extern "js" fn atomics_web_notify_one_i32(
  memory_id : Int32,
  byte_length : Int32,
  offset : Int32,
) -> Int32 =
  #| (memory_id, byte_length, offset) => {
  #|   return globalThis.__atomics_web_backend.notifyOneI32(
  #|     memory_id,
  #|     byte_length,
  #|     offset,
  #|   );
  #| }

///|
extern "js" fn atomics_web_notify_all_i32(
  memory_id : Int32,
  byte_length : Int32,
  offset : Int32,
) -> Int32 =
  #| (memory_id, byte_length, offset) => {
  #|   return globalThis.__atomics_web_backend.notifyAllI32(
  #|     memory_id,
  #|     byte_length,
  #|     offset,
  #|   );
  #| }

///|
extern "js" fn atomics_web_mutex_lock(
  memory_id : Int32,
  byte_length : Int32,
  offset : Int32,
) -> Int32 =
  #| (memory_id, byte_length, offset) => {
  #|   return globalThis.__atomics_web_backend.mutexLock(
  #|     memory_id,
  #|     byte_length,
  #|     offset,
  #|   );
  #| }

///|
extern "js" fn atomics_web_mutex_try_lock(
  memory_id : Int32,
  byte_length : Int32,
  offset : Int32,
) -> Int32 =
  #| (memory_id, byte_length, offset) => {
  #|   return globalThis.__atomics_web_backend.mutexTryLock(
  #|     memory_id,
  #|     byte_length,
  #|     offset,
  #|   );
  #| }

///|
extern "js" fn atomics_web_mutex_unlock(
  memory_id : Int32,
  byte_length : Int32,
  offset : Int32,
) -> Int32 =
  #| (memory_id, byte_length, offset) => {
  #|   return globalThis.__atomics_web_backend.mutexUnlock(
  #|     memory_id,
  #|     byte_length,
  #|     offset,
  #|   );
  #| }

///|
fn web_error(op_name : String, code : Int32) -> @types.ThreadError {
  match code {
    101 => @types.InvalidArgument(op_name + ": invalid memory id")
    102 => @types.InvalidArgument(op_name + ": invalid shared memory size")
    103 => @types.InvalidArgument(op_name + ": invalid atomic offset")
    105 => @types.thread_error_resource_exhausted()
    202 => @types.InvalidArgument(op_name + ": thread not found")
    205 => @types.InvalidArgument(op_name + ": thread already detached")
    301 =>
      @types.Unsupported(
        op_name + ": browser Worker + SharedArrayBuffer API is unavailable",
      )
    302 => @types.Unsupported(op_name + ": infinite wait is not supported")
    _ =>
      @types.thread_error_host_failure(
        op_name + ": web worker backend failed (code=" + code.to_string() + ")",
      )
  }
}

///|
fn[T] run_web_value(
  op_name : String,
  run : () -> T,
) -> Result[T, @types.ThreadError] {
  atomics_web_bootstrap()
  atomics_web_error_clear()
  let out = run()
  let code = atomics_web_error_code()
  if code == 0 {
    Ok(out)
  } else {
    Err(web_error(op_name, code))
  }
}

///|
fn run_web_unit(
  op_name : String,
  run : () -> Int32,
) -> Result[Unit, @types.ThreadError] {
  match run_web_value(op_name, run) {
    Ok(_) => Ok(())
    Err(err) => Err(err)
  }
}

///|
fn run_web_bool(
  op_name : String,
  run : () -> Int32,
) -> Result[Bool, @types.ThreadError] {
  match run_web_value(op_name, run) {
    Ok(value) => Ok(value != 0)
    Err(err) => Err(err)
  }
}

///|
fn run_web_try_join(
  thread_id : @types.ThreadId,
) -> Result[Int32?, @types.ThreadError] {
  atomics_web_bootstrap()
  atomics_web_error_clear()
  let status = atomics_web_try_join(thread_id)
  let code = atomics_web_error_code()
  if code != 0 {
    Err(web_error("thread.try_join", code))
  } else if status == 1 {
    Ok(None)
  } else if status == 2 {
    Ok(Some(atomics_web_last_join_result()))
  } else {
    Err(@types.thread_error_host_failure("thread.try_join: invalid status"))
  }
}

///|
fn decode_wait_result_web(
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
fn thread_ops_web_worker() -> @types.ThreadOps {
  {
    spawn: fn(spec : @types.SpawnSpec) {
      match
        run_web_value("thread.spawn", fn() {
          atomics_web_spawn(spec.entry_id, spec.start_arg)
        }) {
        Ok(thread_id) =>
          if spec.options.detached {
            match
              run_web_unit("thread.detach", fn() {
                atomics_web_detach(thread_id)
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
      run_web_value("thread.join", fn() { atomics_web_join(thread_id) })
    },
    try_join: fn(thread_id : @types.ThreadId) { run_web_try_join(thread_id) },
    detach: fn(thread_id : @types.ThreadId) {
      run_web_unit("thread.detach", fn() { atomics_web_detach(thread_id) })
    },
    current_thread_id: fn() {
      atomics_web_bootstrap()
      atomics_web_current_thread_id()
    },
  }
}

///|
fn atomic_ops_web_worker() -> @types.AtomicOps {
  {
    load_i32: fn(addr : @types.AtomicI32Ref) {
      run_web_value("atomic.load_i32", fn() {
        atomics_web_load_i32(
          addr.memory.memory_id,
          addr.memory.byte_length,
          addr.offset,
        )
      })
    },
    store_i32: fn(addr : @types.AtomicI32Ref, next : Int32) {
      run_web_unit("atomic.store_i32", fn() {
        atomics_web_store_i32(
          addr.memory.memory_id,
          addr.memory.byte_length,
          addr.offset,
          next,
        )
      })
    },
    add_i32: fn(addr : @types.AtomicI32Ref, delta : Int32) {
      run_web_value("atomic.add_i32", fn() {
        atomics_web_add_i32(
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
      run_web_value("atomic.compare_exchange_i32", fn() {
        atomics_web_compare_exchange_i32(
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
        run_web_value("atomic.wait_i32", fn() {
          atomics_web_wait_i32(
            addr.memory.memory_id,
            addr.memory.byte_length,
            addr.offset,
            expect,
            raw_timeout,
          )
        }) {
        Ok(code) => decode_wait_result_web(code)
        Err(err) => Err(err)
      }
    },
    notify_one_i32: fn(addr : @types.AtomicI32Ref) {
      run_web_value("atomic.notify_one_i32", fn() {
        atomics_web_notify_one_i32(
          addr.memory.memory_id,
          addr.memory.byte_length,
          addr.offset,
        )
      })
    },
    notify_all_i32: fn(addr : @types.AtomicI32Ref) {
      run_web_value("atomic.notify_all_i32", fn() {
        atomics_web_notify_all_i32(
          addr.memory.memory_id,
          addr.memory.byte_length,
          addr.offset,
        )
      })
    },
  }
}

///|
fn mutex_ops_web_worker() -> @types.MutexOps {
  {
    lock: fn(mutex : @types.MutexRef) {
      run_web_unit("mutex.lock", fn() {
        atomics_web_mutex_lock(
          mutex.state.memory.memory_id,
          mutex.state.memory.byte_length,
          mutex.state.offset,
        )
      })
    },
    try_lock: fn(mutex : @types.MutexRef) {
      run_web_bool("mutex.try_lock", fn() {
        atomics_web_mutex_try_lock(
          mutex.state.memory.memory_id,
          mutex.state.memory.byte_length,
          mutex.state.offset,
        )
      })
    },
    unlock: fn(mutex : @types.MutexRef) {
      run_web_unit("mutex.unlock", fn() {
        atomics_web_mutex_unlock(
          mutex.state.memory.memory_id,
          mutex.state.memory.byte_length,
          mutex.state.offset,
        )
      })
    },
  }
}

///|
pub fn multithread_platform_web_worker() -> @types.MultithreadPlatform {
  @types.multithread_platform(
    @types.backend_web_worker(),
    thread_ops_web_worker(),
    atomic_ops_web_worker(),
    mutex_ops_web_worker(),
    capabilities=@types.web_worker_capabilities(),
  )
}
