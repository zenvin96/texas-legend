class_name HandRank
extends RefCounted
## 一手最佳五张的评估结果：牌型十级 + kicker 序列 + 最佳五张。
## R-3.1.2 牌型排名；R-3.1.5 kicker 逐级规则；R-3.1.6 平局 = 牌值序列完全相等。

const HIGH_CARD := 1
const PAIR := 2
const TWO_PAIR := 3
const TRIPS := 4
const STRAIGHT := 5
const FLUSH := 6
const FULL_HOUSE := 7
const QUADS := 8
const STRAIGHT_FLUSH := 9
const ROYAL_FLUSH := 10

## 本地化 key（locale/strings.csv），UI 播报用（R-3.7.3）
const NAME_KEYS := {
	HIGH_CARD: "hand_high_card",
	PAIR: "hand_pair",
	TWO_PAIR: "hand_two_pair",
	TRIPS: "hand_trips",
	STRAIGHT: "hand_straight",
	FLUSH: "hand_flush",
	FULL_HOUSE: "hand_full_house",
	QUADS: "hand_quads",
	STRAIGHT_FLUSH: "hand_straight_flush",
	ROYAL_FLUSH: "hand_royal_flush",
}

var category: int = HIGH_CARD
## 决胜序列，按 R-3.1.5 各牌型定义逐级排列（顺子只含最高张，wheel 记 5）
var tiebreak: Array[int] = []
## 构成最佳牌的实际五张（UI 高亮用，R-3.7.3）
var best_five: Array[Card] = []


func _init(p_category: int = HIGH_CARD, p_tiebreak: Array[int] = [], p_best_five: Array[Card] = []) -> void:
	category = p_category
	tiebreak = p_tiebreak
	best_five = p_best_five


## 比较：>0 自身较大，<0 对方较大，==0 平局（花色永不破平局，R-3.1.1）
func compare_to(other: HandRank) -> int:
	if category != other.category:
		return category - other.category
	for i in tiebreak.size():
		if i >= other.tiebreak.size():
			break
		if tiebreak[i] != other.tiebreak[i]:
			return tiebreak[i] - other.tiebreak[i]
	return 0


func name_key() -> String:
	return NAME_KEYS[category]


func to_dict() -> Dictionary:
	return {
		"category": category,
		"name_key": name_key(),
		"tiebreak": tiebreak.duplicate(),
		"best_five": Card.codes_from_cards(best_five),
	}


func _to_string() -> String:
	return "%s %s" % [name_key(), str(tiebreak)]
