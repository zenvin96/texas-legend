class_name PotManager
extends RefCounted
## 底池 / 边池构建与分配（R-3.6）。
## 纯静态函数：输入各家投入与弃牌状态，输出分层底池与派彩结果。


## 按每名玩家本手总投入分层切池（R-3.6.1）。
## 返回 [{amount, eligible: Array[int], cap}]，下标 0 = 主池（切割线最低层）。
## 弃牌玩家的投入留在对应层但无资格。
static func build_pots(state: TableState) -> Array:
	# 切割线 = 每个 all-in 未弃牌玩家的总投入（从小到大）+ 存活玩家最高投入线。
	# 线只取自存活玩家 → 每层池必有 ≥1 名资格玩家。
	var caps := {}
	var max_live_contrib := 0
	for s in state.seats:
		if s.is_live():
			max_live_contrib = maxi(max_live_contrib, s.total_contrib)
			if s.all_in and s.total_contrib > 0:
				caps[s.total_contrib] = true
	caps[max_live_contrib] = true
	var lines: Array = caps.keys()
	lines.sort()

	var pots: Array = []
	var prev_line := 0
	for line: int in lines:
		if line <= prev_line:
			continue
		var amount := 0
		var eligible: Array = []
		for s in state.seats:
			amount += clampi(s.total_contrib - prev_line, 0, line - prev_line)
			if s.is_live() and s.total_contrib >= line:
				eligible.append(s.seat_index)
		if amount > 0:
			pots.append({"amount": amount, "eligible": eligible, "cap": line})
		prev_line = line

	# 弃牌/离桌者超出存活最高投入的死钱（R-3.9.1：投入留在底池）并入最后形成的边池
	var dead_overflow := 0
	for s in state.seats:
		dead_overflow += maxi(0, s.total_contrib - max_live_contrib)
	if dead_overflow > 0 and not pots.is_empty():
		pots[pots.size() - 1]["amount"] += dead_overflow
	return pots


## 结算一个池：每池独立比牌（R-3.6.4），平分余数给按钮左侧顺时针第一个赢家（R-3.6.5）。
## ranks: {seat: HandRank}。返回 {shares: [{seat, amount}], odd_chip_to}
static func settle_pot(pot: Dictionary, ranks: Dictionary, state: TableState) -> Dictionary:
	var entries: Array = []
	for seat: int in pot["eligible"]:
		entries.append({"seat": seat, "rank": ranks[seat]})
	var winners: Array = HandEvaluator.find_winners(entries)

	var amount: int = pot["amount"]
	var base := amount / winners.size()
	var remainder := amount % winners.size()

	# 奇数筹码：从按钮左一起顺时针找到的第一个赢家
	var odd_chip_to := -1
	if remainder > 0:
		odd_chip_to = _first_winner_clockwise(winners, state)

	var shares: Array = []
	for seat: int in winners:
		var share := base
		if seat == odd_chip_to:
			share += remainder
		shares.append({"seat": seat, "amount": share})
	return {"shares": shares, "odd_chip_to": odd_chip_to}


static func _first_winner_clockwise(winners: Array, state: TableState) -> int:
	for i in state.seat_count:
		var idx := (state.button + 1 + i) % state.seat_count
		if winners.has(idx):
			return idx
	return winners[0]
