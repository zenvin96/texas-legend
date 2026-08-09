class_name TableScene
extends Control
## 竖屏牌桌布局（R-7.2）：上段 55% 对手弧排 / 中段 15% 公共牌+底池 / 下段 30% 英雄区。
## 纯视图：所有状态变化由 TableController 经动画队列驱动。

signal back_pressed
signal emote_pressed
signal menu_pressed

## AI 座位（引擎座位 1..5）的弧形排位（基准 1080×2340）
const SEAT_POSITIONS := {
	1: Vector2(40, 620),
	2: Vector2(120, 260),
	3: Vector2(430, 130),
	4: Vector2(740, 260),
	5: Vector2(820, 620),
}

var seats: Dictionary = {}  # seat_index -> SeatUI
var community_cards: Array[PlayingCard] = []
var hero_cards: Array[PlayingCard] = []
var action_panel: ActionPanel

var _felt: ColorRect
var _title_label: Label
var _pot_label: Label
var _hero_seat_ui: SeatUI
var _hero_bet_label: Label
var _hand_hint: Label
var _toast_label: Label
var _banner_label: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_build_top_bar()
	_build_opponent_seats()
	_build_center()
	_build_hero_zone()
	_build_overlays()


func _build_background() -> void:
	_felt = ColorRect.new()
	_felt.set_anchors_preset(Control.PRESET_FULL_RECT)
	var theme_item := GameData.shop_item(String(PlayerData.equipped.get("table_theme", "theme_green")))
	_felt.color = Color(String(theme_item.get("felt", "#1a5c3a")))
	add_child(_felt)


func _build_top_bar() -> void:
	# 顶栏只放低频操作（R-7.2.4）；下移适配安全区（R-15.3）
	var safe_top := 0.0
	var safe := DisplayServer.get_display_safe_area()
	var win_size := DisplayServer.window_get_size()
	if win_size.y > 0:
		safe_top = float(safe.position.y) * (2340.0 / float(win_size.y))
	var bar := HBoxContainer.new()
	bar.position = Vector2(20, 16 + safe_top)
	bar.size = Vector2(1040, 80)
	add_child(bar)
	var back := Button.new()
	back.text = "‹ %s" % tr("common_back")
	back.custom_minimum_size = Vector2(190, 76)
	back.add_theme_font_size_override("font_size", UIScale.s(30))
	back.pressed.connect(func() -> void: back_pressed.emit())
	bar.add_child(back)
	_title_label = Label.new()
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.add_theme_font_size_override("font_size", UIScale.s(30))
	bar.add_child(_title_label)
	var emote := Button.new()
	emote.text = "😀"
	emote.custom_minimum_size = Vector2(90, 76)
	emote.add_theme_font_size_override("font_size", UIScale.s(34))
	emote.pressed.connect(func() -> void: emote_pressed.emit())
	bar.add_child(emote)
	var menu := Button.new()
	menu.text = "☰"
	menu.custom_minimum_size = Vector2(90, 76)
	menu.add_theme_font_size_override("font_size", UIScale.s(34))
	menu.pressed.connect(func() -> void: menu_pressed.emit())
	bar.add_child(menu)


func _build_opponent_seats() -> void:
	for i in SEAT_POSITIONS:
		var seat := SeatUI.new()
		seat.position = SEAT_POSITIONS[i]
		add_child(seat)
		seats[i] = seat


func _build_center() -> void:
	var row := HBoxContainer.new()
	row.position = Vector2(160, 980)
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	for i in 5:
		var card := PlayingCard.new()
		card.custom_minimum_size = Vector2(140, 196)
		row.add_child(card)
		community_cards.append(card)
	_pot_label = Label.new()
	_pot_label.position = Vector2(0, 1200)
	_pot_label.size = Vector2(1080, 40)
	_pot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pot_label.add_theme_font_size_override("font_size", UIScale.s(30))
	_pot_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.5))
	add_child(_pot_label)


func _build_hero_zone() -> void:
	# 英雄底牌大图：约 22% 屏宽/张（R-7.2.3）
	var hero_row := HBoxContainer.new()
	hero_row.position = Vector2(300, 1330)
	hero_row.add_theme_constant_override("separation", 20)
	add_child(hero_row)
	for i in 2:
		var card := PlayingCard.new()
		card.custom_minimum_size = Vector2(230, 322)
		hero_row.add_child(card)
		hero_cards.append(card)
	_hero_seat_ui = SeatUI.new()
	_hero_seat_ui.position = Vector2(20, 1400)
	add_child(_hero_seat_ui)
	seats[0] = _hero_seat_ui
	_hero_bet_label = Label.new()
	_hero_bet_label.position = Vector2(0, 1290)
	_hero_bet_label.size = Vector2(1080, 36)
	_hero_bet_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hero_bet_label.add_theme_font_size_override("font_size", UIScale.s(26))
	_hero_bet_label.add_theme_color_override("font_color", Color(0.95, 0.75, 0.2))
	add_child(_hero_bet_label)
	# 实时最佳牌型提示（R-7.5.1，可在设置关闭——空文本即隐藏）
	_hand_hint = Label.new()
	_hand_hint.position = Vector2(660, 1440)
	_hand_hint.size = Vector2(400, 40)
	_hand_hint.add_theme_font_size_override("font_size", UIScale.s(28))
	_hand_hint.add_theme_color_override("font_color", Color(0.75, 0.95, 0.8))
	add_child(_hand_hint)

	action_panel = ActionPanel.new()
	action_panel.position = Vector2(20, 1900)
	add_child(action_panel)


func _build_overlays() -> void:
	_banner_label = Label.new()
	_banner_label.position = Vector2(0, 830)
	_banner_label.size = Vector2(1080, 60)
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_label.add_theme_font_size_override("font_size", UIScale.s(42))
	_banner_label.add_theme_color_override("font_color", Color(1, 0.95, 0.6))
	add_child(_banner_label)
	_toast_label = Label.new()
	_toast_label.position = Vector2(0, 1830)
	_toast_label.size = Vector2(1080, 44)
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", UIScale.s(28))
	_toast_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	add_child(_toast_label)


## —— 视图 API（由 TableController 调用）——


func set_title(text: String) -> void:
	_title_label.text = text


func set_pot(main_amount: int, side_amounts: Array = []) -> void:
	if main_amount <= 0 and side_amounts.is_empty():
		_pot_label.text = ""
		return
	# R-7.2.2：有边池时分行显示「主池 / 边池1…」
	var text := "%s %s" % [tr("table_pot"), GameData.format_chips(main_amount)]
	for i in side_amounts.size():
		text += "\n%s%d %s" % [tr("table_side_pot"), i + 1, GameData.format_chips(side_amounts[i])]
	_pot_label.text = text


func set_community(codes: Array, highlight: Array = []) -> void:
	for i in 5:
		if i < codes.size():
			community_cards[i].set_card(codes[i])
			community_cards[i].set_highlight(highlight.has(codes[i]))
		else:
			community_cards[i].set_card("")
			community_cards[i].set_highlight(false)


func set_hero_cards(codes: Array, highlight: Array = []) -> void:
	for i in 2:
		if i < codes.size():
			hero_cards[i].set_card(codes[i])
			hero_cards[i].set_highlight(highlight.has(codes[i]))
		else:
			hero_cards[i].set_card("")
			hero_cards[i].set_highlight(false)


func set_hero_bet(amount: int) -> void:
	_hero_bet_label.text = ("● %s" % GameData.format_chips(amount)) if amount > 0 else ""


func set_hand_hint(text: String) -> void:
	_hand_hint.text = text


func show_banner(text: String) -> void:
	_banner_label.text = text


func clear_banner() -> void:
	_banner_label.text = ""


func show_toast(text: String, duration: float = 2.0) -> void:
	_toast_label.text = text
	var tween := create_tween()
	tween.tween_interval(duration)
	tween.tween_callback(func() -> void:
		if _toast_label.text == text:
			_toast_label.text = "")


## 表情飞掷动画（R-6.4.3）
func throw_emote(icon: String, from_seat: int, to_seat: int) -> void:
	if not seats.has(from_seat) or not seats.has(to_seat):
		return
	var flying := Label.new()
	flying.text = icon
	flying.add_theme_font_size_override("font_size", UIScale.s(60))
	flying.position = seats[from_seat].position + Vector2(90, 40)
	add_child(flying)
	var target: Vector2 = seats[to_seat].position + Vector2(90, 40)
	var tween := create_tween()
	tween.tween_property(flying, "position", target, 0.5 * SettingsManager.anim_scale())
	tween.tween_interval(0.8)
	tween.tween_callback(flying.queue_free)
