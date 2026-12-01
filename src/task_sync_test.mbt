///|
test "task_semaphore provides mutex-like try_acquire/release" {
  let sem = @threads.task_semaphore(1)
  assert_eq(@threads.task_semaphore_try_acquire(sem), true)
  assert_eq(@threads.task_semaphore_try_acquire(sem), false)
  @threads.task_semaphore_release(sem)
  assert_eq(@threads.task_semaphore_try_acquire(sem), true)
}

///|
async test "task_cond signal wakes one waiter" {
  @async.with_timeout(1000, () => {
    @async.with_task_group(root => {
      let cond = @threads.task_cond()
      let sem = @threads.task_semaphore(1, initial_value=0)
      root.spawn_bg(() => {
        @threads.task_cond_wait(cond)
        @threads.task_semaphore_release(sem)
      })
      @async.sleep(50)
      @threads.task_cond_signal(cond)
      @threads.task_semaphore_acquire(sem)
    })
  })
}

///|
async test "task_cond broadcast wakes all waiters" {
  @async.with_timeout(1000, () => {
    @async.with_task_group(root => {
      let cond = @threads.task_cond()
      let sem = @threads.task_semaphore(2, initial_value=0)
      for _ in 0..<2 {
        root.spawn_bg(() => {
          @threads.task_cond_wait(cond)
          @threads.task_semaphore_release(sem)
        })
      }
      @async.sleep(50)
      @threads.task_cond_broadcast(cond)
      @threads.task_semaphore_acquire(sem)
      @threads.task_semaphore_acquire(sem)
    })
  })
}
