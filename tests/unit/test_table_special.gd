extends GutTest
## 18.3 D 组：座次、特殊局面与快照（TC-D1 ~ TC-D9）

const H := preload("res://tests/helpers/table_test_helper.gd")


func test_tc_d1_heads_up_positions() -> void:
	# HU：按钮兼 SB；preflop 按钮先行动；postflop BB 先行动（R-3.2.3）
	var e := H.make_table([5000, 5000])
	assert_eq(e.state.button, 0)
	assert_eq(e.state.sb_seat(), 0, "按钮兼 SB")
	assert_eq(e.state.bb_seat(), 1)
	assert_eq(e.state.action_seat, 0, "preflop 按钮先行动")
	H.play(e, [[0, {"type": "call"}], [1, {"type": "check"}]])
	assert_eq(e.state.street, TableState.STREET_FLOP)
	assert_eq(e.state.action_seat, 1, "flop 及之后 BB 先行动")


func test_tc_d2_bb_allin_for_less() -> void:
	# BB 需 100 只有 30 → 30 强制 all-in；他人跟注仍按名义 BB=100；主池按 30 切资格线
	var e := H.make_table([2000, 2000, 30], 50, 100, 42, 3)
	assert_true(e.state.seats[2].all_in, "BB 30 强制 all-in（R-3.2.6）")
	var legal0 := e.get_legal_actions(0)
	assert_eq(legal0["to_call"], 100, "跟注额仍是名义 BB")
	assert_eq(legal0["raise_min_to"], 200)
	H.play(e, [[0, {"type": "call"}], [1, {"type": "call"}]])
	# SB 补齐后 preflop 结束；BB all-in、无人再有下注需求 → 打到摊牌
	# 0/1 之间 flop/turn/river 全 check
	H.play(e, [
		[1, {"type": "check"}], [0, {"type": "check"}],
		[1, {"type": "check"}], [0, {"type": "check"}],
		[1, {"type": "check"}], [0, {"type": "check"}],
	])
	assert_eq(e.state.phase, TableState.PHASE_HAND_END)
	var pots := H.events_of(e, GameEvents.POT_AWARDED)
	# 主池 30×3=90（资格含 BB），边池 (100-30)×2=140（仅 0/1）
	assert_eq(pots.size(), 2)
	assert_eq(pots[0]["pot_index"], 1)
	assert_eq(pots[0]["amount"], 140)
	assert_eq(pots[1]["pot_index"], 0)
	assert_eq(pots[1]["amount"], 90)


func test_tc_d3_one_chip_sb_reaches_showdown() -> void:
	# 只剩 1 筹码被轮到 SB：1 筹码 all-in，完整参与到摊牌（R-3.2.6）
	var e := H.make_table([2000, 1, 2000], 50, 100, 42, 3)
	assert_true(e.state.seats[1].all_in)
	assert_eq(e.state.seats[1].total_contrib, 1)
	# 控牌让 SB 拿最好牌赢主池
	H.rig_cards(e, {0: "7s 2d", 1: "As Ad", 2: "8h 3c"}, "Kc 9h 4s Jd 6c")
	H.play(e, [[0, {"type": "call"}], [2, {"type": "check"}]])
	H.play(e, [
		[2, {"type": "check"}], [0, {"type": "check"}],
		[2, {"type": "check"}], [0, {"type": "check"}],
		[2, {"type": "check"}], [0, {"type": "check"}],
	])
	assert_eq(e.state.phase, TableState.PHASE_HAND_END)
	var summary: Dictionary = H.events_of(e, GameEvents.HAND_ENDED)[0]["summary"]
	assert_true(summary["showdown"], "1 筹码玩家完整参与到摊牌")
	# 主池 = 1×3 = 3，SB 赢
	var pots := H.events_of(e, GameEvents.POT_AWARDED)
	var main: Dictionary = pots[pots.size() - 1]
	assert_eq(main["pot_index"], 0)
	assert_eq(main["amount"], 3)
	assert_eq(main["shares"], [{"seat": 1, "amount": 3}])


func test_tc_d4_leave_mid_hand() -> void:
	# 本手已投入 300 后离桌 → 视为弃牌，300 留在池中，牌局正常完成（R-3.9.1）
	var e := H.make_table([10000, 10000, 10000, 10000, 10000, 10000])
	H.play(e, [[3, {"type": "raise", "amount": 300}], [4, {"type": "call"}]])
	var chips_in_pot_before := e.state.pot_total()
	e.leave_mid_hand(3)  # 非行动位（轮到座位 5）离桌
	assert_true(e.state.seats[3].folded)
	assert_false(e.state.seats[3].occupied)
	assert_eq(e.state.seats[3].total_contrib, 300, "300 留在池中")
	assert_eq(e.state.pot_total(), chips_in_pot_before)
	assert_eq(e.state.action_seat, 5, "行动指针不受离桌影响")
	# 牌局正常完成
	H.play(e, [[5, {"type": "fold"}], [0, {"type": "fold"}],
		[1, {"type": "fold"}], [2, {"type": "fold"}]])
	assert_eq(e.state.phase, TableState.PHASE_HAND_END)
	var summary: Dictionary = H.events_of(e, GameEvents.HAND_ENDED)[0]["summary"]
	assert_eq(summary["winners"], [4], "座位4 收池（含离桌者的 300）")


func test_tc_d5_button_skips_vacated_seat() -> void:
	# 一手结束后有人离桌 → 按钮顺时针移到下一个在座玩家，空位跳过（R-3.2.2/5）
	var e := H.make_table([5000, 5000, 5000, 5000])
	# 快速结束第一手（按钮=0）：全弃给 BB
	H.play(e, [[3, {"type": "fold"}], [0, {"type": "fold"}], [1, {"type": "fold"}]])
	assert_eq(e.state.phase, TableState.PHASE_HAND_END)
	# 座位 1（下一个按钮位）离桌
	e.remove_player(1)
	assert_true(e.start_hand())
	assert_eq(e.state.button, 2, "跳过空出的座位 1")


func test_tc_d6_river_aggressor_shows_first() -> void:
	var e := H.make_table([5000, 5000, 5000])
	# 到 river：全员 limp/check
	H.play(e, [[0, {"type": "call"}], [1, {"type": "call"}], [2, {"type": "check"}]])
	H.play(e, [[1, {"type": "check"}], [2, {"type": "check"}], [0, {"type": "check"}]])
	H.play(e, [[1, {"type": "check"}], [2, {"type": "check"}], [0, {"type": "check"}]])
	# river：座位 2 bet 被双方 call → 座位 2 先亮
	H.play(e, [[1, {"type": "check"}], [2, {"type": "bet", "amount": 200}],
		[0, {"type": "call"}], [1, {"type": "call"}]])
	var sd := H.events_of(e, GameEvents.SHOWDOWN_STARTED)
	assert_eq(sd.size(), 1)
	assert_eq(sd[0]["order"], [2, 0, 1], "最后 bet/raise 者先亮，其后顺时针")


func test_tc_d7_no_river_bet_button_left_shows_first() -> void:
	var e := H.make_table([5000, 5000, 5000])
	H.play(e, [[0, {"type": "call"}], [1, {"type": "call"}], [2, {"type": "check"}]])
	for street in 3:
		H.play(e, [[1, {"type": "check"}], [2, {"type": "check"}], [0, {"type": "check"}]])
	var sd := H.events_of(e, GameEvents.SHOWDOWN_STARTED)
	assert_eq(sd[0]["order"], [1, 2, 0], "按钮左侧第一个未弃牌者先亮")


func test_tc_d8_snapshot_restore_resumes_identically() -> void:
	# 任意行动点杀进程重启 → 快照恢复后续打结果与未中断时逐事件一致（R-3.9.2）
	var script: Array = [
		[3, {"type": "raise", "amount": 300}], [4, {"type": "call"}],
		[5, {"type": "fold"}], [0, {"type": "call"}], [1, {"type": "fold"}],
		[2, {"type": "call"}],
		# flop
		[2, {"type": "check"}], [3, {"type": "bet", "amount": 500}],
		[4, {"type": "call"}], [0, {"type": "fold"}], [2, {"type": "call"}],
		# turn
		[2, {"type": "check"}], [3, {"type": "bet", "amount": 1200}],
		[4, {"type": "raise", "amount": 3000}], [2, {"type": "fold"}],
		[3, {"type": "call"}],
		# river
		[3, {"type": "check"}], [4, {"type": "all_in"}], [3, {"type": "call"}],
	]
	var cut := 11  # 在 turn 中途切断

	# 完整对照局
	var full := H.make_table([10000, 10000, 10000, 10000, 10000, 10000], 50, 100, 99)
	H.play(full, script)
	assert_eq(full.state.phase, TableState.PHASE_HAND_END)

	# 中断局：打到 cut → 快照 → JSON 往返 → 恢复 → 续打
	var interrupted := H.make_table([10000, 10000, 10000, 10000, 10000, 10000], 50, 100, 99)
	H.play(interrupted, script.slice(0, cut))
	var snap_json := JSON.stringify(interrupted.to_snapshot())
	var restored := TableEngine.from_snapshot(JSON.parse_string(snap_json))
	H.play(restored, script.slice(cut))
	assert_eq(restored.state.phase, TableState.PHASE_HAND_END)

	# 逐事件一致 + 终局筹码一致（含 RNG state 续接，R-10.5.3）
	assert_eq(restored.hand_events.size(), full.hand_events.size(), "事件数量一致")
	for i in full.hand_events.size():
		assert_eq(
			JSON.stringify(restored.hand_events[i]), JSON.stringify(full.hand_events[i]),
			"第 %d 条事件不一致" % i
		)
	for i in 6:
		assert_eq(restored.state.seats[i].stack, full.state.seats[i].stack)


func test_tc_d9_replay_from_seed_and_actions() -> void:
	# 用 seed + 配置 + 动作序列重演 → 事件流与原局逐事件相等（R-8.6）
	var stacks: Array = [8000, 12000, 6000, 20000, 10000, 9000]
	var original := H.make_table(stacks, 50, 100, 4242)
	var rng := RandomNumberGenerator.new()
	rng.seed = 555
	var recorded: Array = []
	var guard := 0
	while original.state.phase != TableState.PHASE_HAND_END and guard < 300:
		guard += 1
		var seat := original.state.action_seat
		var action := H.random_legal_action(original.get_legal_actions(seat), rng)
		recorded.append([seat, action])
		var result := original.apply_action(seat, action)
		assert_true(result["ok"])
	assert_eq(original.state.phase, TableState.PHASE_HAND_END)

	# 重演：同 seed 同配置 + 动作序列
	var replay := H.make_table(stacks, 50, 100, 4242)
	H.play(replay, recorded)
	assert_eq(replay.hand_events.size(), original.hand_events.size())
	for i in original.hand_events.size():
		assert_eq(
			JSON.stringify(replay.hand_events[i]), JSON.stringify(original.hand_events[i]),
			"重演第 %d 条事件不一致" % i
		)


func test_snapshot_serializes_at_every_event_boundary() -> void:
	# R-3.9.2：每个事件边界后都可完整序列化（抽查：每步动作后快照→恢复→合法动作一致）
	var e := H.make_table([5000, 5000, 5000], 50, 100, 7)
	var acts: Array = [
		[0, {"type": "raise", "amount": 250}], [1, {"type": "call"}], [2, {"type": "call"}],
		[1, {"type": "check"}], [2, {"type": "check"}], [0, {"type": "bet", "amount": 300}],
	]
	for a: Array in acts:
		var snap: Dictionary = JSON.parse_string(JSON.stringify(e.to_snapshot()))
		var copy := TableEngine.from_snapshot(snap)
		assert_eq(
			JSON.stringify(copy.get_legal_actions(copy.state.action_seat)),
			JSON.stringify(e.get_legal_actions(e.state.action_seat))
		)
		var result: Dictionary = e.apply_action(a[0], a[1])
		assert_true(result["ok"])
