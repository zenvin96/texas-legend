class_name AIPolicy
extends RefCounted
## AI 决策（第 5 章）。纯函数（R-5.3.4）：无副作用、不依赖 UI/Node/时间，可 headless 批量运行。
## 输入物理上不含对手底牌与牌堆（R-5.1.1，TC-E3）：
##   obs     = TableEngine.get_observation(seat) 的返回（仅公开信息 + 自己底牌）
##   legal   = TableEngine.get_legal_actions(seat) 的返回（R-5.3.5 只能从中选择）
##   profile = 实例化后的原型参数（instantiate_profile 产物，数据源 data/ai_profiles.json）
##   rng     = AI 决策 RNG 流（R-10.5.1，与发牌流独立）
## 明确不做 GTO（R-5.3）：简化 equity → 底池赔率比较 → 原型调制 → 概率分布采样。

## 169 类起手牌的百分位表（0.0 = 最强）。由 tools/gen_preflop_ranks.gd 生成，
## 运行时从 data/preflop_ranks.json 载入后注入（查表制，R-5.3.1）。
static var preflop_percentiles: Dictionary = {}


## 载入起手牌区间表（引导时调用一次；测试可注入自定义表）
static func load_preflop_ranks(json_text: String) -> void:
	var data: Dictionary = JSON.parse_string(json_text)
	preflop_percentiles = data["percentiles"]


## 原型 + 个体参数抖动（R-5.2.1：±10% 内随机偏移）
static func instantiate_profile(base: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var p: Dictionary = base.duplicate(true)
	for key in ["aggression", "bluff_freq", "call_looseness"]:
		p[key] = clampf(float(p[key]) * rng.randf_range(0.9, 1.1), 0.0, 1.0)
	var open_pct: Dictionary = p["preflop"]["open_pct"]
	for pos in open_pct:
		open_pct[pos] = clampf(float(open_pct[pos]) * rng.randf_range(0.9, 1.1), 0.01, 0.95)
	return p


## 主入口：返回 {type, amount?}，保证在 legal 集合内
static func decide(
	obs: Dictionary, legal: Dictionary, profile: Dictionary, rng: RandomNumberGenerator
) -> Dictionary:
	var action: Dictionary
	if obs["street"] == TableState.STREET_PREFLOP:
		action = _decide_preflop(obs, legal, profile, rng)
	else:
		action = _decide_postflop(obs, legal, profile, rng)
	return _clamp_to_legal(action, legal)


## —— Preflop：查表制（R-5.3.1）——


static func _decide_preflop(
	obs: Dictionary, legal: Dictionary, profile: Dictionary, rng: RandomNumberGenerator
) -> Dictionary:
	var pct := hand_percentile(obs["hole"])  # 0.0 最强 → 1.0 最弱
	var pos := position_bucket(obs)
	var pre: Dictionary = profile["preflop"]
	var open_pct: float = pre["open_pct"][pos]
	var raise_mult: float = pre["raise_pct_mult"]  # 进攻区间占入池区间的比例
	var facing := _facing_bucket(obs)

	# 面对行动越重，入池区间越紧
	var play_threshold := open_pct
	match facing:
		"limped":
			play_threshold = open_pct * 1.15
		"raised":
			play_threshold = open_pct * float(pre["vs_raise_tighten"])
		"reraised":
			play_threshold = open_pct * float(pre["vs_raise_tighten"]) * 0.5
	var raise_threshold := play_threshold * raise_mult

	var bluff_roll := rng.randf() < float(profile["bluff_freq"]) * 0.5
	if pct <= raise_threshold or bluff_roll:
		# 加注（或诈唬加注）：开局 raise 至 2.5~3.5BB + 每个 limper 1BB；面对 raise 约 3 倍
		if legal["can_raise"]:
			var target: int
			if facing == "unopened" or facing == "limped":
				var bb: int = obs["bb"]
				var limpers := _limper_count(obs)
				target = int(bb * rng.randf_range(2.5, 3.5)) + bb * limpers
			else:
				target = obs["current_bet"] * 3
			return {"type": "raise", "amount": target}
		if legal["can_call"]:
			return {"type": "call"}
		return {"type": "check"}
	if pct <= play_threshold:
		# 被动入池：跟注（BB option 且免费时过牌）
		if legal["can_check"] and rng.randf() > float(profile["bluff_freq"]):
			return {"type": "check"}
		if legal["can_call"] and _preflop_price_ok(obs, legal, profile, pct):
			return {"type": "call"}
		if legal["can_check"]:
			return {"type": "check"}
		return {"type": "fold"}
	# 范围之外：能免费看牌就看（BB option），否则弃牌
	if legal["can_check"]:
		return {"type": "check"}
	return {"type": "fold"}


## 被动入池的价格检查：跟注额相对底池与筹码不失衡（跟注站阈值最宽）
static func _preflop_price_ok(
	obs: Dictionary, legal: Dictionary, profile: Dictionary, pct: float
) -> bool:
	var to_call: int = legal["call_amount"]
	var pot: int = obs["pot_total"]
	if to_call <= 0:
		return true
	var price := float(to_call) / float(pot + to_call)
	var tolerance := 0.35 + float(profile["call_looseness"]) * 0.4
	# 牌越强容忍价格越高
	return price <= tolerance * (1.2 - pct)


## —— Postflop：简化 equity → 赔率比较 → 原型调制 → 分布采样（R-5.3.2）——


static func _decide_postflop(
	obs: Dictionary, legal: Dictionary, profile: Dictionary, rng: RandomNumberGenerator
) -> Dictionary:
	var equity := estimate_equity(obs)
	var aggression: float = profile["aggression"]
	var bluff_freq: float = profile["bluff_freq"]
	var to_call: int = legal["to_call"]

	if to_call <= 0:
		# 无人下注：check / bet 的分布
		var value_bet_p := clampf((equity - 0.45) * 2.0, 0.0, 1.0) * (0.4 + aggression * 0.6)
		var bluff_bet_p := bluff_freq * clampf(0.6 - equity, 0.0, 1.0) * 2.0
		var slowplay: float = profile["slowplay_freq"]
		if equity > 0.8 and rng.randf() < slowplay:
			return {"type": "check"}  # 慢打分支（R-5.3.2）
		if legal["can_bet"] and rng.randf() < value_bet_p + bluff_bet_p:
			return {"type": "bet", "amount": _pick_bet_size(obs, legal, profile, rng)}
		return {"type": "check"}

	# 面对下注：底池赔率比较，原型松紧调制
	var pot_odds := float(to_call) / float(obs["pot_total"] + to_call)
	var adjusted_equity := equity + float(profile["call_looseness"]) * 0.12
	var margin := adjusted_equity - pot_odds
	var raise_p := 0.0
	if equity > 0.65:
		raise_p = (equity - 0.65) * 2.2 * (0.3 + aggression)
	var bluff_raise_p := bluff_freq * 0.25
	var roll := rng.randf()
	if legal["can_raise"] and roll < raise_p + bluff_raise_p:
		return {"type": "raise", "amount": _pick_raise_size(obs, legal, profile, rng)}
	if margin > -0.02 and legal["can_call"]:
		return {"type": "call"}
	# 弱听牌小注防守：跟注站几乎什么都跟
	if legal["can_call"] and margin > -0.12 and rng.randf() < float(profile["call_looseness"]):
		return {"type": "call"}
	return {"type": "fold"}


## 简化 equity（R-5.3.2）：成牌强度评分 + 听牌 outs × 每街约 2% 折算，允许 ±10% 误差
static func estimate_equity(obs: Dictionary) -> float:
	var hole := Card.cards_from_codes(obs["hole"])
	var community := Card.cards_from_codes(obs["community"])
	var seven: Array[Card] = []
	seven.append_array(hole)
	seven.append_array(community)
	var my_rank := HandEvaluator.evaluate(seven)
	var board_rank := HandEvaluator.evaluate(community) if community.size() >= 5 else null

	var base := _made_hand_strength(my_rank, hole, community, board_rank)
	var streets_left := 0
	if obs["street"] == TableState.STREET_FLOP:
		streets_left = 2
	elif obs["street"] == TableState.STREET_TURN:
		streets_left = 1
	var outs := _count_outs(my_rank, hole, community)
	var equity := base + float(outs) * 0.02 * float(streets_left)
	# 多人锅按对手数折减
	var live_opponents: int = obs["num_live"] - 1
	equity *= pow(0.93, maxf(0.0, float(live_opponents - 1)))
	return clampf(equity, 0.02, 0.98)


static func _made_hand_strength(
	my_rank: HandRank, hole: Array[Card], community: Array[Card], board_rank: HandRank
) -> float:
	# board plays（我的最佳牌 = 公共牌）时几乎无优势
	if board_rank != null and my_rank.compare_to(board_rank) == 0:
		return 0.42
	match my_rank.category:
		HandRank.HIGH_CARD:
			return 0.18
		HandRank.PAIR:
			return _pair_strength(my_rank, hole, community)
		HandRank.TWO_PAIR:
			return 0.68
		HandRank.TRIPS:
			return 0.76
		HandRank.STRAIGHT:
			return 0.82
		HandRank.FLUSH:
			return 0.87
		HandRank.FULL_HOUSE:
			return 0.93
	return 0.97  # 四条及以上


static func _pair_strength(my_rank: HandRank, hole: Array[Card], community: Array[Card]) -> float:
	var pair_rank: int = my_rank.tiebreak[0]
	# 口袋对 / 用到底牌的对子更有价值；相对公共牌高低分级
	var board_high := 0
	for c in community:
		board_high = maxi(board_high, c.rank)
	var uses_hole := hole[0].rank == pair_rank or hole[1].rank == pair_rank
	if not uses_hole:
		return 0.30  # 公共对，人人都有
	if pair_rank >= board_high:
		return 0.58  # 顶对或超对
	if community.size() > 0 and pair_rank >= community[0].rank:
		return 0.45
	return 0.38


## 听牌 outs 估算：同花听牌 9、两头顺 8、卡顺 4、两高张 6（互斥取最大 + 高张补充）
static func _count_outs(my_rank: HandRank, hole: Array[Card], community: Array[Card]) -> int:
	if community.is_empty() or community.size() >= 5:
		return 0
	if my_rank.category >= HandRank.STRAIGHT:
		return 0  # 成牌已强，不按听牌计
	var all: Array[Card] = []
	all.append_array(hole)
	all.append_array(community)
	var outs := 0
	# 同花听牌：某花色恰 4 张且含底牌
	var suit_counts := {}
	for c in all:
		suit_counts[c.suit] = suit_counts.get(c.suit, 0) + 1
	for s in suit_counts:
		if suit_counts[s] == 4 and (hole[0].suit == s or hole[1].suit == s):
			outs += 9
			break
	# 顺子听牌：检查加一张能成顺的牌的点数数量
	var straight_outs := _straight_out_ranks(all)
	if straight_outs >= 8:
		outs += 8
	elif straight_outs >= 4:
		outs += 4
	# 无对子时两高张各约 3 outs（保守记 4）
	if my_rank.category == HandRank.HIGH_CARD and outs == 0:
		if hole[0].rank >= 11 and hole[1].rank >= 11:
			outs += 4
	return mini(outs, 15)


## 能把当前牌补成顺子的不同点数个数 × 4（近似 outs 数）
static func _straight_out_ranks(cards: Array[Card]) -> int:
	var present := {}
	for c in cards:
		present[c.rank] = true
		if c.rank == 14:
			present[1] = true
	var making_ranks := 0
	for r in range(2, 15):
		if present.has(r):
			continue
		var test := present.duplicate()
		test[r] = true
		# 加这一张后是否存在含它的五连
		for high in range(mini(r + 4, 14), maxi(r - 1, 5) - 1, -1):
			var run := true
			for offset in 5:
				var rr: int = high - offset
				if rr == 1:
					rr = 14
				if rr != r and not test.has(rr):
					run = false
					break
			if run:
				making_ranks += 1
				break
	return making_ranks * 4  # 每个点数约 4 张 → outs ≈ 点数数 × 4，上层再分档


## —— 下注尺寸（R-5.3.3）：离散集合按原型加权 ——

const SIZE_FRACTIONS := {"third": 0.33, "half": 0.5, "twothirds": 0.67, "pot": 1.0, "over": 1.5}


static func _pick_bet_size(
	obs: Dictionary, legal: Dictionary, profile: Dictionary, rng: RandomNumberGenerator
) -> int:
	var weights: Dictionary = profile["bet_size_weights"]
	var pot: int = obs["pot_total"]
	var key := _weighted_pick(weights, rng)
	if key == "allin":
		return legal["bet_max"]
	var amount := int(pot * float(SIZE_FRACTIONS[key]))
	return clampi(amount, legal["bet_min"], legal["bet_max"])


static func _pick_raise_size(
	obs: Dictionary, legal: Dictionary, profile: Dictionary, rng: RandomNumberGenerator
) -> int:
	var weights: Dictionary = profile["bet_size_weights"]
	var key := _weighted_pick(weights, rng)
	if key == "allin":
		return legal["raise_max_to"]
	var pot_after_call: int = obs["pot_total"] + legal["to_call"]
	var target: int = obs["current_bet"] + int(pot_after_call * float(SIZE_FRACTIONS[key]))
	return clampi(target, legal["raise_min_to"], legal["raise_max_to"])


static func _weighted_pick(weights: Dictionary, rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for k in weights:
		total += float(weights[k])
	var roll := rng.randf() * total
	for k in weights:
		roll -= float(weights[k])
		if roll <= 0.0:
			return k
	return "half"


## —— 工具 ——


## 起手牌类别（"AA"/"AKs"/"AKo"）
static func hand_class(hole_codes: Array) -> String:
	var c1 := Card.from_code(hole_codes[0])
	var c2 := Card.from_code(hole_codes[1])
	var hi := maxi(c1.rank, c2.rank)
	var lo := mini(c1.rank, c2.rank)
	var hi_code: String = Card.RANK_CODES[hi]
	var lo_code: String = Card.RANK_CODES[lo]
	if hi == lo:
		return hi_code + lo_code
	return hi_code + lo_code + ("s" if c1.suit == c2.suit else "o")


## 起手牌百分位（0.0 最强 → 1.0 最弱）；表未载入时用类别近似兜底
static func hand_percentile(hole_codes: Array) -> float:
	var cls := hand_class(hole_codes)
	if preflop_percentiles.has(cls):
		return float(preflop_percentiles[cls])
	# 兜底粗估：对子最强，高张越大越强
	var c1 := Card.from_code(hole_codes[0])
	var c2 := Card.from_code(hole_codes[1])
	if c1.rank == c2.rank:
		return clampf(1.0 - float(c1.rank) / 15.0, 0.02, 0.5)
	return clampf(1.0 - float(c1.rank + c2.rank) / 30.0, 0.1, 0.95)


## 位置分桶：early / middle / late / blinds
static func position_bucket(obs: Dictionary) -> String:
	var seat: int = obs["seat"]
	var button: int = obs["button"]
	if seat == button:
		return "late"
	# 从按钮顺时针数到自己的距离（包含离桌/弃牌者也占位——近似即可）
	var order: Array = [seat]
	for opp: Dictionary in obs["opponents"]:
		order.append(opp["seat"])
	order.sort()
	var n := order.size()
	var dist := (order.find(seat) - order.find(button) + n) % n if order.has(button) else 1
	if dist <= 2:
		return "blinds"
	if n - dist <= 2:
		return "late"
	if dist <= 3:
		return "early"
	return "middle"


static func _facing_bucket(obs: Dictionary) -> String:
	var bb: int = obs["bb"]
	if obs["current_bet"] > bb:
		# 有人加注；若自己本街已投入过主动金额则视为面对 re-raise
		if obs["my_street_contrib"] > bb:
			return "reraised"
		return "raised"
	for opp: Dictionary in obs["opponents"]:
		if not opp["folded"] and opp["street_contrib"] == bb:
			return "limped"
	return "unopened"


static func _limper_count(obs: Dictionary) -> int:
	var n := 0
	for opp: Dictionary in obs["opponents"]:
		if not opp["folded"] and opp["street_contrib"] == obs["bb"]:
			n += 1
	return n


## 最终保险：把动作夹回合法域（理论上不应触发；触发即策略 bug，但绝不能输出非法动作）
static func _clamp_to_legal(action: Dictionary, legal: Dictionary) -> Dictionary:
	match action.get("type", ""):
		"check":
			if legal["can_check"]:
				return action
			return {"type": "fold"}
		"call":
			if legal["can_call"]:
				return action
			if legal["can_check"]:
				return {"type": "check"}
			return {"type": "fold"}
		"bet":
			if legal["can_bet"]:
				return {
					"type": "bet",
					"amount": clampi(int(action["amount"]), legal["bet_min"], legal["bet_max"]),
				}
			if legal["can_raise"]:
				return {"type": "raise", "amount": legal["raise_min_to"]}
			if legal["can_call"]:
				return {"type": "call"}
			return {"type": "check"} if legal["can_check"] else {"type": "fold"}
		"raise":
			if legal["can_raise"]:
				return {
					"type": "raise",
					"amount": clampi(int(action["amount"]), legal["raise_min_to"], legal["raise_max_to"]),
				}
			if legal["can_call"]:
				return {"type": "call"}
			return {"type": "check"} if legal["can_check"] else {"type": "fold"}
	return {"type": "fold"} if not legal["can_check"] else {"type": "check"}
