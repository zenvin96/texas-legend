class_name SeatUI
extends Control
## 对手/英雄席位组件（R-7.2.1）：头像、昵称、筹码、状态标记、行动气泡、
## 环形倒计时、庄家钮、下注筹码堆。

var seat_index: int = 0

var _avatar_bg: ColorRect
var _avatar: Label
var _name_label: Label
var _stack_label: Label
var _bubble: Label
var _dealer_badge: Label
var _status_badge: Label
var _bet_label: Label
var _countdown_ratio := -1.0  # <0 = 不显示


func _ready() -> void:
	custom_minimum_size = Vector2(220, 170)
	_avatar_bg = ColorRect.new()
	_avatar_bg.color = Color(0.16, 0.2, 0.24)
	_avatar_bg.size = Vector2(84, 84)
	_avatar_bg.position = Vector2(68, 6)
	add_child(_avatar_bg)
	_avatar = Label.new()
	_avatar.add_theme_font_size_override("font_size", UIScale.s(52))
	_avatar.position = Vector2(82, 16)
	add_child(_avatar)
	_name_label = Label.new()
	_name_label.position = Vector2(0, 92)
	_name_label.size = Vector2(220, 26)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.add_theme_font_size_override("font_size", UIScale.s(22))
	add_child(_name_label)
	_stack_label = Label.new()
	_stack_label.position = Vector2(0, 118)
	_stack_label.size = Vector2(220, 26)
	_stack_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stack_label.add_theme_font_size_override("font_size", UIScale.s(24))
	_stack_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	add_child(_stack_label)
	_bubble = Label.new()
	_bubble.position = Vector2(0, 144)
	_bubble.size = Vector2(220, 26)
	_bubble.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bubble.add_theme_font_size_override("font_size", UIScale.s(22))
	_bubble.add_theme_color_override("font_color", Color(0.7, 0.9, 1.0))
	add_child(_bubble)
	_dealer_badge = Label.new()
	_dealer_badge.text = "Ⓓ"
	_dealer_badge.position = Vector2(30, 10)
	_dealer_badge.add_theme_font_size_override("font_size", UIScale.s(30))
	_dealer_badge.add_theme_color_override("font_color", Color(1, 1, 0.5))
	_dealer_badge.visible = false
	add_child(_dealer_badge)
	_status_badge = Label.new()
	_status_badge.position = Vector2(150, 8)
	_status_badge.add_theme_font_size_override("font_size", UIScale.s(22))
	_status_badge.add_theme_color_override("font_color", Color(1, 0.4, 0.35))
	add_child(_status_badge)
	_bet_label = Label.new()
	_bet_label.position = Vector2(0, -30)
	_bet_label.size = Vector2(220, 28)
	_bet_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bet_label.add_theme_font_size_override("font_size", UIScale.s(24))
	_bet_label.add_theme_color_override("font_color", Color(0.95, 0.75, 0.2))
	add_child(_bet_label)


func setup(seat: int, display_name: String, avatar_icon: String) -> void:
	seat_index = seat
	_name_label.text = display_name
	_avatar.text = avatar_icon


func set_stack(amount: int) -> void:
	_stack_label.text = GameData.format_chips(amount)


func set_bet(amount: int) -> void:
	_bet_label.text = "● %s" % GameData.format_chips(amount) if amount > 0 else ""


func set_dealer(on: bool) -> void:
	_dealer_badge.visible = on


func show_bubble(text: String) -> void:
	_bubble.text = text


func clear_bubble() -> void:
	_bubble.text = ""


## 状态标记：""（正常）/ folded / all_in / away / thinking
func set_status(status: String) -> void:
	match status:
		"folded":
			modulate = Color(1, 1, 1, 0.42)  # 弃牌灰化
			_status_badge.text = ""
		"all_in":
			modulate = Color.WHITE
			_status_badge.text = "ALL-IN"
		"away":
			modulate = Color(1, 1, 1, 0.3)
			_status_badge.text = "🚪"
		"thinking":
			modulate = Color.WHITE
			_status_badge.text = "…"
		_:
			modulate = Color.WHITE
			_status_badge.text = ""


## 头像外圈环形倒计时（R-7.2.1）；ratio 1→0，<0 隐藏
func set_countdown(ratio: float) -> void:
	_countdown_ratio = ratio
	queue_redraw()


func _draw() -> void:
	if _countdown_ratio < 0.0:
		return
	var center := _avatar_bg.position + _avatar_bg.size / 2.0
	var radius := 50.0
	var color := Color(0.3, 0.9, 0.5) if _countdown_ratio > 0.25 else Color(1.0, 0.35, 0.3)
	draw_arc(
		center, radius, -PI / 2, -PI / 2 + TAU * _countdown_ratio, 40, color, 5.0, true
	)
