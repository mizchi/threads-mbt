///|
test "task_semaphore provides mutex-like try_acquire/release" {
  let sem = task_semaphore(1)
  assert_eq(task_semaphore_try_acquire(sem), true)
  assert_eq(task_semaphore_try_acquire(sem), false)
  task_semaphore_release(sem)
  assert_eq(task_semaphore_try_acquire(sem), true)
}

///|
async test "task_cond signal wakes one waiter" {
  @async.with_timeout(1000, () => {
    @async.with_task_group(root => {
      let cond = task_cond()
      let sem = task_semaphore(1, initial_value=0)
      root.spawn_bg(() => {
        task_cond_wait(cond)
        task_semaphore_release(sem)
      })
      @async.sleep(50)
      task_cond_signal(cond)
      task_semaphore_acquire(sem)
    })
  })
}

///|
async test "task_cond broadcast wakes all waiters" {
  @async.with_timeout(1000, () => {
    @async.with_task_group(root => {
      let cond = task_cond()
      let sem = task_semaphore(2, initial_value=0)
      for _ in 0..<2 {
        root.spawn_bg(() => {
          task_cond_wait(cond)
          task_semaphore_release(sem)
        })
      }
      @async.sleep(50)
      task_cond_broadcast(cond)
      task_semaphore_acquire(sem)
      task_semaphore_acquire(sem)
    })
  })
}
