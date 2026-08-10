extends GutTest


func test_skip_interrupts_current_wait_and_runs_remaining_steps() -> void:
	var queue := AnimationQueue.new()
	add_child_autofree(queue)
	var steps: Array[int] = []
	queue.enqueue(func() -> float:
		steps.append(1)
		return 1.0)
	queue.enqueue(func() -> float:
		steps.append(2)
		return 1.0)
	await wait_process_frames(1)
	var started := Time.get_ticks_msec()
	queue.skip_all()
	# 不直接等待 became_idle：信号会在 AnimationQueue 的调用栈里恢复协程，
	# GUT 若随即回收 autofree 节点，会触发 Godot 的“对象仍锁定”保护。
	while queue.is_busy():
		await wait_process_frames(1)
	var elapsed := Time.get_ticks_msec() - started
	assert_eq(steps, [1, 2], "跳过表现不能丢掉负责落最终状态的步骤")
	assert_lt(elapsed, 250, "skip_all 应在下一帧打断当前等待")
	assert_false(queue.is_busy())
