class_name SeatState
extends RefCounted
## 单个座位的完整状态（R-3.4.7 显式状态量的一部分），全量可序列化（R-3.9.2）。

var seat_index: int = 0
var occupied: bool = false
var player_name: String = ""
var is_ai: bool = false
var ai_profile_id: String = ""  # 空 = 人类
var avatar_id: String = ""

var stack: int = 0  # 桌上筹码（table stakes，R-3.8.1）
var hole: Array[Card] = []

## —— 本手内状态 ——
var in_hand: bool = false  # 本手是否被发牌
var folded: bool = false
var all_in: bool = false
var left_table: bool = false  # 本手中离桌（R-3.9.1：视为弃牌，投入留在池中）
var total_contrib: int = 0  # 本手总投入（边池切割依据，R-3.6.1）
var street_contrib: int = 0  # 本街投入
## 「最后一次完整加注之后是否已行动」（R-3.4.7；盲注不算行动 → BB option 自然成立）
var acted_this_round: bool = false


## 仍在争夺底池（未弃牌未离桌）
func is_live() -> bool:
	return in_hand and not folded and not left_table


## 可行动（未弃牌且未 all-in）
func can_act() -> bool:
	return is_live() and not all_in


func to_dict() -> Dictionary:
	return {
		"seat_index": seat_index,
		"occupied": occupied,
		"player_name": player_name,
		"is_ai": is_ai,
		"ai_profile_id": ai_profile_id,
		"avatar_id": avatar_id,
		"stack": stack,
		"hole": Card.codes_from_cards(hole),
		"in_hand": in_hand,
		"folded": folded,
		"all_in": all_in,
		"left_table": left_table,
		"total_contrib": total_contrib,
		"street_contrib": street_contrib,
		"acted_this_round": acted_this_round,
	}


static func from_dict(data: Dictionary) -> SeatState:
	var s := SeatState.new()
	s.seat_index = int(data["seat_index"])
	s.occupied = data["occupied"]
	s.player_name = data["player_name"]
	s.is_ai = data["is_ai"]
	s.ai_profile_id = data["ai_profile_id"]
	s.avatar_id = data.get("avatar_id", "")
	s.stack = int(data["stack"])
	s.hole = Card.cards_from_codes(data["hole"])
	s.in_hand = data["in_hand"]
	s.folded = data["folded"]
	s.all_in = data["all_in"]
	s.left_table = data["left_table"]
	s.total_contrib = int(data["total_contrib"])
	s.street_contrib = int(data["street_contrib"])
	s.acted_this_round = data["acted_this_round"]
	return s
