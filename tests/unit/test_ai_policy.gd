extends GutTest
## 18.3 E 组：AI 验收（轻量版；TC-E1/E2 全量以 tools/sim_runner.gd 万手模拟为准）

const H := preload("res://tests/helpers/table_test_helper.gd")

var _profiles: Dictionary = {}


func before_all() -> void:
	AIPolicy.load_preflop_ranks(FileAccess.get_file_as_string("res://data/preflop_ranks.json"))
	var data: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/ai_profiles.json"))
	_profiles = data["archetypes"]


func test_tc_e3_observation_excludes_hidden_info() -> void:
	# R-5.1.1：AI 决策输入物理上不含对手底牌、不含牌堆
	var e := H.make_table([5000, 5000, 5000])
	var obs := e.get_observation(0)
	assert_false(obs.has("deck"), "观察不含牌堆")
	for opp: Dictionary in obs["opponents"]:
		assert_false(opp.has("hole"), "观察不含对手底牌")
		for key in opp:
			assert_has(
				["seat", "stack", "folded", "all_in", "street_contrib", "total_contrib"],
				key, "对手信息仅含公开字段: %s" % key
			)
	assert_eq(obs["hole"].size(), 2, "含自己底牌")


func test_tc_e1_light_500_hands_zero_illegal() -> void:
	# TC-E1 轻量版：5 原型 AI 互打 500 手，零非法、筹码守恒
	var e := TableEngine.new(6, 314159)
	e.state.sb_amount = 50
	e.state.bb_amount = 100
	var keys: Array = ["nit", "tag", "lag", "station", "maniac"]
	var seat_profiles := {}
	for i in keys.size():
		seat_profiles[i] = AIPolicy.instantiate_profile(_profiles[keys[i]], e.rng_ai)
		e.sit_player(i, keys[i], 10000, true, keys[i])
	var injected := 5 * 10000

	var illegal := 0
	for hand in 500:
		if not e.start_hand():
			break
		var guard := 0
		while e.state.phase != TableState.PHASE_HAND_END and guard < 500:
			guard += 1
			var seat := e.state.action_seat
			var legal := e.get_legal_actions(seat)
			var action := AIPolicy.decide(
				e.get_observation(seat), legal, seat_profiles[seat], e.rng_ai)
			var result := e.apply_action(seat, action)
			if not result["ok"]:
				illegal += 1
				e.apply_action(seat, BettingEngine.default_timeout_action(legal))
		var total := 0
		for s in e.state.seats:
			total += s.stack
		assert_eq(total, injected, "第 %d 手后筹码不守恒" % hand)
		for i in keys.size():
			var s := e.state.seats[i]
			if s.stack < 4000:
				var top_up := 10000 - s.stack
				e.add_chips(i, top_up)
				injected += top_up
	assert_eq(illegal, 0, "TC-E1：AI 决策必须零非法动作")


func test_profile_jitter_within_10_percent() -> void:
	# R-5.2.1：个体参数抖动 ±10% 内
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	for i in 50:
		var inst := AIPolicy.instantiate_profile(_profiles["tag"], rng)
		var base_aggr := float(_profiles["tag"]["aggression"])
		assert_between(float(inst["aggression"]), base_aggr * 0.9 - 0.001, base_aggr * 1.1 + 0.001)


func test_hand_class_and_percentile() -> void:
	assert_eq(AIPolicy.hand_class(["As", "Ad"]), "AA")
	assert_eq(AIPolicy.hand_class(["As", "Ks"]), "AKs")
	assert_eq(AIPolicy.hand_class(["Kd", "Ah"]), "AKo", "自动按大小排序")
	assert_lt(AIPolicy.hand_percentile(["As", "Ad"]), 0.02, "AA 是最强起手牌")
	assert_gt(AIPolicy.hand_percentile(["7s", "2d"]), 0.85, "72o 接近最弱")
	assert_lt(
		AIPolicy.hand_percentile(["As", "Ks"]), AIPolicy.hand_percentile(["Ah", "Kd"]),
		"同花优于非同花"
	)


func test_decide_only_returns_legal_actions() -> void:
	# R-5.3.5 抽查：各种受限局面下 decide 输出必在合法集合内
	var e := H.make_table([300, 10000, 10000])  # 座位 0 超短码
	var profile := AIPolicy.instantiate_profile(_profiles["maniac"], e.rng_ai)
	for i in 200:
		var seat := e.state.action_seat
		if seat < 0:
			break
		var legal := e.get_legal_actions(seat)
		var action := AIPolicy.decide(e.get_observation(seat), legal, profile, e.rng_ai)
		var result := e.apply_action(seat, action)
		assert_true(result["ok"], "decide 输出被拒: %s → %s" % [str(action), result["error"]])
		if e.state.phase == TableState.PHASE_HAND_END:
			break
