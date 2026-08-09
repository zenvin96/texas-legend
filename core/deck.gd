class_name Deck
extends RefCounted
## 一副 52 张牌。R-3.3.1：每手开始做一次 Fisher–Yates 完整洗牌，
## 洗牌后整副牌序即已确定；R-3.3.3 不模拟 burn card。

var _cards: Array[Card] = []


func _init() -> void:
	reset()


func reset() -> void:
	_cards.clear()
	for s in 4:
		for r in range(2, 15):
			_cards.append(Card.new(r, s))


## Fisher–Yates（R-10.5.2 固定算法），RNG 由外部注入（R-10.5.1 发牌流）
func shuffle(rng: RandomNumberGenerator) -> void:
	for i in range(_cards.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := _cards[i]
		_cards[i] = _cards[j]
		_cards[j] = tmp


## 从牌顶抽一张（洗牌后牌序固定，任何行动不改变后续发牌）
func draw() -> Card:
	assert(not _cards.is_empty(), "牌堆已空")
	return _cards.pop_front()


func draw_many(count: int) -> Array[Card]:
	var out: Array[Card] = []
	for i in count:
		out.append(draw())
	return out


func remaining() -> int:
	return _cards.size()


## 快照序列化（R-3.9.2）：剩余牌序完整保存
func to_dict() -> Dictionary:
	return {"cards": Card.codes_from_cards(_cards)}


static func from_dict(data: Dictionary) -> Deck:
	var deck := Deck.new()
	deck._cards = Card.cards_from_codes(data["cards"])
	return deck
