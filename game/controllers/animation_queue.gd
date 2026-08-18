class_name AnimationQueue
extends Node
## 动画队列（R-10.2.1 / R-7.4.2 四句话铁律）：
## 逻辑瞬时完成；表现按队列顺序播放；播放期间锁输入；动画可跳过。
## 步骤 = Callable，返回 float（等待秒数，已含速度缩放前的原始时长）或 null（立即完成）。

signal became_idle
signal step_started
signal skip_requested

var _queue: Array[Callable] = []
var _running := false
var _skip_requested := false


func enqueue(step: Callable) -> void:
	_queue.append(step)
	if not _running:
		_run()


## 立即完成所有排队动画（跳过演出，逻辑状态不受影响）
func skip_all() -> void:
	_skip_requested = true
	skip_requested.emit()
	if not is_busy():
		_skip_requested = false
		became_idle.emit()


func is_busy() -> bool:
	return _running or not _queue.is_empty()


func clear() -> void:
	_queue.clear()
	_skip_requested = false


func _run() -> void:
	_running = true
	while not _queue.is_empty():
		var step: Callable = _queue.pop_front()
		step_started.emit()
		var result = step.call()
		if result is float and result > 0.0 and not _skip_requested:
			var scaled: float = result * SettingsManager.anim_scale()
			if scaled > 0.01:
				await _wait_or_skip(scaled)
	_skip_requested = false
	_running = false
	became_idle.emit()


## SceneTreeTimer 启动后无法取消；用短生命周期 Timer + 每帧检查，保证 skip_all()
## 能在下一帧打断「当前步骤」的等待，而不只是跳过后续步骤。
func _wait_or_skip(seconds: float) -> void:
	var tree := get_tree()
	if tree == null:
		return
	var timer := Timer.new()
	timer.one_shot = true
	add_child(timer)
	timer.start(seconds)
	while timer.time_left > 0.0 and not _skip_requested and is_inside_tree():
		await tree.process_frame
	timer.stop()
	timer.queue_free()
