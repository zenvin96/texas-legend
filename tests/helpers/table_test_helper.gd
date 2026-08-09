class_name TableTestHelper
extends RefCounted
## 测试共用工具：搭桌、喂动作、控牌（rig）、事件断言辅助。
## 控牌直接改写引擎状态（GDScript 无私有约束），生产 Core 保持干净。


## 建一张已开局的桌：seats = [{stack, name?}...]，按 0..n-1 入座后 start_hand。
## 首手按钮 = 座位 0（TableEngine 从 -1 顺时针找到的第一个在座位）。
static func make_table(
	stacks: Array, sb: int = 50, bb: int = 100, seed_value: int = 42, seat_count: int = 6
) -> TableEngine:
	var engine := TableEngine.new(seat_count, seed_value)
	engine.state.sb_amount = sb
	engine.state.bb_amount = bb
	for i in stacks.size():
		engine.sit_player(i, "P%d" % i, stacks[i], i != 0)
	var ok := engine.start_hand()
	assert(ok, "start_hand 失败")
	return engine


## 控牌：改写各座位底牌与接下来将发出的公共牌（在任何公共牌发出前调用）。
## hole_by_seat: {seat: "AsAd"}；board: "2c 7d 9h 3s 5c"（将按序成为 flop/turn/river）
static func rig_cards(engine: TableEngine, hole_by_seat: Dictionary, board: String) -> void:
	for seat in hole_by_seat:
		var codes: Array = hole_by_seat[seat].split(" ")
		engine.state.seats[seat].hole = Card.cards_from_codes(codes)
	if board != "":
		var board_cards := Card.cards_from_codes(board.split(" "))
		# 把指定牌放到牌堆顶（其余牌保持在后，避免与已发牌冲突时重复无妨——
		# 测试中 rig 的底牌与公共牌自行保证不重复）
		var rest: Array[Card] = []
		for c in engine.state.deck._cards:
			var dup := false
			for b in board_cards:
				if c.equals(b):
					dup = true
					break
			if not dup:
				rest.append(c)
		var new_order: Array[Card] = []
		new_order.append_array(board_cards)
		new_order.append_array(rest)
		engine.state.deck._cards = new_order


## 依次喂动作：acts = [[seat, {type, amount?}], ...]，全部断言成功
static func play(engine: TableEngine, acts: Array) -> void:
	for a: Array in acts:
		var result: Dictionary = engine.apply_action(a[0], a[1])
		assert(result["ok"], "动作被拒绝: 座位%d %s → %s" % [a[0], str(a[1]), result["error"]])


## 收集指定类型的事件
static func events_of(engine: TableEngine, type: String) -> Array:
	var out: Array = []
	for e: Dictionary in engine.hand_events:
		if e["type"] == type:
			out.append(e)
	return out


## 全桌筹码总量（桌上 stack + 仍在池中的投入）
static func total_chips(engine: TableEngine) -> int:
	var total := 0
	for s in engine.state.seats:
		total += s.stack + s.total_contrib
	return total


## 从合法动作集合中随机取一个合法动作（守恒/万手模拟用）
static func random_legal_action(legal: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var choices: Array = []
	if legal["can_check"]:
		choices.append({"type": "check"})
		choices.append({"type": "check"})
	if legal["can_call"]:
		choices.append({"type": "call"})
		choices.append({"type": "call"})
	if legal["to_call"] > 0:
		choices.append({"type": "fold"})
	if legal["can_bet"]:
		var span: int = legal["bet_max"] - legal["bet_min"]
		var amount: int = legal["bet_min"] + (rng.randi() % (span + 1))
		choices.append({"type": "bet", "amount": amount})
	if legal["can_raise"]:
		choices.append({"type": "raise", "amount": legal["raise_min_to"]})
		choices.append({"type": "raise", "amount": legal["raise_max_to"]})
	return choices[rng.randi() % choices.size()]
