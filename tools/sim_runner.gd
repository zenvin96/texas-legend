extends SceneTree
## AI vs AI headless 万手模拟（TC-E1/E2 验收 + R-13.3 调参报表）。
## 运行：godot --headless --path . --script res://tools/sim_runner.gd -- [手数] [seed]
## 断言：零非法动作、零异常、筹码守恒（含补码核算）。
## 输出：各原型 VPIP / PFR / 盈亏（对照 PRD 18.2 表 6 目标区间）。

const BB := 100
const BUY_IN := 100 * BB


func _initialize() -> void:
	var hands_target := 10000
	var seed_value := 20260809
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		hands_target = int(args[0])
	if args.size() >= 2:
		seed_value = int(args[1])

	# 载入数据（Core 不读文件，由调用方注入——R-10.1.1）
	AIPolicy.load_preflop_ranks(FileAccess.get_file_as_string("res://data/preflop_ranks.json"))
	var profiles_data: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/ai_profiles.json"))
	var archetypes: Dictionary = profiles_data["archetypes"]

	var engine := TableEngine.new(6, seed_value)
	engine.state.sb_amount = BB / 2
	engine.state.bb_amount = BB
	# 5 个原型各一个实例（R-5.2.1 同桌不重复原型），座位 5 留空
	var keys: Array = ["nit", "tag", "lag", "station", "maniac"]
	var seat_profiles := {}
	for i in keys.size():
		var inst := AIPolicy.instantiate_profile(archetypes[keys[i]], engine.rng_ai)
		seat_profiles[i] = inst
		engine.sit_player(i, keys[i], BUY_IN, true, keys[i])

	var stats := {}
	for i in keys.size():
		stats[i] = {
			"archetype": keys[i], "hands": 0, "vpip": 0, "pfr": 0,
			"net": 0, "rebuys": 0, "illegal": 0,
		}
	var chips_injected := keys.size() * BUY_IN

	var t0 := Time.get_ticks_msec()
	var hands_done := 0
	while hands_done < hands_target:
		if not engine.start_hand():
			break
		var vpip_flag := {}
		var pfr_flag := {}
		var guard := 0
		while engine.state.phase != TableState.PHASE_HAND_END and guard < 500:
			guard += 1
			var seat := engine.state.action_seat
			var legal := engine.get_legal_actions(seat)
			var obs := engine.get_observation(seat)
			var action := AIPolicy.decide(obs, legal, seat_profiles[seat], engine.rng_ai)
			var result := engine.apply_action(seat, action)
			if not result["ok"]:
				stats[seat]["illegal"] += 1
				push_error("非法动作: 座位%d %s → %s" % [seat, str(action), result["error"]])
				result = engine.apply_action(seat, BettingEngine.default_timeout_action(legal))
				assert(result["ok"])
			elif obs["street"] == TableState.STREET_PREFLOP:
				# VPIP：preflop 主动投入（call/bet/raise）；PFR：preflop raise
				var kind: String = action["type"]
				if kind == "call" or kind == "bet" or kind == "raise" or kind == "all_in":
					vpip_flag[seat] = true
				if kind == "raise" or kind == "all_in":
					pfr_flag[seat] = true
		assert(guard < 500, "第 %d 手行动数异常" % hands_done)

		var summary: Dictionary = engine.hand_events[engine.hand_events.size() - 1]["summary"]
		for seat_key in summary["net"]:
			var seat := int(seat_key)
			stats[seat]["hands"] += 1
			stats[seat]["net"] += int(summary["net"][seat_key])
			if vpip_flag.has(seat):
				stats[seat]["vpip"] += 1
			if pfr_flag.has(seat):
				stats[seat]["pfr"] += 1
		# 筹码守恒（TC-C6 口径）
		var total := 0
		for s in engine.state.seats:
			total += s.stack
		assert(total == chips_injected, "筹码不守恒: %d != %d" % [total, chips_injected])
		# 两手之间补码（R-3.8.3 口径的模拟版：破产/短码补回 100BB）
		for i in keys.size():
			var s := engine.state.seats[i]
			if s.stack < 40 * BB:
				var top_up := BUY_IN - s.stack
				engine.add_chips(i, top_up)
				chips_injected += top_up
				stats[i]["rebuys"] += 1
		hands_done += 1
		if hands_done % 2000 == 0:
			print("  %d 手... (%.1fs)" % [hands_done, (Time.get_ticks_msec() - t0) / 1000.0])

	var elapsed := (Time.get_ticks_msec() - t0) / 1000.0
	print("\n=== 模拟完成：%d 手 / %.1fs（%.0f 手/秒）===" % [
		hands_done, elapsed, hands_done / maxf(elapsed, 0.001)])
	print("%-10s %6s %7s %7s %7s %9s %7s %s" % [
		"原型", "手数", "VPIP", "PFR", "非法", "盈亏(BB)", "补码", "目标区间(18.2表6)"])
	var total_illegal := 0
	var profiles_meta: Dictionary = profiles_data["archetypes"]
	for i in keys.size():
		var st: Dictionary = stats[i]
		total_illegal += st["illegal"]
		var vpip_rate := float(st["vpip"]) / maxf(1.0, float(st["hands"]))
		var pfr_rate := float(st["pfr"]) / maxf(1.0, float(st["hands"]))
		var meta: Dictionary = profiles_meta[st["archetype"]]
		print("%-10s %6d %6.1f%% %6.1f%% %7d %9.0f %7d VPIP %s / PFR %s" % [
			st["archetype"], st["hands"], vpip_rate * 100, pfr_rate * 100,
			st["illegal"], float(st["net"]) / BB, st["rebuys"],
			str(meta["vpip_target"]), str(meta["pfr_target"])])
	print("\nTC-E1: 非法动作 = %d（要求 0）%s" % [
		total_illegal, "✓" if total_illegal == 0 else "✗ 失败"])
	quit(0 if total_illegal == 0 else 1)
