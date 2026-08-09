class_name PlayingCard
extends Control
## 扑克牌控件（占位美术：色块 + 文字，9.3 三步走第一步）。
## 支持牌背（等 back 色）、四色牌（7.7 色弱友好）、空位占位。

const SUIT_SYMBOLS := ["♠", "♥", "♦", "♣"]
## 标准双色 / 四色（黑桃黑、红心红、方块蓝、梅花绿）
const COLORS_TWO := [Color(0.1, 0.1, 0.12), Color(0.78, 0.15, 0.15), Color(0.78, 0.15, 0.15), Color(0.1, 0.1, 0.12)]
const COLORS_FOUR := [Color(0.1, 0.1, 0.12), Color(0.78, 0.15, 0.15), Color(0.15, 0.35, 0.8), Color(0.1, 0.55, 0.25)]

var card_code: String = ""  # "" = 空位；"back" = 牌背；"As" 等 = 牌面
var highlighted := false

var _bg: ColorRect
var _label: Label
var _suit_label: Label


func _ready() -> void:
	custom_minimum_size = Vector2(96, 134) if custom_minimum_size == Vector2.ZERO else custom_minimum_size
	_bg = ColorRect.new()
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_bg)
	_label = Label.new()
	_label.position = Vector2(8, 2)
	_label.add_theme_font_size_override("font_size", UIScale.s(34))
	add_child(_label)
	_suit_label = Label.new()
	_suit_label.set_anchors_preset(Control.PRESET_CENTER)
	_suit_label.add_theme_font_size_override("font_size", UIScale.s(44))
	_suit_label.position += Vector2(-14, 10)
	add_child(_suit_label)
	_refresh()
	SettingsManager.setting_changed.connect(_on_setting_changed)


func set_card(code: String) -> void:
	card_code = code
	if is_inside_tree():
		_refresh()


func set_highlight(on: bool) -> void:
	highlighted = on
	_refresh()


func _on_setting_changed(key: String, _value) -> void:
	if key == "four_color_deck":
		_refresh()


func _refresh() -> void:
	if _bg == null:
		return
	if card_code == "":
		# 空位占位（R-7.2.2）
		_bg.color = Color(1, 1, 1, 0.10)
		_label.text = ""
		_suit_label.text = ""
		return
	if card_code == "back":
		var back_color := Color("#2255aa")
		var item := GameData.shop_item(String(PlayerData.equipped.get("card_back", "back_classic")))
		if item.has("color"):
			back_color = Color(String(item["color"]))
		_bg.color = back_color
		_label.text = ""
		_suit_label.text = "❖"
		_suit_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
		return
	var card := Card.from_code(card_code)
	var palette := COLORS_FOUR if bool(SettingsManager.get_value("four_color_deck")) else COLORS_TWO
	var color: Color = palette[card.suit]
	_bg.color = Color(1, 0.98, 0.92) if highlighted else Color.WHITE
	if highlighted:
		_bg.color = Color(1.0, 0.95, 0.75)
	_label.text = Card.RANK_CODES[card.rank]
	_label.add_theme_color_override("font_color", color)
	_suit_label.text = SUIT_SYMBOLS[card.suit]
	_suit_label.add_theme_color_override("font_color", color)
