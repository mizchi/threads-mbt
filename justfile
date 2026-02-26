# MoonBit Project Commands

# Default target (js for browser compatibility)
target := "js"

# Default task: check and test
default: check test

# Format code
fmt:
    moon fmt

# Type check
check:
    moon check --deny-warn --target {{target}}

# Guard against dynamic code-eval based dispatch injection
check-no-dynamic-eval:
    ./scripts/check_no_dynamic_eval.sh

# Run tests
test:
    moon test --target {{target}}

# Update snapshot tests
test-update:
    moon test --update --target {{target}}

# Run unified example
run:
    moon run src/examples/unified --target {{target}}

# Generate type definition files
info:
    moon info

# Clean build artifacts
clean:
    moon clean

# Pre-release check
release-check: fmt info check-no-dynamic-eval check test

# Pre-release check on all supported targets
release-check-all:
    just release-check
    just target=native check test

# Probe WASI threads + wasm atomics with wasmtime flags
experimental-wasi-threads-probe:
    ./scripts/run_wasi_threads_probe.sh

# Probe the MoonBit wasi backend (spawn + wait path) with wasmtime flags
experimental-wasi-backend-probe:
    ./scripts/run_wasi_backend_probe.sh

# Run WASI integration tests (requires wasmtime + wasm-tools)
test-wasi:
    ./scripts/run_wasi_tests.sh

# Run threading benchmark on native/js/wasi and save JSON result
bench-threading:
    ./scripts/run_threading_bench.sh

# Run browser WebWorker benchmark via Playwright and save JSON result
bench-threading-browser:
    ./scripts/run_threading_bench_browser.sh

# Compare two benchmark result files (defaults to latest two)
bench-threading-compare:
    ./scripts/compare_threading_bench_results.sh
