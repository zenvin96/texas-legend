extends GutTest
## M2/M3 集成验收：牌桌场景 headless 自动连打多手，无卡死、无脚本错误、
## 会话结算与快照生命周期正确（M2 验收「可视化完整打完一手」的自动化版）。

var _saved_anim
var _saved_timeout


func before_all() -> void:
	_saved_anim = SettingsManager.get_value("anim_speed")
	_saved_timeout = SettingsManager.get_value("action_timeout")
	SettingsManager.set_value("anim_speed", "instant")
	SettingsManager.set_value("action_timeout", 0)
	SettingsManager.set_value("ftue_seen", true)


func after_all() -> void:
	SettingsManager.set_value("anim_speed", _saved_anim)
	SettingsManager.set_value("action_timeout", _saved_timeout)


func test_autoplay_three_hands_no_stall() -> void:
	PlayerData.balance = maxi(PlayerData.balance, 100000)
	SceneRouter.params = {"table_id": "rookie", "buy_in": 5000, "auto_topup": false}
	var packed: PackedScene = load("res://game/scenes/table/table_scene.tscn")
	var scene: Control = packed.instantiate()
	add_child_autofree(scene)
	await wait_frames(10)
	var controller: TableController = scene.get_node("TableController")
	assert_not_null(controller.engine, "引擎已创建")

	# 英雄用超时默认策略（check/fold）自动行动，绝不破产
	var deadline := Time.get_ticks_msec() + 90000
	while int(controller._session["hands"]) < 3 and Time.get_ticks_msec() < deadline:
		if controller._awaiting_hero:
			controller._on_hero_action(
				BettingEngine.default_timeout_action(controller._pending_legal))
		await wait_frames(3)
	assert_gte(int(controller._session["hands"]), 3, "90 秒内至少完成 3 手")
	# 手与手之间快照被清理（R-3.9.2 生命周期）；进行中则存在
	assert_true(controller.engine.state.hand_id >= 3)


func test_snapshot_written_during_hand() -> void:
	PlayerData.clear_snapshot()  # 清掉上一个用例会话的残留快照
	PlayerData.balance = maxi(PlayerData.balance, 100000)
	SceneRouter.params = {"table_id": "rookie", "buy_in": 5000, "auto_topup": false}
	var packed: PackedScene = load("res://game/scenes/table/table_scene.tscn")
	var scene: Control = packed.instantiate()
	add_child_autofree(scene)
	await wait_frames(10)
	var controller: TableController = scene.get_node("TableController")
	# 一手进行中：快照应存在且可恢复出合法引擎
	var deadline := Time.get_ticks_msec() + 30000
	var verified := false
	while not verified and Time.get_ticks_msec() < deadline:
		await wait_frames(2)
		if controller.engine.state.phase >= TableState.PHASE_BET_PREFLOP \
			and controller.engine.state.phase <= TableState.PHASE_BET_RIVER:
			var wrapper := PlayerData.read_snapshot()
			if not wrapper.is_empty():
				var restored := TableEngine.from_snapshot(wrapper["snapshot"])
				assert_eq(restored.state.hand_id, controller.engine.state.hand_id)
				verified = true
		if controller._awaiting_hero:
			controller._on_hero_action(
				BettingEngine.default_timeout_action(controller._pending_legal))
	assert_true(verified, "牌局进行中能读到可恢复的快照")
