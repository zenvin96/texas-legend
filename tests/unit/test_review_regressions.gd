extends GutTest
## 对抗审查发现的边界 bug 回归测试（wf_3dd2ac3d 审查产物）

const H := preload("res://tests/helpers/table_test_helper.gd")


func test_blind_allin_lone_actionable_still_gets_action() -> void:
	# 盲注致 SB/BB all-in 时，唯一可行动且注未平的 UTG 必须收到 ActionRequested
	var e := H.make_table([1000, 30, 80], 50, 100, 42, 3)
	assert_eq(e.state.phase, TableState.PHASE_BET_PREFLOP, "不得跳过下注圈")
	assert_eq(e.state.action_seat, 0)
	var requests := H.events_of(e, GameEvents.ACTION_REQUESTED)
	assert_eq(requests.size(), 1, "UTG 收到行动请求")
	var legal := e.get_legal_actions(0)
	assert_eq(legal["to_call"], 100)
	# UTG 跟注后才 run out；UTG 有资格参与全部层级底池
	H.play(e, [[0, {"type": "call"}]])
	assert_eq(e.state.phase, TableState.PHASE_HAND_END)
	var pots := H.events_of(e, GameEvents.POT_AWARDED)
	# 主池 30×3=90、中层 (80-30)×2=100、顶层 UTG 独得退回后……
	# UTG 100 中被跟部分 80：退回 20
	var refunds := H.events_of(e, GameEvents.UNCALLED_BET_RETURNED)
	assert_eq(refunds.size(), 1)
	assert_eq(refunds[0]["seat"], 0)
	assert_eq(refunds[0]["amount"], 20)
	assert_eq(pots.size(), 2)
	var total_chips := 0
	for s in e.state.seats:
		total_chips += s.stack
	assert_eq(total_chips, 1110, "筹码守恒")


func test_hu_blind_allin_sb_gets_fold_call_choice() -> void:
	# HU：BB 短码盲注 all-in，SB 面对未跟平的 50 必须有 fold/call 选择
	var e := H.make_table([1000, 100], 50, 100, 42, 2)
	assert_eq(e.state.phase, TableState.PHASE_BET_PREFLOP)
	assert_eq(e.state.action_seat, 0, "SB/按钮先行动")
	H.play(e, [[0, {"type": "fold"}]])
	assert_eq(e.state.phase, TableState.PHASE_HAND_END)
	# SB 弃牌：BB 收 100（SB 的 50 + BB 自己被跟平的 50），退回 BB 未被跟的 50
	assert_eq(e.state.seats[1].stack, 100 + 50)


func test_malformed_action_rejected_without_script_error() -> void:
	# 畸形输入必须拒绝且返回 {ok, error} 结构，状态不变（R-3.5.8 / R-10.6.3）
	var e := H.make_table([1000, 1000, 1000], 50, 100, 42, 3)
	var before := JSON.stringify(e.state.to_dict())
	for bad in [
		{"type": "raise", "amount": null},
		{"type": "raise", "amount": []},
		{"type": "raise", "amount": {"x": 1}},
		{"type": "raise", "amount": "300"},
		{"type": "raise", "amount": 250.7},
		{"type": 42},
		{"type": null},
		{},
	]:
		var result: Dictionary = e.apply_action(0, bad)
		assert_true(result.has("ok"), "返回结构完整: %s" % str(bad))
		assert_false(result["ok"], "必须拒绝: %s" % str(bad))
		assert_true(result.has("error"))
	assert_eq(JSON.stringify(e.state.to_dict()), before, "状态不变")
	# 整数 float（JSON 反序列化产物）应被接受
	var ok_result: Dictionary = e.apply_action(0, {"type": "raise", "amount": 300.0})
	assert_true(ok_result["ok"], "300.0 是合法 JSON 整数值")


func test_folded_sb_blind_stays_in_pot_vs_short_bb() -> void:
	# SB 弃牌后其盲注对短 all-in BB 的差额不退回弃牌者，留池归赢家
	var e := H.make_table([2000, 2000, 30], 50, 100, 42, 3)
	# BB(2) 30 all-in；UTG(0) 弃牌、SB(1) 弃牌 → BB 唯一存活
	H.play(e, [[0, {"type": "fold"}], [1, {"type": "fold"}]])
	assert_eq(e.state.phase, TableState.PHASE_HAND_END)
	var refunds := H.events_of(e, GameEvents.UNCALLED_BET_RETURNED)
	assert_eq(refunds.size(), 0, "弃牌者不得收到退回")
	# BB 赢全部 80（自己 30 + 弃牌 SB 的 50）
	assert_eq(e.state.seats[2].stack, 80)


func test_leaver_top_contributor_no_crash_dead_money_to_winner() -> void:
	# 离桌者是最高投入者：不崩溃，死钱归赢家（R-3.9.1）
	var e := H.make_table([5000, 5000, 5000], 50, 100, 42, 3)
	H.play(e, [[0, {"type": "call"}], [1, {"type": "call"}], [2, {"type": "check"}]])
	# flop：seat1 bet 1000 后离桌；seat2/seat0 check 到底摊牌
	H.play(e, [[1, {"type": "bet", "amount": 1000}]])
	e.leave_mid_hand(1)
	assert_true(e.state.seats[1].folded)
	# 行动继续：seat2 面对的 1000 已无主人，但注仍在——弃牌后只剩 seat0 存活，立即收池
	H.play(e, [[2, {"type": "fold"}]])
	assert_eq(e.state.phase, TableState.PHASE_HAND_END, "牌局正常完成不卡死")
	# seat0 赢整池：preflop 3×100 + 离桌者的 1000（死钱不退回）
	assert_eq(e.state.seats[0].stack, 5000 - 100 + 1300)
	# 离桌者座位上剩余 3900（外层负责回转余额），全桌筹码守恒
	assert_eq(e.state.seats[1].stack, 3900)
	var total := 0
	for s in e.state.seats:
		total += s.stack
	assert_eq(total, 15000)


func test_condition_a_preflop_settled_lone_actionable_runs_out() -> void:
	# R-3.4.3(a) 二选一独立判定：对手全 all-in 且唯一可行动者注已平 →
	# 立即 run out，不再请求行动（否则其 fold 会白送整池）
	var e := H.make_table([100, 1000, 1000], 50, 100, 42, 3)
	H.rig_cards(e, {0: "Jc Th", 2: "As Ad"}, "2c 7d 9h 3s 5c")
	H.play(e, [[0, {"type": "call"}], [1, {"type": "fold"}]])
	# UTG(0) call 100 恰好 all-in；SB(1) 弃牌 → BB(2) 注已平且对手全 all-in
	assert_eq(e.state.phase, TableState.PHASE_HAND_END, "立即 run out 摊牌，不向 BB 请求行动")
	# BB 的 AA 必赢：底池 = 100 + 50 + 100 = 250
	assert_eq(e.state.seats[2].stack, 1150)
	assert_eq(e.state.seats[0].stack, 0)
	# BB 从未收到 ActionRequested
	for ev: Dictionary in H.events_of(e, GameEvents.ACTION_REQUESTED):
		assert_ne(int(ev["seat"]), 2, "BB 不应被请求行动")


func test_condition_a_postflop_open_fold_runs_out() -> void:
	# postflop 路径：首位行动者 open fold 后仅剩注已平的唯一可行动者 → 本街结束 run out
	var e := H.make_table([100, 1000, 1000], 50, 100, 42, 3)
	H.rig_cards(e, {0: "Jc Th", 2: "As Ad"}, "2c 7d 9h 3s 5c")
	H.play(e, [[0, {"type": "call"}], [1, {"type": "call"}], [2, {"type": "check"}]])
	assert_eq(e.state.street, TableState.STREET_FLOP)
	# flop：seat1 open fold → 剩 seat0(all-in) 与 seat2（唯一可行动、current_bet=0）
	H.play(e, [[1, {"type": "fold"}]])
	assert_eq(e.state.phase, TableState.PHASE_HAND_END, "不得向 seat2 请求死池行动")
	var summary: Dictionary = H.events_of(e, GameEvents.HAND_ENDED)[0]["summary"]
	assert_true(summary["showdown"])


func test_fold_wins_take_entire_pot_no_refund_to_folder() -> void:
	# 裁决登记（docs/dev-notes.md）：弃牌即放弃全部投入；fold 赢池不受 all-in 上限约束。
	# HU：BB 只有 30 强制 all-in，SB(50) 弃牌 → BB 收整池 80，无任何退回
	var e := H.make_table([5000, 30], 50, 100, 42, 2)
	H.play(e, [[0, {"type": "fold"}]])
	assert_eq(e.state.phase, TableState.PHASE_HAND_END)
	assert_eq(H.events_of(e, GameEvents.UNCALLED_BET_RETURNED).size(), 0)
	assert_eq(e.state.seats[1].stack, 80, "BB 收整池（含弃牌 SB 的 50）")
	assert_eq(e.state.seats[0].stack, 4950)


func test_leaver_dead_money_showdown_no_eligible_layer_crash() -> void:
	# 直接构造：弃牌者总投入高于所有存活者 → build_pots 不产生空资格层
	var state := TableState.new(3)
	state.button = 0
	for i in 3:
		state.seats[i].occupied = true
		state.seats[i].in_hand = true
	state.seats[0].total_contrib = 1000
	state.seats[0].folded = true  # 离桌/弃牌的最高投入者
	state.seats[1].total_contrib = 600
	state.seats[1].all_in = true
	state.seats[2].total_contrib = 600
	var pots := PotManager.build_pots(state)
	assert_eq(pots.size(), 1, "只有一层（切割线取自存活玩家）")
	assert_eq(pots[0]["amount"], 600 + 600 + 1000, "死钱全部并入")
	assert_eq(pots[0]["eligible"], [1, 2])
	# 结算不除零
	var board := Card.cards_from_codes("Ts Jd Qc Kh 2d".split(" "))
	var r1 := HandEvaluator.evaluate(board)
	var settle := PotManager.settle_pot(pots[0], {1: r1, 2: r1}, state)
	var total := 0
	for share: Dictionary in settle["shares"]:
		total += int(share["amount"])
	assert_eq(total, 2200, "全额派出")
