class_name GameEvents
extends RefCounted
## 事件流定义（R-10.1.2）。事件 = 可 JSON 序列化的 Dictionary，含 "type" 字段。
## 一鱼三吃（R-10.1.3）：同一事件流驱动 ①表现层动画 ②历史/回放 ③Phase 2 网络协议。
## 注意：事件流面向表现层与存档；AI 的输入是 TableEngine.get_observation()，
## 物理上不含对手底牌与牌堆（R-5.1.1，TC-E3）。

const HAND_STARTED := "hand_started"
const BLINDS_POSTED := "blinds_posted"
const HOLE_CARDS_DEALT := "hole_cards_dealt"
const ACTION_REQUESTED := "action_requested"
const ACTION_TAKEN := "action_taken"
const STREET_ADVANCED := "street_advanced"
const UNCALLED_BET_RETURNED := "uncalled_bet_returned"
const SHOWDOWN_STARTED := "showdown_started"
const HOLE_CARDS_REVEALED := "hole_cards_revealed"
const POT_AWARDED := "pot_awarded"
const HAND_ENDED := "hand_ended"


static func hand_started(
	hand_id: int, button: int, sb: int, bb: int, seat_infos: Array, deal_rng_state: String
) -> Dictionary:
	return {
		"type": HAND_STARTED,
		"hand_id": hand_id,
		"button": button,
		"sb": sb,
		"bb": bb,
		"seats": seat_infos,  # [{seat, name, stack, is_ai, profile}]
		"deal_rng_state": deal_rng_state,  # 洗牌前 RNG state（R-8.1 回放重演基石）
	}


static func blinds_posted(posts: Array) -> Dictionary:
	# posts: [{seat, kind: "sb"|"bb", amount, all_in}]（R-3.2.6 盲注不足强制 all-in）
	return {"type": BLINDS_POSTED, "posts": posts}


static func hole_cards_dealt(cards_by_seat: Dictionary) -> Dictionary:
	# cards_by_seat: {seat(int): ["As", "Kd"]}；表现层负责只亮英雄的牌
	return {"type": HOLE_CARDS_DEALT, "cards": cards_by_seat}


static func action_requested(seat: int, legal: Dictionary) -> Dictionary:
	return {"type": ACTION_REQUESTED, "seat": seat, "legal": legal}


static func action_taken(
	seat: int, action: String, paid: int, bet_to: int, is_all_in: bool, street: String
) -> Dictionary:
	# paid = 本次实际投入的筹码；bet_to = 行动后本街总投入（bet/raise 的 "to" 额）
	return {
		"type": ACTION_TAKEN,
		"seat": seat,
		"action": action,
		"paid": paid,
		"bet_to": bet_to,
		"all_in": is_all_in,
		"street": street,
	}


static func street_advanced(street: String, cards: Array, is_run_out: bool) -> Dictionary:
	# cards = 本街新发公共牌代码；is_run_out = 属于 R-3.4.6 自动发牌
	return {"type": STREET_ADVANCED, "street": street, "cards": cards, "run_out": is_run_out}


static func uncalled_bet_returned(seat: int, amount: int) -> Dictionary:
	return {"type": UNCALLED_BET_RETURNED, "seat": seat, "amount": amount}


static func showdown_started(order: Array) -> Dictionary:
	# order = 亮牌顺序（R-3.7.1）
	return {"type": SHOWDOWN_STARTED, "order": order}


static func hole_cards_revealed(seat: int, cards: Array, hand_name_key: String, best_five: Array) -> Dictionary:
	return {
		"type": HOLE_CARDS_REVEALED,
		"seat": seat,
		"cards": cards,
		"hand_name_key": hand_name_key,
		"best_five": best_five,  # 获胜五张高亮用（R-3.7.3）
	}


static func pot_awarded(pot_index: int, amount: int, shares: Array, odd_chip_to: int) -> Dictionary:
	# pot_index: 0 = 主池；shares: [{seat, amount}]；odd_chip_to（R-3.6.5，无余数为 -1）
	return {
		"type": POT_AWARDED,
		"pot_index": pot_index,
		"amount": amount,
		"shares": shares,
		"odd_chip_to": odd_chip_to,
	}


static func hand_ended(summary: Dictionary) -> Dictionary:
	# summary 见 TableEngine._build_hand_summary()
	return {"type": HAND_ENDED, "summary": summary}
