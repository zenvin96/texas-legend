extends GutTest
## 18.3 B 组：下注圈与行动（TC-B1 ~ TC-B10）
## 默认桌：6 人 × 10,000，盲注 50/100，首手按钮 = 座位 0 → SB=1, BB=2, UTG=3

const H := preload("res://tests/helpers/table_test_helper.gd")


func _table6() -> TableEngine:
	return H.make_table([10000, 10000, 10000, 10000, 10000, 10000])


## 到达 flop 的标准路径：3/4 跟注，5/0 弃牌，SB 补齐，BB 过牌
## flop 行动顺序从座位 1 开始（按钮左侧第一个未弃牌者）
func _table6_at_flop() -> TableEngine:
	var e := _table6()
	H.play(e, [
		[3, {"type": "call"}], [4, {"type": "call"}], [5, {"type": "fold"}],
		[0, {"type": "fold"}], [1, {"type": "call"}], [2, {"type": "check"}],
	])
	assert_eq(e.state.street, TableState.STREET_FLOP)
	return e


func test_tc_b1_preflop_min_raise_chain() -> void:
	var e := _table6()
	# UTG open 到 300（增量 200）→ 3-bet 最小 500
	H.play(e, [[3, {"type": "raise", "amount": 300}]])
	var legal := e.get_legal_actions(4)
	assert_eq(legal["raise_min_to"], 500, "3-bet 最小 500")
	# 3-bet 到 700（增量 400）→ 4-bet 最小 1,100
	H.play(e, [[4, {"type": "raise", "amount": 700}]])
	legal = e.get_legal_actions(5)
	assert_eq(legal["raise_min_to"], 1100, "4-bet 最小 1,100")


func test_tc_b2_postflop_min_reraise() -> void:
	var e := _table6_at_flop()
	# A(座位1) bet 100 → B(座位2) raise 350（增量 250）→ C 最小 re-raise 600
	H.play(e, [[1, {"type": "bet", "amount": 100}], [2, {"type": "raise", "amount": 350}]])
	var legal := e.get_legal_actions(3)
	assert_eq(legal["raise_min_to"], 600)


## TC-B3 场景桌：座位 3 起始 700（preflop 跟 100 后剩 600）
func _short_allin_table() -> TableEngine:
	var e := H.make_table([10000, 10000, 10000, 700, 10000, 10000])
	H.play(e, [
		[3, {"type": "call"}], [4, {"type": "call"}], [5, {"type": "fold"}],
		[0, {"type": "fold"}], [1, {"type": "call"}], [2, {"type": "check"}],
	])
	# flop：A(1) bet 400 → B(2) call → C(3) all-in 600（增量 200 < 400）
	H.play(e, [
		[1, {"type": "bet", "amount": 400}], [2, {"type": "call"}],
		[3, {"type": "raise", "amount": 600}],
	])
	assert_true(e.state.seats[3].all_in)
	return e


func test_tc_b3_short_allin_does_not_reopen() -> void:
	var e := _short_allin_table()
	# 座位 4 未行动过，仍可 raise（基准按最后完整增量 400：600+400=1000）
	var legal4 := e.get_legal_actions(4)
	assert_true(legal4["can_raise"], "未行动过的玩家不受限制")
	assert_eq(legal4["raise_min_to"], 1000)
	H.play(e, [[4, {"type": "fold"}]])
	# 回到 A(1)/B(2)：只能 call 200 或 fold，不能 raise（R-3.5.6）
	var legal1 := e.get_legal_actions(1)
	assert_false(legal1["can_raise"], "短 all-in 不重开行动权")
	assert_true(legal1["can_call"])
	assert_eq(legal1["call_amount"], 200)
	var reject := e.apply_action(1, {"type": "raise", "amount": 1200})
	assert_false(reject["ok"], "已行动玩家面对短 all-in 不能 re-raise")


func test_tc_b4_full_raise_after_short_allin_reopens() -> void:
	var e := _short_allin_table()
	# D(4) raise 到 1,000（增量 400 ≥ 400）→ 构成完整加注，A/B 行动权重开
	H.play(e, [[4, {"type": "raise", "amount": 1000}]])
	var legal1 := e.get_legal_actions(1)
	assert_true(legal1["can_raise"], "完整加注重开行动权")
	assert_eq(legal1["raise_min_to"], 1400)


func test_tc_b5_bb_option() -> void:
	var e := _table6()
	# 全员 limp 至 BB
	H.play(e, [
		[3, {"type": "call"}], [4, {"type": "call"}], [5, {"type": "call"}],
		[0, {"type": "call"}], [1, {"type": "call"}],
	])
	assert_eq(e.state.street, TableState.STREET_PREFLOP, "BB 未表态前不进翻牌")
	assert_eq(e.state.action_seat, 2)
	var legal := e.get_legal_actions(2)
	assert_true(legal["can_check"], "BB 可 check 结束本街")
	assert_true(legal["can_raise"], "BB 可 raise 重开行动")
	assert_eq(legal["raise_min_to"], 200)
	# BB raise 后行动重开
	H.play(e, [[2, {"type": "raise", "amount": 300}]])
	assert_eq(e.state.street, TableState.STREET_PREFLOP)
	assert_eq(e.state.action_seat, 3)


func test_tc_b5b_bb_check_closes_street() -> void:
	var e := _table6()
	H.play(e, [
		[3, {"type": "call"}], [4, {"type": "call"}], [5, {"type": "call"}],
		[0, {"type": "call"}], [1, {"type": "call"}], [2, {"type": "check"}],
	])
	assert_eq(e.state.street, TableState.STREET_FLOP, "BB check 进入翻牌")


func test_tc_b6_hu_allin_runout() -> void:
	# HU 双方 all-in 且注已平 → 自动 run out 到 river 并摊牌，先亮 all-in 双方底牌
	var e := H.make_table([5000, 5000])
	# HU：按钮(0)兼 SB 先行动（R-3.2.3）
	assert_eq(e.state.action_seat, 0)
	H.play(e, [[0, {"type": "all_in"}], [1, {"type": "call"}]])
	assert_eq(e.state.phase, TableState.PHASE_HAND_END)
	assert_eq(e.state.community.size(), 5, "自动发完 5 张公共牌")
	var summary: Dictionary = H.events_of(e, GameEvents.HAND_ENDED)[0]["summary"]
	assert_true(summary["showdown"])
	assert_true(summary["run_out"])
	# 亮牌事件先于 run out 的公共牌事件（R-3.4.6）
	var first_reveal := -1
	var first_runout_street := -1
	for i in e.hand_events.size():
		var ev: Dictionary = e.hand_events[i]
		if ev["type"] == GameEvents.HOLE_CARDS_REVEALED and first_reveal < 0:
			first_reveal = i
		if ev["type"] == GameEvents.STREET_ADVANCED and ev["run_out"] and first_runout_street < 0:
			first_runout_street = i
	assert_gt(first_runout_street, first_reveal, "run out 前先翻开 all-in 玩家底牌")


func test_tc_b7_bet_all_fold_no_showdown() -> void:
	var e := _table6_at_flop()
	var chips_before := H.total_chips(e)
	H.play(e, [
		[1, {"type": "bet", "amount": 400}], [2, {"type": "fold"}],
		[3, {"type": "fold"}], [4, {"type": "fold"}],
	])
	assert_eq(e.state.phase, TableState.PHASE_HAND_END)
	# 400 未被跟部分退回
	var refunds := H.events_of(e, GameEvents.UNCALLED_BET_RETURNED)
	assert_eq(refunds.size(), 1)
	assert_eq(refunds[0]["seat"], 1)
	assert_eq(refunds[0]["amount"], 400)
	# 无摊牌、不亮牌（R-3.4.5）
	assert_eq(H.events_of(e, GameEvents.SHOWDOWN_STARTED).size(), 0)
	assert_eq(H.events_of(e, GameEvents.HOLE_CARDS_REVEALED).size(), 0)
	var summary: Dictionary = H.events_of(e, GameEvents.HAND_ENDED)[0]["summary"]
	assert_false(summary["showdown"])
	assert_eq(H.total_chips(e), chips_before, "筹码守恒")


func test_tc_b8_timeout_default_action() -> void:
	var e := _table6()
	# 面对注 → fold
	var legal3 := e.get_legal_actions(3)
	assert_eq(BettingEngine.default_timeout_action(legal3), {"type": "fold"})
	# 无注 → check（BB option 位）
	H.play(e, [
		[3, {"type": "fold"}], [4, {"type": "fold"}], [5, {"type": "fold"}],
		[0, {"type": "fold"}], [1, {"type": "call"}],
	])
	var legal2 := e.get_legal_actions(2)
	assert_eq(BettingEngine.default_timeout_action(legal2), {"type": "check"})
	# 默认动作必须能被引擎接受
	var result := e.apply_action(2, BettingEngine.default_timeout_action(legal2))
	assert_true(result["ok"])


func test_tc_b9_open_fold_is_legal() -> void:
	var e := _table6()
	H.play(e, [
		[3, {"type": "call"}], [4, {"type": "call"}], [5, {"type": "call"}],
		[0, {"type": "call"}], [1, {"type": "call"}],
	])
	# BB 面对 0 需跟注额 fold：逻辑层不禁止（R-3.5.1，UI 层负责确认提示）
	var result := e.apply_action(2, {"type": "fold"})
	assert_true(result["ok"])
	assert_eq(e.state.street, TableState.STREET_FLOP, "BB 弃牌后本街结束进翻牌")


func test_tc_b10_illegal_actions_rejected_state_unchanged() -> void:
	var e := _table6()
	var before := JSON.stringify(e.state.to_dict())
	var events_before := e.hand_events.size()
	# 无人下注（面对 BB 无 bet 可言）时发送 bet → 拒绝
	var r1 := e.apply_action(3, {"type": "bet", "amount": 300})
	assert_false(r1["ok"])
	# raise 低于最小加注且非 all-in → 拒绝
	var r2 := e.apply_action(3, {"type": "raise", "amount": 150})
	assert_false(r2["ok"])
	assert_eq(r2["error"], "raise_below_min")
	# 不轮到的座位行动 → 拒绝
	var r3 := e.apply_action(4, {"type": "call"})
	assert_false(r3["ok"])
	assert_eq(r3["error"], "not_your_turn")
	# 面对注 check → 拒绝
	var r4 := e.apply_action(3, {"type": "check"})
	assert_false(r4["ok"])
	# 状态与事件流完全不变（R-3.5.8 拒绝而非修正）
	assert_eq(JSON.stringify(e.state.to_dict()), before, "拒绝后状态不变")
	assert_eq(e.hand_events.size(), events_before, "拒绝不产生事件")


func test_postflop_check_around_advances_street() -> void:
	var e := _table6_at_flop()
	H.play(e, [
		[1, {"type": "check"}], [2, {"type": "check"}],
		[3, {"type": "check"}], [4, {"type": "check"}],
	])
	assert_eq(e.state.street, TableState.STREET_TURN)


func test_call_with_insufficient_stack_becomes_allin() -> void:
	# R-3.5.4：筹码不足时自动 call all-in
	var e := H.make_table([10000, 10000, 10000, 250, 10000, 10000])
	H.play(e, [[3, {"type": "call"}], [4, {"type": "raise", "amount": 500}],
		[5, {"type": "fold"}], [0, {"type": "fold"}], [1, {"type": "fold"}],
		[2, {"type": "fold"}]])
	var legal := e.get_legal_actions(3)
	assert_true(legal["call_is_all_in"])
	assert_eq(legal["call_amount"], 150, "只剩 150 可跟")
	H.play(e, [[3, {"type": "call"}]])
	assert_true(e.state.seats[3].all_in)
	assert_eq(e.state.phase, TableState.PHASE_HAND_END, "双方注平后 run out 摊牌")
