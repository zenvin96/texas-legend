class_name TableEngine
extends RefCounted
## 牌局编排引擎（R-10.1.1）：按局实例化、随桌销毁（R-10.3.1，绝不 autoload）。
## - 零 Node / 场景树 / Input / Timer 依赖；时间推进 100% 外部驱动（R-10.1.5）
## - 输入 = apply_action(seat, action)，非法即拒（R-3.5.8）
## - 输出 = 可序列化事件流（R-10.1.2），经 event_sink 回调逐条送出
## - 状态机见 R-10.1.4；快照见 R-3.9.2 / 11.3

var state: TableState
## 发牌 RNG 与 AI RNG 两条独立流（R-10.5.1）
var rng_deal: RandomNumberGenerator
var rng_ai: RandomNumberGenerator
## 本手事件日志（快照与回放的组成部分）
var hand_events: Array = []
## 事件回调：func(event: Dictionary) -> void；由表现层 / CLI / 测试订阅
var event_sink: Callable = Callable()

## 本手开始时各家筹码（守恒校验与结算摘要用）
var _stacks_at_hand_start: Dictionary = {}
## 本手洗牌前的发牌 RNG state（R-8.1 历史记录）
var _deal_rng_state_before: String = ""


func _init(seat_count: int = 6, seed_value: int = 0) -> void:
	state = TableState.new(seat_count)
	rng_deal = RandomNumberGenerator.new()
	rng_ai = RandomNumberGenerator.new()
	if seed_value != 0:
		rng_deal.seed = seed_value
		rng_ai.seed = seed_value + 1
	else:
		rng_deal.randomize()
		rng_ai.randomize()


## 入座（两手之间生效，R-3.2.5）
func sit_player(
	seat: int, player_name: String, buy_in: int, is_ai: bool, profile_id: String = "", avatar: String = ""
) -> void:
	assert(state.phase == TableState.PHASE_IDLE or state.phase == TableState.PHASE_HAND_END)
	var s := state.seats[seat]
	s.occupied = true
	s.player_name = player_name
	s.is_ai = is_ai
	s.ai_profile_id = profile_id
	s.avatar_id = avatar
	s.stack = buy_in


## 补码（R-3.8.3：两手之间生效，由外层在 HAND_END/IDLE 时调用）
func add_chips(seat: int, amount: int) -> void:
	assert(state.phase == TableState.PHASE_IDLE or state.phase == TableState.PHASE_HAND_END)
	state.seats[seat].stack += amount


## 离桌（两手之间）
func remove_player(seat: int) -> void:
	assert(state.phase == TableState.PHASE_IDLE or state.phase == TableState.PHASE_HAND_END)
	var s := state.seats[seat]
	s.occupied = false
	s.stack = 0
	s.player_name = ""


## 开始新的一手。返回 false = 人数不足。
## 之后引擎自动推进到第一个 ActionRequested 事件（或直接结束）。
func start_hand() -> bool:
	var ready := state.seats_ready_for_hand()
	if ready.size() < 2:
		return false

	state.hand_id += 1
	state.phase = TableState.PHASE_HAND_START
	state.community.clear()
	state.run_out_happened = false
	state.street = TableState.STREET_PREFLOP
	hand_events.clear()
	_stacks_at_hand_start.clear()

	for s in state.seats:
		s.hole = []
		s.in_hand = false
		s.folded = false
		s.all_in = false
		s.left_table = false
		s.total_contrib = 0
		s.street_contrib = 0
		s.acted_this_round = false
	for seat: int in ready:
		state.seats[seat].in_hand = true
		_stacks_at_hand_start[seat] = state.seats[seat].stack

	# R-3.2.2：按钮顺时针移至下一个在座玩家（空位跳过）；首手取第一个在座位
	state.button = state.next_seat_matching(
		(state.button + 1) % state.seat_count,
		func(s: SeatState) -> bool: return s.in_hand
	)

	# R-3.3.1：洗牌后整副牌序即已确定
	_deal_rng_state_before = str(rng_deal.state)
	state.deck = Deck.new()
	state.deck.shuffle(rng_deal)

	var seat_infos: Array = []
	for seat: int in ready:
		var s := state.seats[seat]
		seat_infos.append({
			"seat": seat, "name": s.player_name, "stack": s.stack,
			"is_ai": s.is_ai, "profile": s.ai_profile_id,
		})
	_emit(GameEvents.hand_started(
		state.hand_id, state.button, state.sb_amount, state.bb_amount,
		seat_infos, _deal_rng_state_before
	))

	_post_blinds()
	_deal_hole_cards()
	_begin_preflop()
	return true


## —— 外部输入（R-10.1.2 对外接口即协议）——


## 应用玩家/AI 动作。非法 → {ok:false, error} 且状态不变（R-3.5.8）。
func apply_action(seat: int, action: Dictionary) -> Dictionary:
	if not _is_betting_phase():
		return {"ok": false, "error": "not_in_betting_phase"}
	var result := BettingEngine.apply(state, seat, action)
	if not result["ok"]:
		return result
	_emit(result["event"])
	_after_action()
	return {"ok": true, "error": ""}


## 本手进行中离桌（R-3.9.1）：视为弃牌，已投入留在底池，桌上剩余筹码由外层回转余额
func leave_mid_hand(seat: int) -> void:
	var s := state.seats[seat]
	if not s.is_live():
		s.occupied = false
		return
	s.folded = true
	s.left_table = true
	s.occupied = false
	_emit(GameEvents.action_taken(seat, BettingEngine.FOLD, 0, s.street_contrib, false, state.street_name()))
	if _is_betting_phase():
		if state.action_seat == seat:
			_after_action()
		else:
			# 非行动位离桌：行动指针不动，仅检查牌局/下注圈是否因此提前结束
			if state.live_seats().size() <= 1:
				_settle_street_refund()
				_hand_over_by_folds()
			elif _condition_a_met():
				# R-3.4.3(a)：离桌使可行动 ≤1 且注已平 → 本街立即结束
				_settle_street_refund()
				_run_out_and_showdown()
			elif BettingEngine._round_settled(state):
				_settle_street_refund()
				if state.actionable_seats().size() <= 1:
					_run_out_and_showdown()
				else:
					_advance_street(false)


## R-3.4.3(a)：可行动人数 ≤1 且无未跟平的下注
func _condition_a_met() -> bool:
	var actionable := state.actionable_seats()
	if actionable.size() == 0:
		return true
	if actionable.size() == 1:
		return state.seats[actionable[0]].street_contrib >= state.current_bet
	return false


## 当前行动位的合法动作（UI/AI 唯一数据源）
func get_legal_actions(seat: int) -> Dictionary:
	return BettingEngine.get_legal_actions(state, seat)


## AI 可观察状态（R-5.1.1：物理上不含对手底牌与牌堆——TC-E3 审查点）
func get_observation(seat: int) -> Dictionary:
	var me := state.seats[seat]
	var opponents: Array = []
	for s in state.seats:
		if s.seat_index == seat or not s.in_hand:
			continue
		opponents.append({
			"seat": s.seat_index,
			"stack": s.stack,
			"folded": s.folded,
			"all_in": s.all_in,
			"street_contrib": s.street_contrib,
			"total_contrib": s.total_contrib,
		})
	return {
		"seat": seat,
		"street": state.street,
		"hole": Card.codes_from_cards(me.hole),
		"community": Card.codes_from_cards(state.community),
		"my_stack": me.stack,
		"my_street_contrib": me.street_contrib,
		"my_total_contrib": me.total_contrib,
		"pot_total": state.pot_total(),
		"current_bet": state.current_bet,
		"bb": state.bb_amount,
		"button": state.button,
		"num_live": state.live_seats().size(),
		"opponents": opponents,
	}


## —— 快照（R-3.9.2 / 11.3）——


func to_snapshot() -> Dictionary:
	return {
		"snapshot_version": 1,
		"state": state.to_dict(),
		"rng_deal": {"seed": str(rng_deal.seed), "state": str(rng_deal.state)},
		"rng_ai": {"seed": str(rng_ai.seed), "state": str(rng_ai.state)},
		"hand_events": hand_events.duplicate(true),
		"stacks_at_hand_start": _stacks_at_hand_start.duplicate(),
		"deal_rng_state_before": _deal_rng_state_before,
	}


static func from_snapshot(raw_snap: Dictionary) -> TableEngine:
	# JSON 往返会把所有 int 变 float（Godot JSON 数值统一为 float）；
	# 事件日志必须逐字段与原生事件一致（TC-D8 对拍），先整体归一化
	var snap: Dictionary = normalize_json_numbers(raw_snap)
	var engine := TableEngine.new()
	engine.state = TableState.from_dict(snap["state"])
	engine.rng_deal.seed = int(snap["rng_deal"]["seed"])
	engine.rng_deal.state = int(snap["rng_deal"]["state"])
	engine.rng_ai.seed = int(snap["rng_ai"]["seed"])
	engine.rng_ai.state = int(snap["rng_ai"]["state"])
	engine.hand_events = snap["hand_events"].duplicate(true)
	engine._stacks_at_hand_start = {}
	for k in snap["stacks_at_hand_start"]:
		engine._stacks_at_hand_start[int(k)] = int(snap["stacks_at_hand_start"][k])
	engine._deal_rng_state_before = snap["deal_rng_state_before"]
	return engine


## 递归把整数值 float 还原为 int（JSON 往返归一化；快照与历史回放共用）
static func normalize_json_numbers(value):
	if value is float and value == floorf(value):
		return int(value)
	if value is Dictionary:
		var out := {}
		for key in value:
			out[key] = normalize_json_numbers(value[key])
		return out
	if value is Array:
		var out: Array = []
		for item in value:
			out.append(normalize_json_numbers(item))
		return out
	return value


## —— 内部流程 ——


func _post_blinds() -> void:
	state.phase = TableState.PHASE_POST_BLINDS
	var sb := state.sb_seat()
	var bb := state.bb_seat()
	var posts: Array = []
	# R-3.2.6：筹码不足时强制以全部筹码 all-in 作为盲注
	var sb_state := state.seats[sb]
	var sb_pay := mini(state.sb_amount, sb_state.stack)
	BettingEngine._commit_chips(sb_state, sb_pay)
	posts.append({"seat": sb, "kind": "sb", "amount": sb_pay, "all_in": sb_state.all_in})
	var bb_state := state.seats[bb]
	var bb_pay := mini(state.bb_amount, bb_state.stack)
	BettingEngine._commit_chips(bb_state, bb_pay)
	posts.append({"seat": bb, "kind": "bb", "amount": bb_pay, "all_in": bb_state.all_in})
	_emit(GameEvents.blinds_posted(posts))


func _deal_hole_cards() -> void:
	# R-3.3.4：逻辑层一次性完成发牌（发牌顺序动画属表现层）
	state.phase = TableState.PHASE_DEAL_HOLE
	# 事件字典键统一用字符串（JSON 序列化往返安全）
	var cards_by_seat := {}
	for s in state.seats:
		if s.in_hand:
			s.hole = state.deck.draw_many(2)
			cards_by_seat[str(s.seat_index)] = Card.codes_from_cards(s.hole)
	_emit(GameEvents.hole_cards_dealt(cards_by_seat))


func _begin_preflop() -> void:
	state.phase = TableState.PHASE_BET_PREFLOP
	state.street = TableState.STREET_PREFLOP
	# 手工设置 preflop 下注圈状态（不走 begin_street：盲注已入池）
	state.current_bet = state.bb_amount
	state.last_full_raise_increment = state.bb_amount  # R-3.5.5：BB 视作首个增量
	state.last_aggressor = -1
	for s in state.seats:
		s.acted_this_round = false  # 盲注不算行动 → BB option（R-3.4.4）
	# R-3.4.2：UTG = BB 左一（HU 时即按钮/SB，满足 R-3.2.3）
	var bb := state.bb_seat()
	state.action_seat = state.next_actionable_after(bb)
	if state.action_seat < 0:
		# 盲注已让所有人 all-in → 直接 run out
		_settle_street_refund()
		_run_out_and_showdown()
		return
	if state.actionable_seats().size() == 1:
		# 仅剩一名可行动玩家：若其已跟平当前注（如 BB），对手全 all-in、行动无意义 → run out；
		# 若仍需跟注（其余人盲注 all-in 不足），必须请求其行动（call/fold）
		var lone := state.seats[state.action_seat]
		if lone.street_contrib >= state.current_bet:
			_settle_street_refund()
			_run_out_and_showdown()
			return
	_request_action()


func _after_action() -> void:
	var outcome := BettingEngine.advance_after_action(state)
	_resolve_round_outcome(outcome)


func _resolve_round_outcome(outcome: int) -> void:
	match outcome:
		BettingEngine.ROUND_CONTINUES:
			_request_action()
		BettingEngine.ROUND_COMPLETE:
			_settle_street_refund()
			_advance_street(false)
		BettingEngine.ROUND_RUN_OUT:
			_settle_street_refund()
			_run_out_and_showdown()
		BettingEngine.ROUND_HAND_OVER:
			_settle_street_refund()
			_hand_over_by_folds()


func _request_action() -> void:
	_emit(GameEvents.action_requested(state.action_seat, get_legal_actions(state.action_seat)))


func _settle_street_refund() -> void:
	# R-3.6.3：未被跟注的下注退回
	var refund := BettingEngine.compute_uncalled_refund(state)
	if refund["amount"] > 0:
		BettingEngine.apply_refund(state, refund)
		_emit(GameEvents.uncalled_bet_returned(refund["seat"], refund["amount"]))


## 正常推进到下一街（仍有 ≥2 可行动玩家）
func _advance_street(is_run_out: bool) -> void:
	match state.street:
		TableState.STREET_PREFLOP:
			state.street = TableState.STREET_FLOP
			state.phase = TableState.PHASE_BET_FLOP
			var flop := state.deck.draw_many(3)
			state.community.append_array(flop)
			_emit(GameEvents.street_advanced("flop", Card.codes_from_cards(flop), is_run_out))
		TableState.STREET_FLOP:
			state.street = TableState.STREET_TURN
			state.phase = TableState.PHASE_BET_TURN
			var turn := state.deck.draw_many(1)
			state.community.append_array(turn)
			_emit(GameEvents.street_advanced("turn", Card.codes_from_cards(turn), is_run_out))
		TableState.STREET_TURN:
			state.street = TableState.STREET_RIVER
			state.phase = TableState.PHASE_BET_RIVER
			var river := state.deck.draw_many(1)
			state.community.append_array(river)
			_emit(GameEvents.street_advanced("river", Card.codes_from_cards(river), is_run_out))
		TableState.STREET_RIVER:
			_showdown()
			return
	if is_run_out:
		return
	BettingEngine.begin_street(state)
	_request_action()


## R-3.4.6 自动 run out：翻开 all-in 未弃牌玩家底牌 → 连续发完公共牌 → 摊牌
func _run_out_and_showdown() -> void:
	if state.street == TableState.STREET_RIVER:
		_showdown()
		return
	state.phase = TableState.PHASE_RUN_OUT
	state.run_out_happened = true
	# R-3.4.6：run out 开始前所有 all-in 未弃牌玩家的底牌自动翻开
	for seat: int in state.live_seats():
		var s := state.seats[seat]
		_emit(GameEvents.hole_cards_revealed(seat, Card.codes_from_cards(s.hole), "", []))
	while state.street != TableState.STREET_RIVER:
		_advance_street(true)
	_showdown()


func _showdown() -> void:
	state.phase = TableState.PHASE_SHOWDOWN
	var live := state.live_seats()
	var order := _showdown_order(live)
	_emit(GameEvents.showdown_started(order))

	# R-3.7.2：所有到达摊牌的底牌全部进入事件流（UI 决定亮/盖）
	var ranks := {}
	for seat: int in order:
		var s := state.seats[seat]
		var rank := _rank_for_seat(seat)
		ranks[seat] = rank
		_emit(GameEvents.hole_cards_revealed(
			seat, Card.codes_from_cards(s.hole), rank.name_key(),
			Card.codes_from_cards(rank.best_five)
		))
	_payout_showdown(ranks)


## R-3.7.1 摊牌顺序
func _showdown_order(live: Array) -> Array:
	var start: int
	if state.run_out_happened or state.last_aggressor < 0:
		# 无河牌下注（或 run out）：按钮左侧第一个未弃牌者先亮
		start = state.next_seat_matching(
			(state.button + 1) % state.seat_count,
			func(s: SeatState) -> bool: return s.is_live()
		)
	else:
		start = state.last_aggressor
	var order: Array = []
	for i in state.seat_count:
		var idx := (start + i) % state.seat_count
		if live.has(idx):
			order.append(idx)
	return order


func _payout_showdown(ranks: Dictionary) -> void:
	state.phase = TableState.PHASE_PAYOUT
	var pots := PotManager.build_pots(state)
	var pot_results: Array = []
	# R-3.6.2：从最后形成（切割线最高）的边池开始结算，主池最后
	for i in range(pots.size() - 1, -1, -1):
		var pot: Dictionary = pots[i]
		var settle := PotManager.settle_pot(pot, ranks, state)
		for share: Dictionary in settle["shares"]:
			state.seats[share["seat"]].stack += share["amount"]
		_emit(GameEvents.pot_awarded(i, pot["amount"], settle["shares"], settle["odd_chip_to"]))
		pot_results.append({"pot_index": i, "amount": pot["amount"], "shares": settle["shares"]})
	_end_hand(pot_results, ranks)


## R-3.4.5：只剩一人未弃牌 → 立即收池，不摊牌不亮牌
func _hand_over_by_folds() -> void:
	state.phase = TableState.PHASE_PAYOUT
	var live := state.live_seats()
	var winner: int = live[0]
	var amount := state.pot_total()
	state.seats[winner].stack += amount
	var shares: Array = [{"seat": winner, "amount": amount}]
	_emit(GameEvents.pot_awarded(0, amount, shares, -1))
	_end_hand([{"pot_index": 0, "amount": amount, "shares": shares}], {})


func _end_hand(pot_results: Array, ranks: Dictionary) -> void:
	state.phase = TableState.PHASE_HAND_END
	_emit(GameEvents.hand_ended(_build_hand_summary(pot_results, ranks)))
	state.action_seat = -1
	# 底池已全部派出：清零本手投入（使「stack + 池内投入」的守恒不变量在任意时点成立）
	for s in state.seats:
		s.total_contrib = 0
		s.street_contrib = 0


func _build_hand_summary(pot_results: Array, ranks: Dictionary) -> Dictionary:
	# 键统一字符串化（JSON 序列化往返安全）
	var net := {}
	var stacks := {}
	for seat in _stacks_at_hand_start:
		var s := state.seats[seat]
		net[str(seat)] = s.stack - _stacks_at_hand_start[seat]
		stacks[str(seat)] = s.stack
	var rank_dicts := {}
	for seat in ranks:
		rank_dicts[str(seat)] = ranks[seat].to_dict()
	var winners: Array = []
	for pr: Dictionary in pot_results:
		for share: Dictionary in pr["shares"]:
			if not winners.has(share["seat"]):
				winners.append(share["seat"])
	return {
		"hand_id": state.hand_id,
		"button": state.button,
		"board": Card.codes_from_cards(state.community),
		"net": net,
		"stacks": stacks,
		"pots": pot_results,
		"winners": winners,
		"showdown": not ranks.is_empty(),
		"showdown_ranks": rank_dicts,
		"run_out": state.run_out_happened,
	}


func _rank_for_seat(seat: int) -> HandRank:
	var s := state.seats[seat]
	var seven: Array[Card] = []
	seven.append_array(s.hole)
	seven.append_array(state.community)
	return HandEvaluator.evaluate(seven)


func _is_betting_phase() -> bool:
	return state.phase in [
		TableState.PHASE_BET_PREFLOP, TableState.PHASE_BET_FLOP,
		TableState.PHASE_BET_TURN, TableState.PHASE_BET_RIVER,
	]


func _emit(event: Dictionary) -> void:
	hand_events.append(event)
	if event_sink.is_valid():
		event_sink.call(event)
