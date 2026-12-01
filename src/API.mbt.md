# API Documentation

This file contains executable doc tests using `mbt test` blocks.

## threads_for_backend

Create a platform from an explicit backend kind.

```mbt check
///|
test {
  let threads = @threads.threads_for_backend(@threads.backend_node_worker())
  debug_inspect(threads.backend_kind, content="BackendNodeWorker")
}
```

## shared_start_arg_encode / decode

Encode/decode packed `start_arg` for shared-memory style entries (`entry_id=10/11`).

```mbt check
///|
test {
  let encoded = @threads.shared_start_arg_encode(700, 123).unwrap()
  let decoded = @threads.shared_start_arg_decode(encoded)
  assert_eq(decoded.memory_id, 700)
  assert_eq(decoded.local_arg, 123)
}
```

## threads_spawn_join

Run spawn/join with portable semantics (uses async join path on web backend).

```mbt check
///|
async test {
  let threads = @threads.multithread_platform(
    @threads.backend_web_worker(),
    @threads.thread_ops(
      fn(_spec : @threads.SpawnSpec) { Ok(9) },
      fn(_thread_id : @threads.ThreadId) {
        Err(
          @threads.thread_error_host_failure("thread.join should not be used"),
        )
      },
      fn(_thread_id : @threads.ThreadId) { Ok(Some(42)) },
      fn(_thread_id : @threads.ThreadId) { Ok(()) },
      fn() { 0 },
    ),
    @threads.atomic_ops_unsupported(),
    @threads.mutex_ops_unsupported(),
  )
  debug_inspect(@threads.threads_spawn_join(threads, 1, 41), content="Ok(42)")
}
```

## threads_spawn_join_registered

Use static registry entries instead of raw `entry_id`.

```mbt check
///|
async test {
  let threads = @threads.multithread_platform(
    @threads.backend_web_worker(),
    @threads.thread_ops(
      fn(spec : @threads.SpawnSpec) { Ok(spec.entry_id) },
      fn(_thread_id : @threads.ThreadId) {
        Err(
          @threads.thread_error_host_failure("thread.join should not be used"),
        )
      },
      fn(_thread_id : @threads.ThreadId) { Ok(Some(42)) },
      fn(_thread_id : @threads.ThreadId) { Ok(()) },
      fn() { 0 },
    ),
    @threads.atomic_ops_unsupported(),
    @threads.mutex_ops_unsupported(),
  )
  debug_inspect(
    @threads.threads_spawn_join_registered(
      threads,
      @threads.registered_entry_increment(),
      41,
    ),
    content="Ok(42)",
  )
}
```

## threads_spawn_join_blocking

Use blocking join path in sync-only contexts (for example, wasm exports).

```mbt check
///|
test {
  let threads = @threads.multithread_platform(
    @threads.backend_native(),
    @threads.thread_ops(
      fn(_spec : @threads.SpawnSpec) { Ok(1) },
      fn(_thread_id : @threads.ThreadId) { Ok(9) },
      fn(_thread_id : @threads.ThreadId) { Ok(None) },
      fn(_thread_id : @threads.ThreadId) { Ok(()) },
      fn() { 0 },
    ),
    @threads.atomic_ops_unsupported(),
    @threads.mutex_ops_unsupported(),
  )
  debug_inspect(
    @threads.threads_spawn_join_blocking(threads, 1, 41),
    content="Ok(9)",
  )
}
```
