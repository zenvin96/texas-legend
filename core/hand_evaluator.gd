class_name HandEvaluator
extends RefCounted
## 比牌器：从 5~7 张牌中选出最佳五张（R-3.1.4，支持 board plays）。
## evaluate() 为主实现（直接算法）；evaluate_naive() 为 21 组合枚举的
## 对拍参考实现（R-10.6.2 随机对拍抽查用），两者结果必须一致。


## 主实现：直接按牌型从高到低检测，重建最佳五张
static func evaluate(cards: Array[Card]) -> HandRank:
	assert(cards.size() >= 5 and cards.size() <= 7, "评估需要 5~7 张牌")
	# 按点数/花色分组
	var rank_cards := {}  # rank -> Array[Card]，组内顺序无关（花色地位相等）
	var suit_cards := {}  # suit -> Array[Card]
	for c in cards:
		if not rank_cards.has(c.rank):
			rank_cards[c.rank] = []
		rank_cards[c.rank].append(c)
		if not suit_cards.has(c.suit):
			suit_cards[c.suit] = []
		suit_cards[c.suit].append(c)

	var ranks_desc: Array = rank_cards.keys()
	ranks_desc.sort()
	ranks_desc.reverse()

	# ---- 同花顺 / 皇家同花顺 ----
	var flush_suit := -1
	for s in suit_cards:
		if suit_cards[s].size() >= 5:
			flush_suit = s
			break
	if flush_suit >= 0:
		var flush_rank_set := {}
		for c: Card in suit_cards[flush_suit]:
			flush_rank_set[c.rank] = c
		var sf_high := _best_straight_high(flush_rank_set)
		if sf_high > 0:
			var five := _straight_cards(flush_rank_set, sf_high)
			var cat := HandRank.ROYAL_FLUSH if sf_high == 14 else HandRank.STRAIGHT_FLUSH
			return HandRank.new(cat, [sf_high], five)

	# ---- 四条 ----
	var quad_ranks: Array = []
	var trip_ranks: Array = []
	var pair_ranks: Array = []
	for r: int in ranks_desc:
		var n: int = rank_cards[r].size()
		if n == 4:
			quad_ranks.append(r)
		elif n == 3:
			trip_ranks.append(r)
		elif n == 2:
			pair_ranks.append(r)
	if not quad_ranks.is_empty():
		var qr: int = quad_ranks[0]
		var five: Array[Card] = []
		five.assign(rank_cards[qr])
		var kicker := _best_kickers(cards, [qr], 1)
		five.append_array(kicker)
		return HandRank.new(HandRank.QUADS, [qr, kicker[0].rank], five)

	# ---- 葫芦（两组三条时，较小三条取两张作对子部）----
	if trip_ranks.size() >= 2 or (trip_ranks.size() == 1 and not pair_ranks.is_empty()):
		var t: int = trip_ranks[0]
		var p: int
		if trip_ranks.size() >= 2:
			p = trip_ranks[1]
		else:
			p = pair_ranks[0]
		var five: Array[Card] = []
		five.assign(rank_cards[t])
		five.append(rank_cards[p][0])
		five.append(rank_cards[p][1])
		return HandRank.new(HandRank.FULL_HOUSE, [t, p], five)

	# ---- 同花 ----
	if flush_suit >= 0:
		var fc: Array = suit_cards[flush_suit].duplicate()
		fc.sort_custom(func(a: Card, b: Card) -> bool: return a.rank > b.rank)
		var five: Array[Card] = []
		five.assign(fc.slice(0, 5))
		var tb: Array[int] = []
		for c in five:
			tb.append(c.rank)
		return HandRank.new(HandRank.FLUSH, tb, five)

	# ---- 顺子（A 双向，不允许环绕，R-3.1.3）----
	var all_rank_set := {}
	for c in cards:
		if not all_rank_set.has(c.rank):
			all_rank_set[c.rank] = c
	var st_high := _best_straight_high(all_rank_set)
	if st_high > 0:
		var five := _straight_cards(all_rank_set, st_high)
		return HandRank.new(HandRank.STRAIGHT, [st_high], five)

	# ---- 三条 ----
	if not trip_ranks.is_empty():
		var t: int = trip_ranks[0]
		var five: Array[Card] = []
		five.assign(rank_cards[t])
		var kickers := _best_kickers(cards, [t], 2)
		five.append_array(kickers)
		return HandRank.new(HandRank.TRIPS, [t, kickers[0].rank, kickers[1].rank], five)

	# ---- 两对（7 张中可能有三对，取最大两对，kicker 从其余牌取最大）----
	if pair_ranks.size() >= 2:
		var p1: int = pair_ranks[0]
		var p2: int = pair_ranks[1]
		var five: Array[Card] = []
		five.append_array(rank_cards[p1])
		five.append_array(rank_cards[p2])
		var kicker := _best_kickers(cards, [p1, p2], 1)
		five.append_array(kicker)
		return HandRank.new(HandRank.TWO_PAIR, [p1, p2, kicker[0].rank], five)

	# ---- 一对 ----
	if pair_ranks.size() == 1:
		var p: int = pair_ranks[0]
		var five: Array[Card] = []
		five.append_array(rank_cards[p])
		var kickers := _best_kickers(cards, [p], 3)
		five.append_array(kickers)
		return HandRank.new(
			HandRank.PAIR, [p, kickers[0].rank, kickers[1].rank, kickers[2].rank], five
		)

	# ---- 高牌 ----
	var kickers := _best_kickers(cards, [], 5)
	var tb: Array[int] = []
	for c in kickers:
		tb.append(c.rank)
	return HandRank.new(HandRank.HIGH_CARD, tb, kickers)


## 对拍参考实现：C(n,5) 全枚举取最大（结果必须与 evaluate 一致）
static func evaluate_naive(cards: Array[Card]) -> HandRank:
	var n := cards.size()
	var best: HandRank = null
	# 五层组合枚举，n<=7 时最多 21 组
	for a in range(0, n - 4):
		for b in range(a + 1, n - 3):
			for c in range(b + 1, n - 2):
				for d in range(c + 1, n - 1):
					for e in range(d + 1, n):
						var five: Array[Card] = [cards[a], cards[b], cards[c], cards[d], cards[e]]
						var hr := evaluate(five)
						if best == null or hr.compare_to(best) > 0:
							best = hr
	return best


## 在排除指定点数后，取最大的 count 张单牌
static func _best_kickers(cards: Array[Card], exclude_ranks: Array, count: int) -> Array[Card]:
	var rest: Array = []
	for c in cards:
		if not exclude_ranks.has(c.rank):
			rest.append(c)
	rest.sort_custom(func(a: Card, b: Card) -> bool: return a.rank > b.rank)
	var out: Array[Card] = []
	out.assign(rest.slice(0, count))
	return out


## 从点数集合中找最高顺子的最高张；wheel（A2345）最高张记 5（R-3.1.3）。无顺子返回 -1
static func _best_straight_high(rank_set: Dictionary) -> int:
	for high in range(14, 4, -1):
		var ok := true
		for offset in 5:
			var r := high - offset
			if r == 1:
				r = 14  # wheel 中 A 作 1
			if not rank_set.has(r):
				ok = false
				break
		if ok:
			return high
	return -1


## 取出构成顺子的五张实际牌（rank_set: rank -> Card）
static func _straight_cards(rank_set: Dictionary, high: int) -> Array[Card]:
	var five: Array[Card] = []
	for offset in 5:
		var r := high - offset
		if r == 1:
			r = 14
		five.append(rank_set[r])
	return five


## 多人比牌：返回赢家席位下标数组（可多人平局，R-3.6.4）
## entries: Array of {"seat": int, "rank": HandRank}
static func find_winners(entries: Array) -> Array:
	var best: HandRank = null
	var winners: Array = []
	for e: Dictionary in entries:
		var hr: HandRank = e["rank"]
		if best == null or hr.compare_to(best) > 0:
			best = hr
			winners = [e["seat"]]
		elif hr.compare_to(best) == 0:
			winners.append(e["seat"])
	return winners
