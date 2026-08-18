class_name SeatUI
extends Control
## 席位组件（R-7.2.1），1:1 对齐 mockup 的两种形态：
## · 对手：板岩渐变圆角方块头像 + 紧凑名牌（名 10px / 筹码 11px）+ 金色下注药丸
## · 英雄（hero_mode）：mockup 底部的横向药丸——金渐变头像 + 名字/薄荷筹码 + 计时条，
##   行动中薄荷描边呼吸
## 弃牌整体压暗到 0.36（Spec §9，160ms LINEAR）。

const WIDTH := 250.0
const HEIGHT := 316.0
const AVATAR_SIZE := 120.0
const AVATAR_POS := Vector2((WIDTH - AVATAR_SIZE) / 2.0, 0)
const Motion := preload("res://game/ui/poker_motion.gd")

## 头像下方依次是名牌 / 筹码行 / 行动气泡
const PLATE_TOP := AVATAR_SIZE + 6.0
const PLATE_H := 58.0
const STACK_TOP := PLATE_TOP + PLATE_H + 8.0
const STACK_H := 52.0
const BUBBLE_TOP := STACK_TOP + STACK_H + 6.0
const BUBBLE_H := 48.0

## 英雄药丸形态（mockup hero strip）
const HERO_W := 490.0
const HERO_H := 132.0
const HERO_AVATAR := 92.0
const TIMER_W := 122.0
const TIMER_H := 12.0

## TableScene 在 add_child 之前设置；决定 _ready 走哪套构建
var hero_mode := false

var seat_index: int = 0

var _avatar_bg: Panel
var _avatar: Label
var _name_label: Label
var _stack_label: Label
var _bubble: Label
var _dealer_badge: Label
var _status_badge: Label
var _bet_wrap: CenterContainer
var _bet_label: Label
var _pill: PanelContainer
var _timer_bar: Control
var _timer_fill: Panel
var _countdown_ratio := -1.0  # <0 = 不显示
var _active := false
var _active_tween: Tween
var _celebration_tween: Tween
var _dim_tween: Tween


func _ready() -> void:
	if hero_mode:
		_build_hero()
	else:
		_build_opponent()


## —— 对手形态 ——


func _build_opponent() -> void:
	custom_minimum_size = Vector2(WIDTH, HEIGHT)

	_avatar_bg = Panel.new()
	_avatar_bg.position = AVATAR_POS
	_avatar_bg.size = Vector2(AVATAR_SIZE, AVATAR_SIZE)
	_avatar_bg.add_theme_stylebox_override("panel", PokerStyle.avatar_box(AVATAR_SIZE))
	add_child(_avatar_bg)

	_avatar = Label.new()
	_avatar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_avatar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_avatar.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_avatar.add_theme_font_size_override("font_size", UIScale.s(56))
	_avatar_bg.add_child(_avatar)

	var plate := Panel.new()
	plate.position = Vector2(20, PLATE_TOP)
	plate.size = Vector2(WIDTH - 40, PLATE_H)
	plate.add_theme_stylebox_override("panel", _plate_box())
	add_child(plate)

	# mockup 席位名 10px，中性偏亮
	_name_label = Label.new()
	_name_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name_label.clip_text = true
	PokerType.apply(_name_label, PokerType.body())
	_name_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.MICRO))
	_name_label.add_theme_color_override("font_color", Palette.TEXT_DIM)
	plate.add_child(_name_label)

	# mockup 筹码 11px semibold tnum
	var stack_row := HBoxContainer.new()
	stack_row.position = Vector2(0, STACK_TOP)
	stack_row.size = Vector2(WIDTH, STACK_H)
	stack_row.alignment = BoxContainer.ALIGNMENT_CENTER
	stack_row.add_theme_constant_override("separation", 8)
	add_child(stack_row)
	stack_row.add_child(PokerSkin.chip_rect(Vector2(26, 26)))
	_stack_label = Label.new()
	_stack_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	PokerType.apply(_stack_label, PokerType.numeric())
	_stack_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.CAPTION))
	_stack_label.add_theme_color_override("font_color", Palette.TEXT)
	stack_row.add_child(_stack_label)

	_bubble = Label.new()
	_bubble.position = Vector2(0, BUBBLE_TOP)
	_bubble.size = Vector2(WIDTH, BUBBLE_H)
	_bubble.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bubble.add_theme_font_size_override("font_size", UIScale.s(UIScale.CAPTION))
	_bubble.add_theme_color_override("font_color", Palette.MINT)
	add_child(_bubble)

	_build_dealer_badge(Vector2(WIDTH - 68, 2))
	# 徽章悬在头像 tile 正上方：原 (0,2) 会被头像盖住只露出边角（重叠修复）
	_build_status_badge(Vector2((WIDTH - 150.0) / 2.0, -50))
	_build_bet_pill(Vector2(0, -54), WIDTH)


## —— 英雄药丸形态 ——


func _build_hero() -> void:
	custom_minimum_size = Vector2(HERO_W, HERO_H)

	_pill = PanelContainer.new()
	_pill.position = Vector2.ZERO
	_pill.custom_minimum_size = Vector2(HERO_W, HERO_H)
	_pill.add_theme_stylebox_override("panel", _pill_box(false))
	add_child(_pill)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_pill.add_child(row)

	_avatar_bg = Panel.new()
	_avatar_bg.custom_minimum_size = Vector2(HERO_AVATAR, HERO_AVATAR)
	_avatar_bg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_avatar_bg.add_theme_stylebox_override(
		"panel", PokerStyle.avatar_box(HERO_AVATAR, false, true))
	row.add_child(_avatar_bg)

	_avatar = Label.new()
	_avatar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_avatar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_avatar.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_avatar.add_theme_font_size_override("font_size", UIScale.s(48))
	_avatar_bg.add_child(_avatar)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(col)

	_name_label = Label.new()
	PokerType.apply(_name_label, PokerType.body())
	_name_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.MICRO))
	_name_label.add_theme_color_override("font_color", Palette.TEXT_DIM)
	_name_label.clip_text = true
	col.add_child(_name_label)

	_stack_label = Label.new()
	PokerType.apply(_stack_label, PokerType.numeric())
	_stack_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.HEAD))
	_stack_label.add_theme_color_override("font_color", Palette.MINT)
	col.add_child(_stack_label)

	# 行动计时横条（mockup timer bar），set_countdown 驱动
	_timer_bar = Control.new()
	_timer_bar.custom_minimum_size = Vector2(TIMER_W, TIMER_H)
	_timer_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_timer_bar.visible = false
	row.add_child(_timer_bar)
	var track := Panel.new()
	track.set_anchors_preset(Control.PRESET_FULL_RECT)
	var track_box := StyleBoxFlat.new()
	track_box.bg_color = Palette.hairline(0.12)
	track_box.set_corner_radius_all(int(TIMER_H / 2.0))
	track.add_theme_stylebox_override("panel", track_box)
	_timer_bar.add_child(track)
	_timer_fill = Panel.new()
	_timer_fill.position = Vector2.ZERO
	_timer_fill.size = Vector2(TIMER_W, TIMER_H)
	_timer_bar.add_child(_timer_fill)

	_bubble = Label.new()
	_bubble.position = Vector2(0, -52)
	_bubble.size = Vector2(HERO_W, BUBBLE_H)
	_bubble.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bubble.add_theme_font_size_override("font_size", UIScale.s(UIScale.CAPTION))
	_bubble.add_theme_color_override("font_color", Palette.MINT)
	add_child(_bubble)

	# 庄家钮压在头像右下角（mockup 位置）
	_build_dealer_badge(Vector2(HERO_AVATAR - 22, HERO_H - 68))
	_build_status_badge(Vector2(HERO_W - 150, -44))
	_build_bet_pill(Vector2(0, -104), HERO_W)


## mockup hero pill：深底 + 薄荷描边全圆角；active 提亮描边并开始呼吸
func _pill_box(active: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#080F0E", 0.9)
	sb.border_color = Color(Palette.MINT, 0.8 if active else 0.35)
	sb.set_border_width_all(Palette.HAIRLINE_W + (2 if active else 0))
	sb.set_corner_radius_all(int(HERO_H / 2.0))
	sb.content_margin_left = 16
	sb.content_margin_right = 30
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	sb.anti_aliasing = true
	return sb


## —— 共用子件 ——


func _build_dealer_badge(pos: Vector2) -> void:
	# 庄家钮：白盘深字（Spec §10「flat white disc」，mockup 19px ≈ 53）
	_dealer_badge = Label.new()
	_dealer_badge.text = "D"
	_dealer_badge.position = pos
	_dealer_badge.size = Vector2(53, 53)
	_dealer_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dealer_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	PokerType.apply(_dealer_badge, PokerType.numeric())
	_dealer_badge.add_theme_font_size_override("font_size", UIScale.s(UIScale.MICRO))
	_dealer_badge.add_theme_color_override("font_color", Color("#141B25"))
	var badge_bg := Panel.new()
	badge_bg.position = pos
	badge_bg.size = _dealer_badge.size
	var badge_box := StyleBoxFlat.new()
	badge_box.bg_color = Color("#F5F3EC")
	badge_box.set_corner_radius_all(27)
	badge_box.anti_aliasing = true
	badge_bg.add_theme_stylebox_override("panel", badge_box)
	badge_bg.visible = false
	add_child(badge_bg)
	_dealer_badge.visible = false
	add_child(_dealer_badge)
	_dealer_badge.set_meta("bg", badge_bg)


func _build_status_badge(pos: Vector2) -> void:
	_status_badge = Label.new()
	_status_badge.position = pos
	_status_badge.size = Vector2(150, 44)
	_status_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	PokerType.apply(_status_badge, PokerType.numeric())
	_status_badge.add_theme_font_size_override("font_size", UIScale.s(UIScale.MICRO))
	_status_badge.add_theme_color_override("font_color", Palette.DANGER_TEXT)
	add_child(_status_badge)


func _build_bet_pill(pos: Vector2, width: float) -> void:
	# 下注药丸（mockup bet pill）：金 14% 底 + 金 30% 边，内容自适应居中
	_bet_wrap = CenterContainer.new()
	_bet_wrap.position = pos
	_bet_wrap.size = Vector2(width, 48)
	_bet_wrap.visible = false
	add_child(_bet_wrap)
	var bet_pill := PanelContainer.new()
	var pill_box := StyleBoxFlat.new()
	pill_box.bg_color = Color(Palette.GOLD, 0.14)
	pill_box.border_color = Color(Palette.GOLD, 0.30)
	pill_box.set_border_width_all(Palette.HAIRLINE_W)
	pill_box.set_corner_radius_all(24)
	pill_box.content_margin_left = 18
	pill_box.content_margin_right = 18
	pill_box.content_margin_top = 4
	pill_box.content_margin_bottom = 4
	pill_box.anti_aliasing = true
	bet_pill.add_theme_stylebox_override("panel", pill_box)
	_bet_wrap.add_child(bet_pill)
	_bet_label = Label.new()
	_bet_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	PokerType.apply(_bet_label, PokerType.numeric())
	_bet_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.MICRO))
	_bet_label.add_theme_color_override("font_color", Palette.GOLD_TEXT)
	bet_pill.add_child(_bet_label)


func _plate_box() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#080F0E", 0.82)
	sb.border_color = Palette.hairline(0.09)
	sb.set_border_width_all(Palette.HAIRLINE_W)
	sb.set_corner_radius_all(Palette.RADIUS_PLATE)
	sb.anti_aliasing = true
	return sb


## —— 数据接口（两种形态共用）——


## avatar_icon 可以是 emoji，也可以是 data/shop.json 里的头像 id（avatar_01…，
## 此时解析成该商品的 emoji 图标——写实立绘已随生成素材一并移除）。
func setup(seat: int, display_name: String, avatar_icon: String) -> void:
	seat_index = seat
	_name_label.text = display_name
	var icon := avatar_icon
	var item := GameData.shop_item(avatar_icon)
	if item.has("icon"):
		icon = String(item["icon"])
	_avatar.text = icon


func set_stack(amount: int) -> void:
	_stack_label.text = GameData.format_chips(amount)


func set_bet(amount: int) -> void:
	_bet_label.text = "● %s" % GameData.format_chips(amount)
	_bet_wrap.visible = amount > 0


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
			_dim_seat(Motion.FOLD_ALPHA)  # 弃牌压暗（§9：160ms 到 0.36）
			_status_badge.text = ""
			_set_active(false)
		"all_in":
			_dim_seat(1.0)
			_status_badge.text = "ALL-IN"
			_set_active(false)
		"away":
			_dim_seat(0.3)
			_status_badge.text = "🚪"
			_set_active(false)
		"thinking":
			_dim_seat(1.0)
			_status_badge.text = "…"
			_set_active(true)
		_:
			_dim_seat(1.0)
			_status_badge.text = ""
			_set_active(false)


func _dim_seat(alpha: float) -> void:
	if _dim_tween != null and _dim_tween.is_valid():
		_dim_tween.kill()
	_dim_tween = null
	if is_equal_approx(modulate.a, alpha):
		return
	modulate = Color(1, 1, 1, modulate.a)
	_dim_tween = Motion.dim_to(self, alpha)
	if _dim_tween == null:
		modulate = Color(1, 1, 1, alpha)


func _set_active(on: bool) -> void:
	if _active == on or _avatar_bg == null:
		return
	_active = on
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = null
	if hero_mode:
		_pill.add_theme_stylebox_override("panel", _pill_box(on))
		_pill.scale = Vector2.ONE
		_pill.modulate = Color.WHITE
		if on:
			_active_tween = Motion.breathe(_pill)
		return
	_avatar_bg.add_theme_stylebox_override(
		"panel", PokerStyle.avatar_box(AVATAR_SIZE, on))
	_avatar_bg.scale = Vector2.ONE
	_avatar_bg.modulate = Color.WHITE
	if on:
		_active_tween = Motion.breathe(_avatar_bg)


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


## 行动倒计时：对手画头像外圈弧，英雄驱动药丸里的横条；ratio 1→0，<0 隐藏
func set_countdown(ratio: float) -> void:
	_countdown_ratio = ratio
	if hero_mode:
		_timer_bar.visible = ratio >= 0.0
		if ratio >= 0.0:
			_timer_fill.size = Vector2(TIMER_W * clampf(ratio, 0.0, 1.0), TIMER_H)
			var fill_box := StyleBoxFlat.new()
			fill_box.bg_color = Palette.MINT if ratio > 0.25 else Palette.DANGER
			fill_box.set_corner_radius_all(int(TIMER_H / 2.0))
			_timer_fill.add_theme_stylebox_override("panel", fill_box)
		return
	queue_redraw()


func _draw() -> void:
	if hero_mode or _countdown_ratio < 0.0:
		return
	var center := AVATAR_POS + Vector2(AVATAR_SIZE, AVATAR_SIZE) / 2.0
	var radius := AVATAR_SIZE / 2.0 + 16.0
	var color := Palette.MINT if _countdown_ratio > 0.25 else Palette.DANGER
	draw_arc(
		center, radius, -PI / 2, -PI / 2 + TAU * _countdown_ratio, 48, color, 6.0, true
	)
