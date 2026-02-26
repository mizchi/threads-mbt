///|
fn select_auto_backend_kind() -> @types.ThreadBackendKind {
  @types.backend_wasi_threads()
}
