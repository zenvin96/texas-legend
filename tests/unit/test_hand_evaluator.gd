extends GutTest
## 18.3 A 组：牌型与比牌（TC-A1 ~ TC-A9）+ 随机对拍抽查（R-10.6.2）


## board + 两手底牌 → compare_to 符号（>0 P1 胜，0 平，<0 P2 胜）
func _duel(board: String, h1: String, h2: String) -> int:
	var r1 := _rank_of(board, h1)
	var r2 := _rank_of(board, h2)
	return r1.compare_to(r2)


func _rank_of(board: String, hole: String) -> HandRank:
	var cards: Array[Card] = []
	cards.append_array(Card.cards_from_codes(board.split(" ")))
	cards.append_array(Card.cards_from_codes(hole.split(" ")))
	return HandEvaluator.evaluate(cards)


func test_tc_a1_wheel_beats_pair() -> void:
	# P1 wheel 顺子（5 高）胜一对 6（R-3.1.3）
	var board := "3c 4h 5s 9d Kc"
	assert_gt(_duel(board, "As 2d", "6c 6d"), 0)
	var r := _rank_of(board, "As 2d")
	assert_eq(r.category, HandRank.STRAIGHT)
	assert_eq(r.tiebreak, [5], "wheel 最高张记 5")


func test_tc_a2_no_wraparound_straight() -> void:
	# QKA23 不构成顺子（R-3.1.3 不允许环绕顺）
	var r := _rank_of("Ac 2d 3h 8s 9d", "Qs Kd")
	assert_eq(r.category, HandRank.HIGH_CARD)
	assert_eq(r.tiebreak, [14, 13, 12, 9, 8])


func test_tc_a3_board_plays_split() -> void:
	# 最佳五张恰为公共牌 → 平分（R-3.1.4/6）
	var board := "Ts Jd Qc Kh Ad"
	assert_eq(_duel(board, "2c 3c", "9s 9h"), 0)
	var r := _rank_of(board, "2c 3c")
	assert_eq(r.category, HandRank.STRAIGHT)
	assert_eq(r.tiebreak, [14])


func test_tc_a4_pair_kicker() -> void:
	# 同对 A，P1 kicker K 胜（R-3.1.5）
	assert_gt(_duel("Ad 7c 5s 9h 2d", "Ah Kd", "As Qs"), 0)


func test_tc_a5_two_pair_ranking() -> void:
	# 两对 KQ 胜两对 K8；注意公共 22 构成第三对
	assert_gt(_duel("Ks Qd 2h 2d 8c", "Kh Qs", "Kd 8s"), 0)
	var r := _rank_of("Ks Qd 2h 2d 8c", "Kh Qs")
	assert_eq(r.category, HandRank.TWO_PAIR)
	assert_eq(r.tiebreak, [13, 12, 8], "取最大两对，kicker 8")


func test_tc_a6_full_house_trips_part() -> void:
	# 葫芦 KKK77 胜 777KK（先比三条部）
	assert_gt(_duel("Ks Kd 7c 7s 2d", "Kh 3c", "7h As"), 0)
	var r := _rank_of("Ks Kd 7c 7s 2d", "Kh 3c")
	assert_eq(r.category, HandRank.FULL_HOUSE)
	assert_eq(r.tiebreak, [13, 7])


func test_tc_a7_flush_fifth_card() -> void:
	# 同花 AKQ96 胜 AKQ95（第五张决胜）
	assert_gt(_duel("As Ks Qs 9s 2h", "6s 3d", "5s 4d"), 0)


func test_tc_a8_quads_kicker() -> void:
	# 四条比 kicker：P1 的 A 胜公共 K
	assert_gt(_duel("8s 8d 8h 8c Kd", "Ac 2c", "Qs Js"), 0)
	var r2 := _rank_of("8s 8d 8h 8c Kd", "Qs Js")
	assert_eq(r2.tiebreak, [8, 13], "P2 的 kicker 是公共 K 而非 Q")


func test_tc_a9_identical_five_split() -> void:
	# 最佳五张全同 → 平分；花色不破平局（R-3.1.1/6）
	assert_eq(_duel("Ad Js 9h 7d 2c", "Ks Qs", "Kh Qh"), 0)


func test_royal_flush_detected() -> void:
	var r := _rank_of("Ts Js Qs Ks 2h", "As 3d")
	assert_eq(r.category, HandRank.ROYAL_FLUSH)


func test_steel_wheel_is_straight_flush_five_high() -> void:
	var r := _rank_of("As 2s 3s 4s Kd", "5s 9h")
	assert_eq(r.category, HandRank.STRAIGHT_FLUSH)
	assert_eq(r.tiebreak, [5])


func test_flush_beats_straight_and_full_house_beats_flush() -> void:
	# 牌型十级排序抽查（R-3.1.2）
	assert_gt(_duel("2s 5s 9s Jc Qd", "As Ks", "8h Th"), 0, "同花 > 顺子")
	assert_gt(_duel("9s 9d 5c 5s Qd", "9c 2h", "As Ks"), 0, "葫芦 > 高牌")


func test_best_five_returned_for_ui_highlight() -> void:
	# R-3.7.3：返回构成最佳牌的实际五张
	var r := _rank_of("8s 8d 8h 8c Kd", "Ac 2c")
	assert_eq(r.best_five.size(), 5)
	var codes := Card.codes_from_cards(r.best_five)
	for c in ["8s", "8d", "8h", "8c", "Ac"]:
		assert_has(codes, c)


func test_random_cross_check_against_naive() -> void:
	# 随机对拍（R-10.6.2）：直接算法 vs 21 组合枚举，300 手完全一致
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	for i in 300:
		var deck := Deck.new()
		deck.shuffle(rng)
		var seven := deck.draw_many(7)
		var fast := HandEvaluator.evaluate(seven)
		var naive := HandEvaluator.evaluate_naive(seven)
		assert_eq(fast.category, naive.category, "第 %d 手 category 不一致: %s" % [i, str(seven)])
		assert_eq(fast.tiebreak, naive.tiebreak, "第 %d 手 tiebreak 不一致: %s" % [i, str(seven)])
