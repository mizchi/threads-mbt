#include <errno.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdlib.h>
#include <time.h>

#define ERR_INVALID_MEMORY_ID 101
#define ERR_INVALID_MEMORY_SIZE 102
#define ERR_INVALID_OFFSET 103
#define ERR_MEMORY_TABLE_FULL 104
#define ERR_ALLOC_FAILED 105
#define ERR_THREAD_CREATE_FAILED 201
#define ERR_THREAD_NOT_FOUND 202
#define ERR_THREAD_JOIN_FAILED 203
#define ERR_THREAD_DETACH_FAILED 204
#define ERR_THREAD_ALREADY_DETACHED 205
#define ERR_THREAD_TABLE_FULL 206

#define MAX_MEMORIES 64
#define MAX_THREADS 256
#define BENCH_SHARED_BYTES 64
#define BENCH_COUNTER_OFFSET 0
#define BENCH_MUTEX_OFFSET 4
#define BENCH_STARTARG_MEMORY_SHIFT 20
#define BENCH_STARTARG_ITER_MASK ((1u << BENCH_STARTARG_MEMORY_SHIFT) - 1u)

typedef struct {
  int used;
  int32_t memory_id;
  int32_t byte_length;
  _Atomic int32_t* cells;
} memory_slot_t;

typedef struct {
  int used;
  int detached;
  int done;
  pthread_t thread;
  int32_t entry_id;
  int32_t start_arg;
  int32_t result;
} thread_slot_t;

typedef struct {
  int slot_index;
} thread_arg_t;

static _Atomic int32_t g_last_error = 0;
static memory_slot_t g_memories[MAX_MEMORIES];
static pthread_mutex_t g_memories_mu = PTHREAD_MUTEX_INITIALIZER;
static thread_slot_t g_threads[MAX_THREADS];
static pthread_mutex_t g_threads_mu = PTHREAD_MUTEX_INITIALIZER;

uint64_t atomics_native_now_ms(void) {
  struct timespec ts;
  if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0) {
    return 0;
  }
  return ((uint64_t)ts.tv_sec * 1000u) + ((uint64_t)ts.tv_nsec / 1000000u);
}

static void set_error(int32_t code) {
  atomic_store_explicit(&g_last_error, code, memory_order_seq_cst);
}

static _Atomic int32_t* resolve_cell(
  int32_t memory_id,
  int32_t byte_length,
  int32_t offset
);

void atomics_native_error_clear(void) {
  set_error(0);
}

int32_t atomics_native_error_code(void) {
  return atomic_load_explicit(&g_last_error, memory_order_seq_cst);
}

static int32_t run_entry(int32_t entry_id, int32_t start_arg) {
  uint32_t packed = (uint32_t)start_arg;
  int32_t memory_id = (int32_t)(packed >> BENCH_STARTARG_MEMORY_SHIFT);
  int32_t iterations = (int32_t)(packed & BENCH_STARTARG_ITER_MASK);
  switch (entry_id) {
    case 0:
      return start_arg;
    case 1:
      return start_arg + 1;
    case 2:
      return start_arg * 2;
    case 10: {
      _Atomic int32_t* counter = resolve_cell(
        memory_id,
        BENCH_SHARED_BYTES,
        BENCH_COUNTER_OFFSET
      );
      if (counter == NULL) {
        return 0;
      }
      for (int32_t i = 0; i < iterations; i++) {
        atomic_fetch_add_explicit(counter, 1, memory_order_seq_cst);
      }
      return iterations;
    }
    case 11: {
      _Atomic int32_t* counter = resolve_cell(
        memory_id,
        BENCH_SHARED_BYTES,
        BENCH_COUNTER_OFFSET
      );
      _Atomic int32_t* mutex = resolve_cell(
        memory_id,
        BENCH_SHARED_BYTES,
        BENCH_MUTEX_OFFSET
      );
      if (counter == NULL || mutex == NULL) {
        return 0;
      }
      struct timespec req;
      req.tv_sec = 0;
      req.tv_nsec = 1000000; /* 1ms */
      for (int32_t i = 0; i < iterations; i++) {
        while (1) {
          int32_t expect = 0;
          if (atomic_compare_exchange_strong_explicit(
            mutex,
            &expect,
            1,
            memory_order_seq_cst,
            memory_order_seq_cst
          )) {
            break;
          }
          while (nanosleep(&req, &req) == -1 && errno == EINTR) {
          }
        }
        int32_t current = atomic_load_explicit(counter, memory_order_seq_cst);
        atomic_store_explicit(counter, current + 1, memory_order_seq_cst);
        atomic_store_explicit(mutex, 0, memory_order_seq_cst);
      }
      return iterations;
    }
    default:
      return start_arg;
  }
}

static memory_slot_t* find_or_create_memory(int32_t memory_id, int32_t byte_length) {
  if (memory_id < 0) {
    set_error(ERR_INVALID_MEMORY_ID);
    return NULL;
  }
  if (byte_length <= 0 || (byte_length % 4) != 0) {
    set_error(ERR_INVALID_MEMORY_SIZE);
    return NULL;
  }

  pthread_mutex_lock(&g_memories_mu);

  int free_index = -1;
  for (int i = 0; i < MAX_MEMORIES; i++) {
    if (g_memories[i].used && g_memories[i].memory_id == memory_id) {
      if (g_memories[i].byte_length != byte_length) {
        pthread_mutex_unlock(&g_memories_mu);
        set_error(ERR_INVALID_MEMORY_SIZE);
        return NULL;
      }
      memory_slot_t* slot = &g_memories[i];
      pthread_mutex_unlock(&g_memories_mu);
      return slot;
    }
    if (!g_memories[i].used && free_index < 0) {
      free_index = i;
    }
  }

  if (free_index < 0) {
    pthread_mutex_unlock(&g_memories_mu);
    set_error(ERR_MEMORY_TABLE_FULL);
    return NULL;
  }

  size_t cell_count = (size_t)byte_length / 4;
  _Atomic int32_t* cells = (_Atomic int32_t*)calloc(cell_count, sizeof(_Atomic int32_t));
  if (cells == NULL) {
    pthread_mutex_unlock(&g_memories_mu);
    set_error(ERR_ALLOC_FAILED);
    return NULL;
  }

  g_memories[free_index].used = 1;
  g_memories[free_index].memory_id = memory_id;
  g_memories[free_index].byte_length = byte_length;
  g_memories[free_index].cells = cells;
  memory_slot_t* out = &g_memories[free_index];

  pthread_mutex_unlock(&g_memories_mu);
  return out;
}

static _Atomic int32_t* resolve_cell(
  int32_t memory_id,
  int32_t byte_length,
  int32_t offset
) {
  memory_slot_t* slot = find_or_create_memory(memory_id, byte_length);
  if (slot == NULL) {
    return NULL;
  }
  if (offset < 0 || (offset % 4) != 0 || offset + 4 > slot->byte_length) {
    set_error(ERR_INVALID_OFFSET);
    return NULL;
  }
  return &slot->cells[offset / 4];
}

static void* thread_main(void* raw_arg) {
  thread_arg_t* arg = (thread_arg_t*)raw_arg;
  int slot_index = arg->slot_index;
  free(arg);

  pthread_mutex_lock(&g_threads_mu);
  int32_t entry_id = g_threads[slot_index].entry_id;
  int32_t start_arg = g_threads[slot_index].start_arg;
  pthread_mutex_unlock(&g_threads_mu);

  int32_t result = run_entry(entry_id, start_arg);

  pthread_mutex_lock(&g_threads_mu);
  g_threads[slot_index].result = result;
  g_threads[slot_index].done = 1;
  if (g_threads[slot_index].detached) {
    g_threads[slot_index].used = 0;
    g_threads[slot_index].detached = 0;
    g_threads[slot_index].done = 0;
  }
  pthread_mutex_unlock(&g_threads_mu);
  return NULL;
}

int32_t atomics_native_spawn(int32_t entry_id, int32_t start_arg) {
  pthread_mutex_lock(&g_threads_mu);

  int slot_index = -1;
  for (int i = 0; i < MAX_THREADS; i++) {
    if (!g_threads[i].used) {
      slot_index = i;
      g_threads[i].used = 1;
      g_threads[i].detached = 0;
      g_threads[i].done = 0;
      g_threads[i].entry_id = entry_id;
      g_threads[i].start_arg = start_arg;
      g_threads[i].result = 0;
      break;
    }
  }

  pthread_mutex_unlock(&g_threads_mu);

  if (slot_index < 0) {
    set_error(ERR_THREAD_TABLE_FULL);
    return 0;
  }

  thread_arg_t* arg = (thread_arg_t*)malloc(sizeof(thread_arg_t));
  if (arg == NULL) {
    pthread_mutex_lock(&g_threads_mu);
    g_threads[slot_index].used = 0;
    pthread_mutex_unlock(&g_threads_mu);
    set_error(ERR_ALLOC_FAILED);
    return 0;
  }
  arg->slot_index = slot_index;

  int create_status = pthread_create(&g_threads[slot_index].thread, NULL, thread_main, arg);
  if (create_status != 0) {
    free(arg);
    pthread_mutex_lock(&g_threads_mu);
    g_threads[slot_index].used = 0;
    pthread_mutex_unlock(&g_threads_mu);
    set_error(ERR_THREAD_CREATE_FAILED);
    return 0;
  }

  return slot_index + 1;
}

int32_t atomics_native_join(int32_t thread_id) {
  if (thread_id <= 0 || thread_id > MAX_THREADS) {
    set_error(ERR_THREAD_NOT_FOUND);
    return 0;
  }

  int slot_index = thread_id - 1;
  pthread_t thread;

  pthread_mutex_lock(&g_threads_mu);
  if (!g_threads[slot_index].used) {
    pthread_mutex_unlock(&g_threads_mu);
    set_error(ERR_THREAD_NOT_FOUND);
    return 0;
  }
  if (g_threads[slot_index].detached) {
    pthread_mutex_unlock(&g_threads_mu);
    set_error(ERR_THREAD_ALREADY_DETACHED);
    return 0;
  }
  thread = g_threads[slot_index].thread;
  pthread_mutex_unlock(&g_threads_mu);

  int join_status = pthread_join(thread, NULL);
  if (join_status != 0) {
    set_error(ERR_THREAD_JOIN_FAILED);
    return 0;
  }

  pthread_mutex_lock(&g_threads_mu);
  int32_t result = g_threads[slot_index].result;
  g_threads[slot_index].used = 0;
  g_threads[slot_index].detached = 0;
  g_threads[slot_index].done = 0;
  g_threads[slot_index].result = 0;
  pthread_mutex_unlock(&g_threads_mu);

  return result;
}

int32_t atomics_native_detach(int32_t thread_id) {
  if (thread_id <= 0 || thread_id > MAX_THREADS) {
    set_error(ERR_THREAD_NOT_FOUND);
    return 0;
  }

  int slot_index = thread_id - 1;

  pthread_mutex_lock(&g_threads_mu);
  if (!g_threads[slot_index].used) {
    pthread_mutex_unlock(&g_threads_mu);
    set_error(ERR_THREAD_NOT_FOUND);
    return 0;
  }
  if (g_threads[slot_index].detached) {
    pthread_mutex_unlock(&g_threads_mu);
    set_error(ERR_THREAD_ALREADY_DETACHED);
    return 0;
  }
  pthread_t thread = g_threads[slot_index].thread;
  pthread_mutex_unlock(&g_threads_mu);

  int detach_status = pthread_detach(thread);
  if (detach_status != 0) {
    set_error(ERR_THREAD_DETACH_FAILED);
    return 0;
  }

  pthread_mutex_lock(&g_threads_mu);
  g_threads[slot_index].detached = 1;
  if (g_threads[slot_index].done) {
    g_threads[slot_index].used = 0;
    g_threads[slot_index].detached = 0;
    g_threads[slot_index].done = 0;
    g_threads[slot_index].result = 0;
  }
  pthread_mutex_unlock(&g_threads_mu);

  return 1;
}

int32_t atomics_native_current_thread_id(void) {
  uintptr_t value = (uintptr_t)pthread_self();
  return (int32_t)(value & 0x7fffffffU);
}

int32_t atomics_native_load_i32(int32_t memory_id, int32_t byte_length, int32_t offset) {
  _Atomic int32_t* cell = resolve_cell(memory_id, byte_length, offset);
  if (cell == NULL) {
    return 0;
  }
  return atomic_load_explicit(cell, memory_order_seq_cst);
}

int32_t atomics_native_store_i32(
  int32_t memory_id,
  int32_t byte_length,
  int32_t offset,
  int32_t value
) {
  _Atomic int32_t* cell = resolve_cell(memory_id, byte_length, offset);
  if (cell == NULL) {
    return 0;
  }
  atomic_store_explicit(cell, value, memory_order_seq_cst);
  return 1;
}

int32_t atomics_native_add_i32(
  int32_t memory_id,
  int32_t byte_length,
  int32_t offset,
  int32_t delta
) {
  _Atomic int32_t* cell = resolve_cell(memory_id, byte_length, offset);
  if (cell == NULL) {
    return 0;
  }
  return atomic_fetch_add_explicit(cell, delta, memory_order_seq_cst);
}

int32_t atomics_native_compare_exchange_i32(
  int32_t memory_id,
  int32_t byte_length,
  int32_t offset,
  int32_t expect,
  int32_t next
) {
  _Atomic int32_t* cell = resolve_cell(memory_id, byte_length, offset);
  if (cell == NULL) {
    return 0;
  }
  int32_t observed = expect;
  atomic_compare_exchange_strong_explicit(
    cell,
    &observed,
    next,
    memory_order_seq_cst,
    memory_order_seq_cst
  );
  return observed;
}

int32_t atomics_native_wait_i32(
  int32_t memory_id,
  int32_t byte_length,
  int32_t offset,
  int32_t expect,
  int64_t timeout_ns
) {
  _Atomic int32_t* cell = resolve_cell(memory_id, byte_length, offset);
  if (cell == NULL) {
    return 0;
  }

  int32_t current = atomic_load_explicit(cell, memory_order_seq_cst);
  if (current != expect) {
    return 1; /* WaitNotEqual */
  }

  if (timeout_ns == 0) {
    return 2; /* WaitTimedOut */
  }

  const int64_t sleep_ns = 1000000; /* 1ms */
  int64_t elapsed_ns = 0;
  struct timespec req;
  req.tv_sec = 0;
  req.tv_nsec = sleep_ns;

  while (1) {
    current = atomic_load_explicit(cell, memory_order_seq_cst);
    if (current != expect) {
      return 0; /* WaitOk */
    }

    if (timeout_ns >= 0 && elapsed_ns >= timeout_ns) {
      return 2; /* WaitTimedOut */
    }

    while (nanosleep(&req, &req) == -1 && errno == EINTR) {
    }

    if (timeout_ns >= 0) {
      elapsed_ns += sleep_ns;
    }
  }
}

int32_t atomics_native_notify_one_i32(int32_t memory_id, int32_t byte_length, int32_t offset) {
  _Atomic int32_t* cell = resolve_cell(memory_id, byte_length, offset);
  if (cell == NULL) {
    return 0;
  }
  (void)cell;
  return 0;
}

int32_t atomics_native_notify_all_i32(int32_t memory_id, int32_t byte_length, int32_t offset) {
  _Atomic int32_t* cell = resolve_cell(memory_id, byte_length, offset);
  if (cell == NULL) {
    return 0;
  }
  (void)cell;
  return 0;
}

int32_t atomics_native_mutex_lock(int32_t memory_id, int32_t byte_length, int32_t offset) {
  _Atomic int32_t* cell = resolve_cell(memory_id, byte_length, offset);
  if (cell == NULL) {
    return 0;
  }

  struct timespec req;
  req.tv_sec = 0;
  req.tv_nsec = 1000000; /* 1ms */

  while (1) {
    int32_t expect = 0;
    if (atomic_compare_exchange_strong_explicit(
      cell,
      &expect,
      1,
      memory_order_seq_cst,
      memory_order_seq_cst
    )) {
      return 1;
    }
    while (nanosleep(&req, &req) == -1 && errno == EINTR) {
    }
  }
}

int32_t atomics_native_mutex_try_lock(int32_t memory_id, int32_t byte_length, int32_t offset) {
  _Atomic int32_t* cell = resolve_cell(memory_id, byte_length, offset);
  if (cell == NULL) {
    return 0;
  }
  int32_t expect = 0;
  return atomic_compare_exchange_strong_explicit(
    cell,
    &expect,
    1,
    memory_order_seq_cst,
    memory_order_seq_cst
  ) ? 1 : 0;
}

int32_t atomics_native_mutex_unlock(int32_t memory_id, int32_t byte_length, int32_t offset) {
  _Atomic int32_t* cell = resolve_cell(memory_id, byte_length, offset);
  if (cell == NULL) {
    return 0;
  }
  atomic_store_explicit(cell, 0, memory_order_seq_cst);
  return 1;
}
