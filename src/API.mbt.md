# API Documentation

This file contains executable doc tests using `mbt test` blocks.

## threads_for_backend

Create a platform from an explicit backend kind.

```mbt check
///|
test {
  let threads = threads_for_backend(backend_node_worker())
  inspect(threads.backend_kind, content="BackendNodeWorker")
}
```

## shared_start_arg_encode / decode

Encode/decode packed `start_arg` for shared-memory style entries (`entry_id=10/11`).

```mbt check
///|
test {
  let encoded = shared_start_arg_encode(700, 123).unwrap()
  let decoded = shared_start_arg_decode(encoded)
  assert_eq(decoded.memory_id, 700)
  assert_eq(decoded.local_arg, 123)
}
```

## threads_spawn_join

Run spawn/join with portable semantics (uses async join path on web backend).

```mbt check
///|
async test {
  let threads = multithread_platform(
    backend_web_worker(),
    thread_ops(
      fn(_spec : SpawnSpec) { Ok(9) },
      fn(_thread_id : ThreadId) {
        Err(thread_error_host_failure("thread.join should not be used"))
      },
      fn(_thread_id : ThreadId) { Ok(Some(42)) },
      fn(_thread_id : ThreadId) { Ok(()) },
      fn() { 0 },
    ),
    atomic_ops_unsupported(),
    mutex_ops_unsupported(),
  )
  inspect(threads_spawn_join(threads, 1, 41), content="Ok(42)")
}
```

## threads_spawn_join_registered

Use static registry entries instead of raw `entry_id`.

```mbt check
///|
async test {
  let threads = multithread_platform(
    backend_web_worker(),
    thread_ops(
      fn(spec : SpawnSpec) { Ok(spec.entry_id) },
      fn(_thread_id : ThreadId) {
        Err(thread_error_host_failure("thread.join should not be used"))
      },
      fn(_thread_id : ThreadId) { Ok(Some(42)) },
      fn(_thread_id : ThreadId) { Ok(()) },
      fn() { 0 },
    ),
    atomic_ops_unsupported(),
    mutex_ops_unsupported(),
  )
  inspect(
    threads_spawn_join_registered(threads, registered_entry_increment(), 41),
    content="Ok(42)",
  )
}
```

## threads_spawn_join_blocking

Use blocking join path in sync-only contexts (for example, wasm exports).

```mbt check
///|
test {
  let threads = multithread_platform(
    backend_native(),
    thread_ops(
      fn(_spec : SpawnSpec) { Ok(1) },
      fn(_thread_id : ThreadId) { Ok(9) },
      fn(_thread_id : ThreadId) { Ok(None) },
      fn(_thread_id : ThreadId) { Ok(()) },
      fn() { 0 },
    ),
    atomic_ops_unsupported(),
    mutex_ops_unsupported(),
  )
  inspect(threads_spawn_join_blocking(threads, 1, 41), content="Ok(9)")
}
```
