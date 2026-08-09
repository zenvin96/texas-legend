class_name TableState
extends RefCounted
## 牌桌全量状态。R-3.4.7 要求的显式状态量全部在此；
## 全量可序列化（R-3.9.2 快照 / R-10.6.3 准备度清单）。

## 街（下注圈）
const STREET_PREFLOP := 0
const STREET_FLOP := 1
const STREET_TURN := 2
const STREET_RIVER := 3
const STREET_NAMES := ["preflop", "flop", "turn", "river"]

## 手牌状态机（R-10.1.4）
const PHASE_IDLE := 0
const PHASE_HAND_START := 1
const PHASE_POST_BLINDS := 2
const PHASE_DEAL_HOLE := 3
const PHASE_BET_PREFLOP := 4
const PHASE_DEAL_FLOP := 5
const PHASE_BET_FLOP := 6
const PHASE_DEAL_TURN := 7
const PHASE_BET_TURN := 8
const PHASE_DEAL_RIVER := 9
const PHASE_BET_RIVER := 10
const PHASE_RUN_OUT := 11
const PHASE_SHOWDOWN := 12
const PHASE_PAYOUT := 13
const PHASE_HAND_END := 14

var seat_count: int = 6  # 2~9 可配，Phase 1 产品层固定 6（R-3.2.1）
var seats: Array[SeatState] = []
var sb_amount: int = 50
var bb_amount: int = 100
var table_level_id: String = ""  # 桌型级别（data/tables.json）

var hand_id: int = 0
var phase: int = PHASE_IDLE
var street: int = STREET_PREFLOP
var button: int = -1  # 庄家钮座位（R-3.2.2）
var community: Array[Card] = []
var deck: Deck = null

## —— 当前下注圈状态（R-3.4.7）——
var current_bet: int = 0  # 当前最高注（本街每人应到达的投入）
var last_full_raise_increment: int = 0  # 最后一次完整加注的增量（R-3.5.5/6）
var action_seat: int = -1  # 行动指针
var last_aggressor: int = -1  # 本街最后 bet/raise 者（摊牌顺序，R-3.7.1）
var run_out_happened: bool = false  # 是否经过自动 run out（R-3.4.6）


func _init(p_seat_count: int = 6) -> void:
	seat_count = p_seat_count
	seats = []
	for i in seat_count:
		var s := SeatState.new()
		s.seat_index = i
		seats.append(s)


func street_name() -> String:
	return STREET_NAMES[street]


## 底池总额（各家本手投入之和；未含退回逻辑，退回在入池前完成）
func pot_total() -> int:
	var total := 0
	for s in seats:
		total += s.total_contrib
	return total


## 未弃牌未离桌的席位
func live_seats() -> Array:
	var out: Array = []
	for s in seats:
		if s.is_live():
			out.append(s.seat_index)
	return out


## 可行动（未弃牌未 all-in）席位
func actionable_seats() -> Array:
	var out: Array = []
	for s in seats:
		if s.can_act():
			out.append(s.seat_index)
	return out


## 从 start（含）起顺时针找第一个满足条件的座位；找不到返回 -1
func next_seat_matching(start: int, predicate: Callable) -> int:
	for i in seat_count:
		var idx := (start + i) % seat_count
		if predicate.call(seats[idx]):
			return idx
	return -1


## 从 start 的下一位起顺时针找第一个可行动座位
func next_actionable_after(seat: int) -> int:
	return next_seat_matching(
		(seat + 1) % seat_count, func(s: SeatState) -> bool: return s.can_act()
	)


## 在座且有筹码、可参加下一手的座位数
func seats_ready_for_hand() -> Array:
	var out: Array = []
	for s in seats:
		if s.occupied and s.stack > 0:
			out.append(s.seat_index)
	return out


func is_heads_up() -> bool:
	var n := 0
	for s in seats:
		if s.in_hand:
			n += 1
	return n == 2


## 小盲位（HU 时按钮兼 SB，R-3.2.3）
func sb_seat() -> int:
	if is_heads_up():
		return button
	return next_seat_matching(
		(button + 1) % seat_count, func(s: SeatState) -> bool: return s.in_hand
	)


func bb_seat() -> int:
	return next_seat_matching(
		(sb_seat() + 1) % seat_count, func(s: SeatState) -> bool: return s.in_hand
	)


## —— 序列化（R-3.9.2 快照基础）——
func to_dict() -> Dictionary:
	var seat_dicts: Array = []
	for s in seats:
		seat_dicts.append(s.to_dict())
	return {
		"seat_count": seat_count,
		"seats": seat_dicts,
		"sb_amount": sb_amount,
		"bb_amount": bb_amount,
		"table_level_id": table_level_id,
		"hand_id": hand_id,
		"phase": phase,
		"street": street,
		"button": button,
		"community": Card.codes_from_cards(community),
		"deck": deck.to_dict() if deck != null else null,
		"current_bet": current_bet,
		"last_full_raise_increment": last_full_raise_increment,
		"action_seat": action_seat,
		"last_aggressor": last_aggressor,
		"run_out_happened": run_out_happened,
	}


static func from_dict(data: Dictionary) -> TableState:
	var st := TableState.new(int(data["seat_count"]))
	st.seats.clear()
	for sd: Dictionary in data["seats"]:
		st.seats.append(SeatState.from_dict(sd))
	st.sb_amount = int(data["sb_amount"])
	st.bb_amount = int(data["bb_amount"])
	st.table_level_id = data["table_level_id"]
	st.hand_id = int(data["hand_id"])
	st.phase = int(data["phase"])
	st.street = int(data["street"])
	st.button = int(data["button"])
	st.community = Card.cards_from_codes(data["community"])
	st.deck = Deck.from_dict(data["deck"]) if data["deck"] != null else null
	st.current_bet = int(data["current_bet"])
	st.last_full_raise_increment = int(data["last_full_raise_increment"])
	st.action_seat = int(data["action_seat"])
	st.last_aggressor = int(data["last_aggressor"])
	st.run_out_happened = data["run_out_happened"]
	return st
