extends SceneTree
## CLI 文字版牌局（R-10.1.6）：证明 Core 层零 UI 依赖。
## 运行：godot --headless --path . --script res://tools/cli_table.gd
## 6 人桌，随机行动的假 AI 打完整一手，纯文本输出事件流。

var _names := ["英雄", "岩石老王", "紧凶小李", "松凶阿飞", "跟注站大姐", "疯子小钢炮"]


func _initialize() -> void:
	var seed_value := 20260809
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		seed_value = int(args[0])
	print("=== Pocket Hold'em CLI 牌局（seed=%d）===" % seed_value)

	var engine := TableEngine.new(6, seed_value)
	engine.state.sb_amount = 50
	engine.state.bb_amount = 100
	engine.event_sink = _on_event
	for i in 6:
		engine.sit_player(i, _names[i], 10000, i != 0)

	var acted := engine.start_hand()
	assert(acted, "开局失败")

	# 事件驱动主循环：引擎停在 ActionRequested，由外部（这里是随机策略）喂动作
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 99
	var guard := 0
	while engine.state.phase != TableState.PHASE_HAND_END and guard < 200:
		guard += 1
		var seat := engine.state.action_seat
		var action := _random_action(engine.get_legal_actions(seat), rng)
		var result := engine.apply_action(seat, action)
		assert(result["ok"], "引擎拒绝了合法集合内的动作: %s" % result["error"])
	print("\n=== 一手结束，事件共 %d 条 ===" % engine.hand_events.size())
	quit(0)


func _random_action(legal: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	# 简单随机策略：40% 过牌/跟注、25% 弃牌、35% 下注/加注
	var roll := rng.randf()
	if roll < 0.25 and legal["to_call"] > 0:
		return {"type": "fold"}
	if legal["can_bet"] and roll >= 0.65:
		var amount: int = clampi(int(legal["bet_min"]) * 2, legal["bet_min"], legal["bet_max"])
		return {"type": "bet", "amount": amount}
	if legal["can_raise"] and roll >= 0.65:
		return {"type": "raise", "amount": legal["raise_min_to"]}
	if legal["can_check"]:
		return {"type": "check"}
	if legal["can_call"]:
		return {"type": "call"}
	return {"type": "fold"}


func _on_event(event: Dictionary) -> void:
	var t: String = event["type"]
	match t:
		GameEvents.HAND_STARTED:
			print("\n—— 第 %d 手 | 按钮位 %d | 盲注 %d/%d ——" % [
				event["hand_id"], event["button"], event["sb"], event["bb"]])
			for info: Dictionary in event["seats"]:
				print("  座位%d %s：%d 筹码" % [info["seat"], info["name"], info["stack"]])
		GameEvents.BLINDS_POSTED:
			for p: Dictionary in event["posts"]:
				print("[盲注] 座位%d 下 %s %d%s" % [
					p["seat"], p["kind"].to_upper(), p["amount"],
					"（all-in）" if p["all_in"] else ""])
		GameEvents.HOLE_CARDS_DEALT:
			var mine: Array = event["cards"].get("0", [])
			print("[发牌] 我的底牌：%s（其余各家已发，暗牌）" % " ".join(mine))
		GameEvents.ACTION_REQUESTED:
			var l: Dictionary = event["legal"]
			print("[轮到] 座位%d（需跟 %d）" % [event["seat"], l["to_call"]])
		GameEvents.ACTION_TAKEN:
			var extra := ""
			if event["paid"] > 0:
				extra = " %d（本街累计 %d）" % [event["paid"], event["bet_to"]]
			print("  座位%d：%s%s%s" % [
				event["seat"], event["action"].to_upper(), extra,
				" ALL-IN!" if event["all_in"] else ""])
		GameEvents.STREET_ADVANCED:
			var tag := "（自动发牌）" if event["run_out"] else ""
			print("[%s]%s %s" % [event["street"].to_upper(), tag, " ".join(event["cards"])])
		GameEvents.UNCALLED_BET_RETURNED:
			print("[退回] 座位%d 收回未被跟注的 %d" % [event["seat"], event["amount"]])
		GameEvents.SHOWDOWN_STARTED:
			print("[摊牌] 顺序：%s" % str(event["order"]))
		GameEvents.HOLE_CARDS_REVEALED:
			var name_part := ""
			if event["hand_name_key"] != "":
				name_part = " → %s" % event["hand_name_key"]
			print("  座位%d 亮牌 %s%s" % [event["seat"], " ".join(event["cards"]), name_part])
		GameEvents.POT_AWARDED:
			var pot_name := "主池" if event["pot_index"] == 0 else "边池%d" % event["pot_index"]
			for share: Dictionary in event["shares"]:
				print("[派彩] %s %d → 座位%d 得 %d" % [
					pot_name, event["amount"], share["seat"], share["amount"]])
		GameEvents.HAND_ENDED:
			var s: Dictionary = event["summary"]
			print("[结束] 赢家：%s | 盈亏：%s" % [str(s["winners"]), str(s["net"])])
