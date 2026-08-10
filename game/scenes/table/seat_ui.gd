class_name SeatUI
extends Control
## 对手/英雄席位组件（R-7.2.1）：头像、昵称、筹码、状态标记、行动气泡、
## 环形倒计时、庄家钮、下注筹码堆。
## 视觉：金环圆形头像 + 深色名牌 + 金色筹码数，行动中转青绿激活态。

## 名牌/筹码字号提到可读区间后，220 宽已经装不下 5 字昵称与「加注到 1500」这类气泡，
## 整体加宽到 250；牌桌上的落位以「中心点不变」为准同步左移（见 TableScene.SEAT_POSITIONS）。
const WIDTH := 250.0
const HEIGHT := 316.0
const AVATAR_SIZE := 120.0
const AVATAR_POS := Vector2((WIDTH - AVATAR_SIZE) / 2.0, 0)
const Motion := preload("res://game/ui/poker_motion.gd")

## 头像下方依次是名牌 / 筹码行 / 行动气泡
const PLATE_TOP := AVATAR_SIZE + 6.0
const PLATE_H := 64.0
const STACK_TOP := PLATE_TOP + PLATE_H + 8.0
const STACK_H := 60.0
const BUBBLE_TOP := STACK_TOP + STACK_H + 6.0
const BUBBLE_H := 54.0

var seat_index: int = 0

var _avatar_bg: Panel
var _avatar_ring: TextureRect
var _avatar: Label
var _avatar_art: TextureRect
var _name_label: Label
var _stack_label: Label
var _bubble: Label
var _dealer_badge: Label
var _status_badge: Label
var _bet_label: Label
var _countdown_ratio := -1.0  # <0 = 不显示
var _active := false
var _active_tween: Tween
var _celebration_tween: Tween


func _ready() -> void:
	custom_minimum_size = Vector2(WIDTH, HEIGHT)

	_avatar_bg = Panel.new()
	_avatar_bg.position = AVATAR_POS
	_avatar_bg.size = Vector2(AVATAR_SIZE, AVATAR_SIZE)
	_avatar_bg.add_theme_stylebox_override("panel", _avatar_box(false))
	add_child(_avatar_bg)

	# 金色雕花头像环压在头像外圈（纯装饰，不吃点击）
	_avatar_ring = PokerSkin.ornament_rect(
		"avatar_ring_256", Vector2(AVATAR_SIZE + 18, AVATAR_SIZE + 18))
	_avatar_ring.position = AVATAR_POS - Vector2(9, 9)
	_avatar_ring.size = Vector2(AVATAR_SIZE + 18, AVATAR_SIZE + 18)
	add_child(_avatar_ring)

	# 写实头像铺在圆底上；没有对应贴图时隐藏，退回 emoji 文字
	_avatar_art = TextureRect.new()
	_avatar_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	_avatar_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_avatar_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_avatar_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_avatar_art.visible = false
	_avatar_bg.add_child(_avatar_art)

	_avatar = Label.new()
	_avatar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_avatar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_avatar.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_avatar.add_theme_font_size_override("font_size", UIScale.s(60))
	_avatar_bg.add_child(_avatar)

	var plate := Panel.new()
	plate.position = Vector2(8, PLATE_TOP)
	plate.size = Vector2(WIDTH - 16, PLATE_H)
	plate.add_theme_stylebox_override("panel", _plate_box())
	add_child(plate)

	_name_label = Label.new()
	_name_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name_label.clip_text = true
	PokerType.apply(_name_label, PokerType.strong())
	_name_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.LABEL))
	_name_label.add_theme_color_override("font_color", PokerStyle.IVORY)
	plate.add_child(_name_label)

	var stack_row := HBoxContainer.new()
	stack_row.position = Vector2(0, STACK_TOP)
	stack_row.size = Vector2(WIDTH, STACK_H)
	stack_row.alignment = BoxContainer.ALIGNMENT_CENTER
	stack_row.add_theme_constant_override("separation", 8)
	add_child(stack_row)
	stack_row.add_child(PokerSkin.ornament_rect("poker_chip_256", Vector2(36, 36)))
	_stack_label = Label.new()
	_stack_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	PokerType.apply(_stack_label, PokerType.numeric())
	_stack_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.BODY))
	_stack_label.add_theme_color_override("font_color", PokerStyle.GOLD_BRIGHT)
	stack_row.add_child(_stack_label)

	_bubble = Label.new()
	_bubble.position = Vector2(0, BUBBLE_TOP)
	_bubble.size = Vector2(WIDTH, BUBBLE_H)
	_bubble.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bubble.add_theme_font_size_override("font_size", UIScale.s(UIScale.CAPTION))
	_bubble.add_theme_color_override("font_color", PokerStyle.TEAL)
	add_child(_bubble)

	_dealer_badge = Label.new()
	_dealer_badge.text = "D"
	_dealer_badge.position = Vector2(WIDTH - 62, 4)
	_dealer_badge.size = Vector2(56, 56)
	_dealer_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dealer_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	PokerType.apply(_dealer_badge, PokerType.numeric())
	_dealer_badge.add_theme_font_size_override("font_size", UIScale.s(UIScale.CAPTION))
	_dealer_badge.add_theme_color_override("font_color", PokerStyle.BG_DEEP)
	var badge_bg := Panel.new()
	badge_bg.position = _dealer_badge.position
	badge_bg.size = _dealer_badge.size
	var badge_box := StyleBoxFlat.new()
	badge_box.bg_color = PokerStyle.GOLD_BRIGHT
	badge_box.set_corner_radius_all(28)
	badge_box.anti_aliasing = true
	badge_bg.add_theme_stylebox_override("panel", badge_box)
	badge_bg.visible = false
	add_child(badge_bg)
	_dealer_badge.visible = false
	add_child(_dealer_badge)
	_dealer_badge.set_meta("bg", badge_bg)

	_status_badge = Label.new()
	_status_badge.position = Vector2(0, 2)
	_status_badge.size = Vector2(126, 52)
	_status_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	PokerType.apply(_status_badge, PokerType.numeric())
	_status_badge.add_theme_font_size_override("font_size", UIScale.s(UIScale.CAPTION))
	_status_badge.add_theme_color_override("font_color", PokerStyle.CORAL)
	add_child(_status_badge)

	_bet_label = Label.new()
	_bet_label.position = Vector2(0, -58)
	_bet_label.size = Vector2(WIDTH, 52)
	_bet_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	PokerType.apply(_bet_label, PokerType.numeric())
	_bet_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.LABEL))
	_bet_label.add_theme_color_override("font_color", PokerStyle.GOLD_BRIGHT)
	add_child(_bet_label)


func _avatar_box(active: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(PokerStyle.EMERALD_DEEP, 0.95)
	# 常态的金边由 ornament_avatar_ring 贴图提供，这里只在「行动中」补一圈青绿
	sb.border_color = PokerStyle.TEAL
	sb.set_border_width_all(5 if active else 0)
	sb.set_corner_radius_all(int(AVATAR_SIZE / 2.0))
	sb.shadow_color = Color(PokerStyle.TEAL, 0.55) if active else Color(0, 0, 0, 0.5)
	sb.shadow_size = 12 if active else 6
	sb.anti_aliasing = true
	return sb


func _plate_box() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(PokerStyle.BG_DEEP, 0.85)
	sb.border_color = Color(PokerStyle.GOLD, 0.55)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(22)
	sb.anti_aliasing = true
	return sb


## avatar_icon 可以是 emoji，也可以是 data/shop.json 里的头像 id（avatar_01…）
func setup(seat: int, display_name: String, avatar_icon: String) -> void:
	seat_index = seat
	_name_label.text = display_name
	var art := PokerSkin.avatar(avatar_icon)
	if art != null:
		_avatar_art.texture = art
		_avatar_art.visible = true
		_avatar.text = ""
	else:
		_avatar_art.visible = false
		_avatar.text = avatar_icon


func set_stack(amount: int) -> void:
	_stack_label.text = GameData.format_chips(amount)


func set_bet(amount: int) -> void:
	_bet_label.text = "● %s" % GameData.format_chips(amount) if amount > 0 else ""


func set_dealer(on: bool) -> void:
	_dealer_badge.visible = on
	var bg: Panel = _dealer_badge.get_meta("bg")
	if is_instance_valid(bg):
		bg.visible = on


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
			_set_active(false)
		"all_in":
			modulate = Color.WHITE
			_status_badge.text = "ALL-IN"
			_set_active(false)
		"away":
			modulate = Color(1, 1, 1, 0.3)
			_status_badge.text = "🚪"
			_set_active(false)
		"thinking":
			modulate = Color.WHITE
			_status_badge.text = "…"
			_set_active(true)
		_:
			modulate = Color.WHITE
			_status_badge.text = ""
			_set_active(false)


func _set_active(on: bool) -> void:
	if _active == on or _avatar_bg == null:
		return
	_active = on
	_avatar_bg.add_theme_stylebox_override("panel", _avatar_box(on))
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = null
	if _avatar_ring != null:
		_avatar_ring.scale = Vector2.ONE
		_avatar_ring.modulate = Color.WHITE
		if on:
			_active_tween = Motion.breathe(_avatar_ring)


## TableScene 用这个入口单独控制行动高亮，不改变 folded/all-in 等状态文案。
func set_active(on: bool) -> void:
	_set_active(on)


## 赢家的一次性回弹；不会覆盖当前行动席位的呼吸状态。
func celebrate() -> void:
	if _celebration_tween != null and _celebration_tween.is_valid():
		_celebration_tween.kill()
	_celebration_tween = Motion.pulse(self, 1.09, 0.42)


func reset_transient_motion() -> void:
	if _celebration_tween != null and _celebration_tween.is_valid():
		_celebration_tween.kill()
	_celebration_tween = null
	scale = Vector2.ONE
	rotation = 0.0


## 头像外圈环形倒计时（R-7.2.1）；ratio 1→0，<0 隐藏
func set_countdown(ratio: float) -> void:
	_countdown_ratio = ratio
	queue_redraw()


func _draw() -> void:
	if _countdown_ratio < 0.0:
		return
	var center := AVATAR_POS + Vector2(AVATAR_SIZE, AVATAR_SIZE) / 2.0
	var radius := AVATAR_SIZE / 2.0 + 18.0
	var color := PokerStyle.TEAL if _countdown_ratio > 0.25 else PokerStyle.CORAL
	draw_arc(
		center, radius, -PI / 2, -PI / 2 + TAU * _countdown_ratio, 48, color, 6.0, true
	)
