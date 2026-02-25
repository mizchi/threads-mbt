///|
extern "js" fn js_runtime_prefers_web_worker_backend() -> Bool =
  #| () => {
  #|   if (typeof window === "object" && window !== null && typeof window.document === "object") {
  #|     return true;
  #|   }
  #|   if (typeof Deno === "object" && Deno !== null) {
  #|     return true;
  #|   }
  #|   return false;
  #| }

///|
fn select_auto_backend_kind() -> ThreadBackendKind {
  if js_runtime_prefers_web_worker_backend() {
    backend_web_worker()
  } else {
    backend_node_worker()
  }
}
