class_name PokerMotion
extends RefCounted
## 牌桌动效的统一节奏与 Tween 工具。
##
## 约定：这里接收的 duration/delay 都是「正常速度」秒数；创建 Tween 时统一乘
## SettingsManager.anim_scale()。TableController 的 AnimationQueue 也对步骤等待使用同一
## 比例，因此快速/瞬间模式下表现与事件队列始终同步。

const INSTANT_THRESHOLD := 0.1

## —— 节奏表（Handoff Spec §9；「轮到你」到可行动必须 < 400 ms）——
const DEAL := 0.32  ## 发牌飞行
const DEAL_STAGGER := 0.04  ## 逐张错峰
const FLIP := 0.26  ## 公共牌翻面
const BET_CHIPS := 0.22  ## 下注筹码飞向底池
const POT_COLLECT := 0.38  ## 底池归拢到赢家
const ACTING_LOOP := 2.0  ## 行动席位呼吸一轮
const FOLD_DIM := 0.16  ## 弃牌席位压暗
const FOLD_ALPHA := 0.36  ## 弃牌后的席位透明度
const PANEL_OPEN := 0.18  ## 加注面板滑出


static func scaled(seconds: float) -> float:
	return maxf(seconds * SettingsManager.anim_scale(), 0.001)


static func is_instant() -> bool:
	return SettingsManager.anim_scale() <= INSTANT_THRESHOLD


## 席位压暗/复亮（§9 fold dim 160ms LINEAR）；瞬间模式直接落到目标值。
static func dim_to(item: Control, alpha: float, duration: float = FOLD_DIM) -> Tween:
	if is_instant():
		item.modulate.a = alpha
		return null
	var tween := item.create_tween()
	tween.tween_property(item, "modulate:a", alpha, scaled(duration)) \
		.set_trans(Tween.TRANS_LINEAR)
	return tween


## 沿二次贝塞尔弧线移动，同时缩放、旋转；完成后调用 on_arrive。
static func fly_arc(
	item: Control,
	start: Vector2,
	target: Vector2,
	duration: float,
	delay: float = 0.0,
	arc_height: float = 100.0,
	start_scale: Vector2 = Vector2.ONE,
	end_scale: Vector2 = Vector2.ONE,
	start_rotation: float = 0.0,
	on_arrive: Callable = Callable()
) -> Tween:
	item.position = start
	item.scale = start_scale
	item.rotation = start_rotation
	item.pivot_offset = item.size / 2.0
	var control := (start + target) / 2.0 + Vector2(0, -arc_height)
	var tween := item.create_tween().set_parallel(true)
	var move := tween.tween_method(
		func(t: float) -> void:
			if not is_instance_valid(item):
				return
			var inv := 1.0 - t
			item.position = inv * inv * start + 2.0 * inv * t * control + t * t * target,
		0.0, 1.0, scaled(duration))
	move.set_delay(scaled(delay)).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(item, "scale", end_scale, scaled(duration)) \
		.set_delay(scaled(delay)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(item, "rotation", 0.0, scaled(duration)) \
		.set_delay(scaled(delay)).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.chain().tween_callback(func() -> void:
		if on_arrive.is_valid():
			on_arrive.call())
	return tween


## 从横向压扁的状态翻到正面，用于牌到位后的揭示（§9 flip 260ms）。
static func flip_in(item: Control, duration: float = FLIP) -> Tween:
	item.pivot_offset = item.size / 2.0
	item.scale = Vector2(0.06, 1.0)
	item.modulate.a = 1.0
	if is_instant():
		item.scale = Vector2.ONE
		return null
	var tween := item.create_tween()
	tween.tween_property(item, "scale", Vector2.ONE, scaled(duration)) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return tween


## 一次强调回弹，适合赢家席位、底池数字和横幅。
static func pulse(item: Control, peak: float = 1.12, duration: float = 0.34) -> Tween:
	item.pivot_offset = item.size / 2.0
	item.scale = Vector2.ONE
	if is_instant():
		return null
	var half := scaled(duration) / 2.0
	var tween := item.create_tween()
	tween.tween_property(item, "scale", Vector2.ONE * peak, half) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(item, "scale", Vector2.ONE, half) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return tween


## 行动席位的克制呼吸（§9 acting highlight 2s 循环）：只动透明度与 4% 缩放。
static func breathe(item: Control) -> Tween:
	item.pivot_offset = item.size / 2.0
	item.scale = Vector2.ONE
	item.modulate = Color.WHITE
	if is_instant():
		return null
	var leg := scaled(ACTING_LOOP / 2.0)
	var tween := item.create_tween().set_loops()
	tween.tween_property(item, "scale", Vector2.ONE * 1.04, leg) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.parallel().tween_property(item, "modulate", Color(0.78, 1.0, 0.93, 1.0), leg)
	tween.tween_property(item, "scale", Vector2.ONE, leg) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.parallel().tween_property(item, "modulate", Color.WHITE, leg)
	return tween
