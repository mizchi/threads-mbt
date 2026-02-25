# mizchi/threads

Experimental multithread abstraction layer for MoonBit.

## Package

- `mizchi/threads`

## Included Structure

- Library package under `src/`
- Executable package under `src/main/`
- Test, benchmark, and doc-test examples

## Quick Example

```mbt
import {
  "mizchi/threads" @threads,
}

let t = @threads.threads_for_backend(@threads.backend_node_worker())
inspect(t.backend_kind, content="BackendNodeWorker")
```
