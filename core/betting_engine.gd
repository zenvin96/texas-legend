class_name BettingEngine
extends RefCounted
## 下注圈状态机（R-3.4 / R-3.5）：合法动作判定、动作应用、下注圈结束检测。
## 纯静态函数，操作 TableState。所有 UI / AI 只能从 get_legal_actions 的结果中选择。

## 动作类型（"all_in" 为便捷别名，会被归一化为对应的 call/bet/raise 上限）
const FOLD := "fold"
const CHECK := "check"
const CALL := "call"
const BET := "bet"
const RAISE := "raise"
const ALL_IN := "all_in"

## 下注圈结束检测结果
const ROUND_CONTINUES := 0  # 轮到下一位行动
const ROUND_COMPLETE := 1  # 本街结束，进入下一街
const ROUND_RUN_OUT := 2  # 可行动 ≤1 且注已平，自动 run out（R-3.4.6）
const ROUND_HAND_OVER := 3  # 只剩一人未弃牌（R-3.4.5）


## R-3.9.4 超时默认动作：需跟注 > 0 → fold；= 0 → check。
## 放在 Core 供表现层与测试共享口径（TC-B8）。
static func default_timeout_action(legal: Dictionary) -> Dictionary:
	if legal["to_call"] > 0:
		return {"type": FOLD}
	return {"type": CHECK}


## 初始化一条街的下注圈状态。preflop 的盲注与行动指针由 TableEngine 设置。
static func begin_street(state: TableState) -> void:
	state.current_bet = 0
	# R-3.5.3 最小 bet = 1 BB；本街首个完整增量基准即 BB
	state.last_full_raise_increment = state.bb_amount
	state.last_aggressor = -1
	for s in state.seats:
		s.street_contrib = 0
		s.acted_this_round = false
	# R-3.4.2：flop/turn/river 从按钮左侧第一个可行动玩家开始
	# （HU 时按钮左侧即 BB，自然满足 R-3.2.3）
	state.action_seat = state.next_actionable_after(state.button)


## 合法动作集合（R-3.5）。返回：
## {
##   seat, to_call,                    # to_call = 跟平当前最高注还需投入（受筹码上限约束前的名义值）
##   can_fold, can_check,
##   can_call, call_amount, call_is_all_in,
##   can_bet, bet_min, bet_max,        # bet_* 为 "to" 额（本街总投入目标）
##   can_raise, raise_min_to, raise_max_to,
## }
static func get_legal_actions(state: TableState, seat: int) -> Dictionary:
	var s := state.seats[seat]
	var to_call := state.current_bet - s.street_contrib
	var legal := {
		"seat": seat,
		"to_call": to_call,
		"can_fold": true,  # R-3.5.1：轮到即合法（open fold 由 UI 提示）
		"can_check": to_call == 0,
		"can_call": false,
		"call_amount": 0,
		"call_is_all_in": false,
		"can_bet": false,
		"bet_min": 0,
		"bet_max": 0,
		"can_raise": false,
		"raise_min_to": 0,
		"raise_max_to": 0,
	}
	if to_call > 0:
		legal["can_call"] = true
		legal["call_amount"] = mini(to_call, s.stack)  # R-3.5.4 不足自动 call all-in
		legal["call_is_all_in"] = s.stack <= to_call
	if state.current_bet == 0:
		# R-3.5.3 Bet：本街尚无人下注。最小 1 BB；筹码不足 1 BB 时可 all-in bet
		legal["can_bet"] = s.stack > 0
		legal["bet_min"] = mini(state.bb_amount, s.stack)
		legal["bet_max"] = s.stack
	elif s.stack > to_call:
		# R-3.5.6：短 all-in 不重开行动权——「最后完整加注后已行动过」的玩家不能 re-raise
		if not s.acted_this_round:
			var max_to := s.street_contrib + s.stack
			var min_to := state.current_bet + state.last_full_raise_increment
			if max_to > state.current_bet:
				legal["can_raise"] = true
				# 筹码不足最小加注时，唯一合法加注 = all-in（R-3.5.7）
				legal["raise_min_to"] = mini(min_to, max_to)
				legal["raise_max_to"] = max_to
	return legal


## 归一化动作：把 "all_in" 别名转为具体动作；返回 {type, amount}
static func normalize_action(state: TableState, seat: int, action: Dictionary) -> Dictionary:
	var s := state.seats[seat]
	if action.get("type", "") != ALL_IN:
		return action
	var max_to := s.street_contrib + s.stack
	if state.current_bet == 0:
		return {"type": BET, "amount": max_to}
	if max_to > state.current_bet:
		var legal := get_legal_actions(state, seat)
		if legal["can_raise"]:
			return {"type": RAISE, "amount": max_to}
	return {"type": CALL, "amount": 0}


## 校验并应用动作（R-3.5.8：非法即拒绝、状态不变、返回错误）。
## action: {type: fold|check|call|bet|raise|all_in, amount: int}（bet/raise 的 amount 为 "to" 额）
## 返回 {ok: bool, error: String, event: Dictionary}
static func apply(state: TableState, seat: int, raw_action: Dictionary) -> Dictionary:
	if state.action_seat != seat:
		return {"ok": false, "error": "not_your_turn"}
	# 畸形输入（非 String type / 非数值 amount）一律拒绝，不得产生脚本错误（R-3.5.8 权威端思维）
	if not raw_action.get("type", "") is String:
		return {"ok": false, "error": "invalid_action_type"}
	var raw_amount = raw_action.get("amount", 0)
	if not (raw_amount is int or raw_amount is float):
		return {"ok": false, "error": "invalid_amount"}
	if raw_amount is float and raw_amount != floorf(raw_amount):
		return {"ok": false, "error": "invalid_amount"}  # 拒绝小数（拒绝而非修正）
	var action := normalize_action(state, seat, raw_action)
	var kind: String = action.get("type", "")
	var legal := get_legal_actions(state, seat)
	var s := state.seats[seat]

	match kind:
		FOLD:
			s.folded = true
			s.acted_this_round = true
			return _ok_event(state, seat, FOLD, 0)
		CHECK:
			if not legal["can_check"]:
				return {"ok": false, "error": "cannot_check_facing_bet"}
			s.acted_this_round = true
			return _ok_event(state, seat, CHECK, 0)
		CALL:
			if not legal["can_call"]:
				return {"ok": false, "error": "nothing_to_call"}
			var pay: int = legal["call_amount"]
			_commit_chips(s, pay)
			s.acted_this_round = true
			return _ok_event(state, seat, CALL, pay)
		BET:
			if not legal["can_bet"]:
				return {"ok": false, "error": "bet_not_allowed"}
			var to := int(action.get("amount", 0))
			var pay := to - s.street_contrib
			if to > legal["bet_max"]:
				return {"ok": false, "error": "bet_over_max"}
			if to < legal["bet_min"] and pay != s.stack:
				return {"ok": false, "error": "bet_below_min"}
			_commit_chips(s, pay)
			state.current_bet = to
			# 完整 bet（≥1BB）更新增量基准并要求他人重新表态；
			# 短 all-in bet 不动基准（R-3.5.6 同源原则）
			if to >= state.bb_amount:
				state.last_full_raise_increment = to
				_reset_acted_flags_except(state, seat)
			state.last_aggressor = seat
			s.acted_this_round = true
			return _ok_event(state, seat, BET, pay)
		RAISE:
			if not legal["can_raise"]:
				return {"ok": false, "error": "raise_not_allowed"}
			var to := int(action.get("amount", 0))
			var pay := to - s.street_contrib
			if to > legal["raise_max_to"]:
				return {"ok": false, "error": "raise_over_max"}
			# R-3.5.8：低于最小加注且非 all-in → 拒绝（TC-B10）
			if to < state.current_bet + state.last_full_raise_increment and pay != s.stack:
				return {"ok": false, "error": "raise_below_min"}
			if to <= state.current_bet:
				return {"ok": false, "error": "raise_not_above_current"}
			var increment := to - state.current_bet
			_commit_chips(s, pay)
			# R-3.5.6：完整加注（增量 ≥ 基准）才重开行动权并更新基准；
			# 多个连续短 all-in 增量不累计（3.10-7，TDA 口径）
			if increment >= state.last_full_raise_increment:
				state.last_full_raise_increment = increment
				_reset_acted_flags_except(state, seat)
			state.current_bet = to
			state.last_aggressor = seat
			s.acted_this_round = true
			return _ok_event(state, seat, RAISE, pay)
	return {"ok": false, "error": "unknown_action_type"}


## 动作应用后判断下注圈走向，并推进行动指针
static func advance_after_action(state: TableState) -> int:
	var live := state.live_seats()
	if live.size() <= 1:
		return ROUND_HAND_OVER  # R-3.4.5

	# R-3.4.3(a) 独立判定（与 (b) 二选一）：可行动人数 ≤1 且无未跟平的下注 →
	# 没有任何人能再对下注作出反应，立即 run out——不再向唯一可行动玩家请求
	# 无意义的行动（否则其 fold 会白送整池 / 可向死池下注）
	var actionable := state.actionable_seats()
	if actionable.size() == 0:
		return ROUND_RUN_OUT
	if actionable.size() == 1:
		var lone := state.seats[actionable[0]]
		if lone.street_contrib >= state.current_bet:
			return ROUND_RUN_OUT

	if _round_settled(state):
		return ROUND_COMPLETE  # R-3.4.3(b)：此处可行动 ≥2

	# 找下一个需要行动的玩家
	state.action_seat = state.next_actionable_after(state.action_seat)
	return ROUND_CONTINUES


## 下注圈结束条件（R-3.4.3(b)，含 BB option 自然处理：盲注不置 acted 标记）
static func _round_settled(state: TableState) -> bool:
	for s in state.seats:
		if not s.can_act():
			continue
		if s.street_contrib != state.current_bet and state.current_bet > s.street_contrib:
			return false  # 有未跟平的下注
		if not s.acted_this_round:
			return false  # 最后完整加注后尚未表态（含 BB option）
	return true


## 街结束时退回未被跟注的差额（R-3.6.3）。
## 退回只属于存活玩家：弃牌/离桌即放弃全部已投入（R-3.9.1、R-3.4.5——
## 例如 SB 弃牌后，其盲注对短 all-in BB 的差额留池归赢家，不退给弃牌者）。
static func compute_uncalled_refund(state: TableState) -> Dictionary:
	var top_seat := -1
	var top := 0
	for s in state.seats:
		if s.is_live() and s.street_contrib > top:
			top = s.street_contrib
			top_seat = s.seat_index
	if top_seat < 0:
		return {"seat": -1, "amount": 0}
	# 第二高投入含弃牌者：弃牌前已投入的部分视作对最高注的「跟注」，留在池中
	var second := 0
	for s in state.seats:
		if s.seat_index != top_seat:
			second = maxi(second, s.street_contrib)
	if top > second:
		return {"seat": top_seat, "amount": top - second}
	return {"seat": -1, "amount": 0}


static func apply_refund(state: TableState, refund: Dictionary) -> void:
	if refund["seat"] < 0:
		return
	var s := state.seats[refund["seat"]]
	s.stack += refund["amount"]
	s.street_contrib -= refund["amount"]
	s.total_contrib -= refund["amount"]
	if s.all_in and s.stack > 0:
		s.all_in = false  # 全下额被退回后仍有筹码（对手更短的 all-in 被跟满时）


static func _commit_chips(s: SeatState, amount: int) -> void:
	assert(amount <= s.stack, "投入不能超过桌上筹码")
	s.stack -= amount
	s.street_contrib += amount
	s.total_contrib += amount
	if s.stack == 0:
		s.all_in = true


static func _reset_acted_flags_except(state: TableState, seat: int) -> void:
	for s in state.seats:
		if s.seat_index != seat:
			s.acted_this_round = false


static func _ok_event(state: TableState, seat: int, kind: String, paid: int) -> Dictionary:
	var s := state.seats[seat]
	return {
		"ok": true,
		"error": "",
		"event": GameEvents.action_taken(
			seat, kind, paid, s.street_contrib, s.all_in, state.street_name()
		),
	}
