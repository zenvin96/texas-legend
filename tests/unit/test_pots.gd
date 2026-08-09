extends GutTest
## 18.3 C 组：底池、边池与分池（TC-C1 ~ TC-C6）

const H := preload("res://tests/helpers/table_test_helper.gd")


## TC-C1/C2 场景：3 人桌，A=座位1(500)、B=座位2(1500)、C=座位0(3000+盲注结构)
## 首手按钮=0 → SB=1, BB=2, UTG=0。C open shove，A/B 先后 call all-in。
func _c1_table() -> TableEngine:
	var e := H.make_table([3000, 500, 1500], 50, 100, 42, 3)
	# 控牌：A(1) 最好牌，C(0) 第二，B(2) 最差 → 用于 TC-C2
	H.rig_cards(e, {0: "Ks Kd", 1: "As Ad", 2: "Qs Qh"}, "2c 7d 9h 3s 5c")
	H.play(e, [
		[0, {"type": "raise", "amount": 3000}],
		[1, {"type": "call"}],
		[2, {"type": "call"}],
	])
	assert_eq(e.state.phase, TableState.PHASE_HAND_END)
	return e


func test_tc_c1_side_pot_construction() -> void:
	var e := _c1_table()
	# C 退回 1,500（3,000 中只有 1,500 被 B 跟平）
	var refunds := H.events_of(e, GameEvents.UNCALLED_BET_RETURNED)
	assert_eq(refunds.size(), 1)
	assert_eq(refunds[0]["seat"], 0)
	assert_eq(refunds[0]["amount"], 1500)
	# 主池 1,500（A/B/C 资格）、边池 2,000（B/C 资格）
	var pots := H.events_of(e, GameEvents.POT_AWARDED)
	assert_eq(pots.size(), 2)
	# R-3.6.2：先结边池（pot_index 1）后结主池（pot_index 0）
	assert_eq(pots[0]["pot_index"], 1, "先派边池")
	assert_eq(pots[0]["amount"], 2000)
	assert_eq(pots[1]["pot_index"], 0, "后派主池")
	assert_eq(pots[1]["amount"], 1500)


func test_tc_c2_short_stack_wins_main_only() -> void:
	var e := _c1_table()
	# A（AA）只赢主池 1,500；边池 2,000 归 B/C 中较大者 C（KK > QQ），A 无资格
	var pots := H.events_of(e, GameEvents.POT_AWARDED)
	var side: Dictionary = pots[0]
	var main: Dictionary = pots[1]
	assert_eq(side["shares"], [{"seat": 0, "amount": 2000}], "边池归 KK（座位0）")
	assert_eq(main["shares"], [{"seat": 1, "amount": 1500}], "主池归 AA（座位1）")
	# 终局筹码：A=1500, B=0, C=3000-1500+2000... C 投入 1500 桌上剩 1500 + 边池 2000
	assert_eq(e.state.seats[1].stack, 1500)
	assert_eq(e.state.seats[2].stack, 0)
	assert_eq(e.state.seats[0].stack, 3500)


func test_tc_c3_river_bet_folded_full_refund() -> void:
	# river A bet 1,000，B fold → 1,000 全额退回 A，不入池
	var e := H.make_table([5000, 5000])
	# HU 到 river：preflop 按钮(0)先行动
	H.play(e, [
		[0, {"type": "call"}], [1, {"type": "check"}],
		[1, {"type": "check"}], [0, {"type": "check"}],  # flop：BB 先行动（R-3.2.3）
		[1, {"type": "check"}], [0, {"type": "check"}],  # turn
		[1, {"type": "bet", "amount": 1000}], [0, {"type": "fold"}],  # river
	])
	assert_eq(e.state.phase, TableState.PHASE_HAND_END)
	var refunds := H.events_of(e, GameEvents.UNCALLED_BET_RETURNED)
	assert_eq(refunds.size(), 1)
	assert_eq(refunds[0], {"type": "uncalled_bet_returned", "seat": 1, "amount": 1000})
	# B 只赢下双方 preflop 的 200
	var pots := H.events_of(e, GameEvents.POT_AWARDED)
	assert_eq(pots[0]["amount"], 200)
	assert_eq(e.state.seats[1].stack, 5100)


func test_tc_c4_odd_chip_to_first_winner_left_of_button() -> void:
	# 平分出现余数 → 按钮左侧顺时针第一个赢家多拿 1（R-3.6.5）
	# 3 人桌盲注 25/50：SB(1) 弃牌留 25 → 底池 225，两家平分 112 余 1
	var e := H.make_table([2000, 2000, 2000], 25, 50, 42, 3)
	H.rig_cards(e, {0: "Ks Qs", 2: "Kh Qh"}, "Ad Jc 9h 7d 2s")  # 平局牌
	H.play(e, [
		[0, {"type": "raise", "amount": 100}],
		[1, {"type": "fold"}],
		[2, {"type": "call"}],
		# flop/turn/river 全 check 到摊牌
		[2, {"type": "check"}], [0, {"type": "check"}],
		[2, {"type": "check"}], [0, {"type": "check"}],
		[2, {"type": "check"}], [0, {"type": "check"}],
	])
	var pots := H.events_of(e, GameEvents.POT_AWARDED)
	assert_eq(pots.size(), 1)
	assert_eq(pots[0]["amount"], 225)
	assert_eq(pots[0]["odd_chip_to"], 2, "按钮(0)左侧顺时针第一个赢家是座位2")
	# 座位 2 得 113，座位 0 得 112
	for share: Dictionary in pots[0]["shares"]:
		if share["seat"] == 2:
			assert_eq(share["amount"], 113)
		else:
			assert_eq(share["amount"], 112)


func test_tc_c5_each_pot_splits_independently() -> void:
	# 直接对 PotManager 单元测试：主池与边池各自平手、各自按 R-3.6.5 分余数
	var state := TableState.new(6)
	state.button = 0
	for i in 5:
		var s := state.seats[i]
		s.occupied = true
		s.in_hand = true
	state.seats[0].total_contrib = 101
	state.seats[1].total_contrib = 101
	state.seats[2].total_contrib = 101
	state.seats[3].total_contrib = 57
	state.seats[3].all_in = true
	state.seats[4].total_contrib = 58
	state.seats[4].folded = true  # 弃牌投入留在池中但无资格

	var pots := PotManager.build_pots(state)
	assert_eq(pots.size(), 2)
	# 主池：57×4 + 57（弃牌者贡献 58 中的 57）= 285，资格 0/1/2/3
	assert_eq(pots[0]["amount"], 285)
	assert_eq(pots[0]["eligible"], [0, 1, 2, 3])
	# 边池：44×3 + 1（弃牌者剩余 1）= 133，资格 0/1/2
	assert_eq(pots[1]["amount"], 133)
	assert_eq(pots[1]["eligible"], [0, 1, 2])

	# 全员平手（board plays 场景）→ 每池独立分、独立处理余数
	var board := Card.cards_from_codes("Ts Jd Qc Kh Ad".split(" "))
	var tie_rank := HandEvaluator.evaluate(board)
	var ranks := {0: tie_rank, 1: tie_rank, 2: tie_rank, 3: tie_rank}
	var main := PotManager.settle_pot(pots[0], ranks, state)
	# 285 / 4 = 71 余 1 → 按钮左一（座位1）多拿
	assert_eq(main["odd_chip_to"], 1)
	var main_total := 0
	for share: Dictionary in main["shares"]:
		main_total += share["amount"]
		assert_eq(share["amount"], 72 if share["seat"] == 1 else 71)
	assert_eq(main_total, 285)
	var side := PotManager.settle_pot(pots[1], ranks, state)
	# 133 / 3 = 44 余 1 → 座位1 多拿
	assert_eq(side["odd_chip_to"], 1)
	var side_total := 0
	for share: Dictionary in side["shares"]:
		side_total += share["amount"]
		assert_eq(share["amount"], 45 if share["seat"] == 1 else 44)
	assert_eq(side_total, 133)


func test_tc_c6_chip_conservation_random_hands() -> void:
	# 任意一手前后全桌筹码总量守恒（含退回额核算）；连打 120 手随机动作
	var e := H.make_table([10000, 10000, 10000, 10000, 10000, 10000])
	var rng := RandomNumberGenerator.new()
	rng.seed = 20260809
	var hands_played := 0
	while hands_played < 120:
		var guard := 0
		while e.state.phase != TableState.PHASE_HAND_END and guard < 500:
			guard += 1
			var seat := e.state.action_seat
			var action := H.random_legal_action(e.get_legal_actions(seat), rng)
			var result := e.apply_action(seat, action)
			assert_true(result["ok"], "合法集合内动作被拒: %s" % result["error"])
		assert_lt(guard, 500, "一手内行动数异常")
		assert_eq(H.total_chips(e), 60000, "第 %d 手后筹码不守恒" % hands_played)
		# 每手净变动之和 = 0
		var summary: Dictionary = H.events_of(e, GameEvents.HAND_ENDED)[0]["summary"]
		var net_sum := 0
		for seat_key in summary["net"]:
			net_sum += int(summary["net"][seat_key])
		assert_eq(net_sum, 0, "净变动之和必须为 0")
		hands_played += 1
		# 破产者下手自动出局；人数不足则重新补码继续
		if not e.start_hand():
			for s in e.state.seats:
				if s.occupied and s.stack == 0:
					s.stack = 10000
			break
	assert_gt(hands_played, 0)
