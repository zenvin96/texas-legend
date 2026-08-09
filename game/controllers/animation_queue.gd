class_name AnimationQueue
extends Node
## 动画队列（R-10.2.1 / R-7.4.2 四句话铁律）：
## 逻辑瞬时完成；表现按队列顺序播放；播放期间锁输入；动画可跳过。
## 步骤 = Callable，返回 float（等待秒数，已含速度缩放前的原始时长）或 null（立即完成）。

signal became_idle
signal step_started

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
				await get_tree().create_timer(scaled).timeout
	_skip_requested = false
	_running = false
	became_idle.emit()
