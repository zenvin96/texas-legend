class_name Card
extends RefCounted
## 一张扑克牌（R-3.1.1：标准 52 张，无鬼牌，花色地位相等）。
## 序列化格式为两字符代码，如 "As" = 黑桃 A、"Td" = 方块 T。

const SUIT_SPADES := 0
const SUIT_HEARTS := 1
const SUIT_DIAMONDS := 2
const SUIT_CLUBS := 3

const SUIT_CODES := ["s", "h", "d", "c"]
const SUIT_SYMBOLS := ["♠", "♥", "♦", "♣"]
## rank 2..14（T=10, J=11, Q=12, K=13, A=14）
const RANK_CODES := ["", "", "2", "3", "4", "5", "6", "7", "8", "9", "T", "J", "Q", "K", "A"]

var rank: int  # 2..14
var suit: int  # 0..3


func _init(p_rank: int = 2, p_suit: int = 0) -> void:
	rank = p_rank
	suit = p_suit


## 0..51 的稳定编号（花色 × 13 + 点数偏移），供牌堆与测试使用
func id() -> int:
	return suit * 13 + (rank - 2)


func code() -> String:
	return RANK_CODES[rank] + SUIT_CODES[suit]


## UI 友好显示，如 "A♠"
func display() -> String:
	return RANK_CODES[rank] + SUIT_SYMBOLS[suit]


static func from_code(text: String) -> Card:
	assert(text.length() == 2, "牌代码必须为两字符，如 As")
	var r := RANK_CODES.find(text[0])
	var s := SUIT_CODES.find(text[1])
	assert(r >= 2 and s >= 0, "非法牌代码: %s" % text)
	return Card.new(r, s)


static func from_id(card_id: int) -> Card:
	return Card.new(card_id % 13 + 2, card_id / 13)


## 批量转换：["As","Kd"] -> [Card, Card]
static func cards_from_codes(codes: Array) -> Array[Card]:
	var out: Array[Card] = []
	for c: String in codes:
		out.append(Card.from_code(c))
	return out


## 批量转换：[Card, Card] -> ["As","Kd"]
static func codes_from_cards(cards: Array[Card]) -> Array:
	var out: Array = []
	for c in cards:
		out.append(c.code())
	return out


func equals(other: Card) -> bool:
	return rank == other.rank and suit == other.suit


func _to_string() -> String:
	return code()
