# Public API Surface Review

Updated: 2026-02-25

## Scope

This review focuses on user-facing API ergonomics for `mizchi/threads`.
Low-level backend contract APIs remain intentionally exposed for backend work.

## Findings (User Perspective)

1. API entrypoint was unclear
- Before: users had to choose among many `multithread_platform_*` and join variants.
- Risk: first-use friction and environment-specific branching in application code.

2. Spawn/join flow required too many low-level calls
- Before: `spawn_spec(...)` + `(platform.thread.spawn)` + `thread_join_portable(...)`.
- Risk: repeated boilerplate and inconsistent error handling patterns.

3. Packed `start_arg` convention was undocumented as an API
- Before: `memory_id << 20 | local_arg` appeared in examples but had no helper.
- Risk: inconsistent encoding and accidental out-of-range values.

## Changes Applied

### Recommended user-facing aliases

- `threads_auto()`
- `threads_for_backend(...)`
- `threads_backend_kind(...)`
- `threads_spawn(...)`
- `threads_spawn_registered(...)`
- `threads_join(...)`
- `threads_spawn_join(...)`
- `threads_spawn_join_registered(...)`
- `threads_join_blocking(...)`
- `threads_spawn_join_blocking(...)`
- `threads_spawn_join_registered_blocking(...)`
- `registered_entry_*()`
- `registered_entry_to_id(...)`
- `shared_start_arg_encode(...)`
- `shared_start_arg_decode(...)`

### Policy

- Application code should prefer `threads_*` aliases.
- Contract-level APIs (`multithread_platform*`, `thread_ops`, `atomic_wait_i32`, etc.)
  are treated as advanced APIs for backend development and tests.
- Dynamic runtime dispatch-source injection is out of scope for public API
  (security policy: no `eval` / `new Function` based entry registration).

### Examples alignment

All example packages under `src/examples/*` were updated to prefer the alias layer.
This keeps main application logic backend-agnostic by default.

## Minimal Recommended Pattern

```mbt
let threads = @threads.threads_auto()
let result = @threads.threads_spawn_join(threads, 1, 41).unwrap()
```
