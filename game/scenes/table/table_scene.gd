class_name TableScene
extends Control
## 竖屏牌桌布局（R-7.2）：上段 55% 对手弧排 / 中段 15% 公共牌+底池 / 下段 30% 英雄区。
## 纯视图：所有状态变化由 TableController 经动画队列驱动。
## 视觉：TableFelt 程序绘制桌面（Spec §4），桌布主题直接换呢面渐变基色，文字全是原生控件。

signal back_pressed
signal emote_pressed
signal menu_pressed

const Motion := preload("res://game/ui/poker_motion.gd")

## —— 整屏构图（阶段4，从 CSS mockup 逐项换算，不再沿用旧「55/15/30」骨架）——
## mockup 的牌桌区 = 顶栏以下、行动区以上（region y 150..1900，x 22..1058）；
## 呢面在 region 内缩 34/4/96 设计 px（×2.769）；席位/底池/公共牌按 region 百分比落位。
const TABLE_RECT := Rect2(33, 244, 1014, 1390)

## AI 座位（引擎座位 1..5）：mockup 五席百分比 (12,58)(20,26)(50,13)(80,26)(88,58)，
## 换算成 region 像素中心后，减去 SeatUI 的视觉锚点 (125,110)（头像+名牌的重心）。
const SEAT_POSITIONS := {
	1: Vector2(21, 1055),
	2: Vector2(104, 495),
	3: Vector2(415, 268),
	4: Vector2(726, 495),
	5: Vector2(809, 1055),
}

## 公共牌 5 张一排，牌桌中带（mockup board 中心在 region 44% 高度）
const COMMUNITY_CARD_SIZE := Vector2(150, 210)
const COMMUNITY_SEP := 14
const COMMUNITY_POS := Vector2(
	(1080.0 - (COMMUNITY_CARD_SIZE.x * 5 + COMMUNITY_SEP * 4)) / 2.0, 845)

const HERO_CARD_SIZE := Vector2(230, 322)
const HERO_CARDS_SEP := 20
const HERO_CARDS_POS := Vector2(
	(1080.0 - (HERO_CARD_SIZE.x * 2 + HERO_CARDS_SEP)) / 2.0, 1380)
## 英雄药丸落在呢面下沿与行动区之间的过渡带（mockup hero strip）
const HERO_SEAT_POS := Vector2((1080.0 - SeatUI.HERO_W) / 2.0, 1729)
## 行动区改锚定屏幕底部（见 _build_hero_zone），此常量只表达设计位
const ACTION_PANEL_POS := Vector2(20, 1900)
## 提示条落点：英雄席位下方、预选行上方的窄条
const TOAST_Y := 2012.0
## 发牌/筹码飞行动画的逻辑牌堆（=牌面中带）与底池中心。
const MOTION_DECK_CENTER := Vector2(540, 920)
const MOTION_POT_CENTER := Vector2(540, 775)

var seats: Dictionary = {}  # seat_index -> SeatUI
var community_cards: Array[PlayingCard] = []
var hero_cards: Array[PlayingCard] = []
var action_panel: ActionPanel

var _felt: TableFelt
var _title_label: Label
var _pot_panel: PanelContainer
var _pot_label: Label
var _hero_seat_ui: SeatUI
var _hero_bet_label: Label
var _hand_hint: Label
var _banner_label: Label
var _menu: TableMenu
var _motion_layer: Control
var _active_seat := -1
var _motion_suppressed := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_build_top_bar()
	_build_opponent_seats()
	_build_center()
	_build_hero_zone()
	_build_overlays()
	_build_menu()


func _build_background() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Palette.BG_TABLE
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)

	# 桌布主题（R-6.4）：商店主题的 felt/rim 直接作为渐变基色与围栏色
	var theme_item := GameData.shop_item(String(PlayerData.equipped.get("table_theme", "theme_green")))
	_felt = TableFelt.new()
	_felt.position = TABLE_RECT.position
	_felt.size = TABLE_RECT.size
	_felt.felt_color = Color(String(theme_item.get("felt", "#16564A")))
	_felt.rim_color = Color(String(theme_item.get("rim", "#171E26")))
	add_child(_felt)


func _build_top_bar() -> void:
	# 顶栏只放低频操作（R-7.2.4）；mockup 是透明顶栏：标题 13px + 元信息 10px，无面板底
	var safe_top := PokerStyle.safe_top()
	var bar := HBoxContainer.new()
	bar.position = Vector2(Palette.TABLE_PAD + 20, 16 + safe_top)
	bar.size = Vector2(1080 - (Palette.TABLE_PAD + 20) * 2, 120)
	bar.add_theme_constant_override("separation", 16)
	add_child(bar)

	var back := Button.new()
	PokerStyle.apply_icon_button(back, 100, "ghost")
	back.tooltip_text = tr("common_back")
	_center_icon(back, "back", 44)
	back.pressed.connect(func() -> void: back_pressed.emit())
	bar.add_child(back)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(col)
	_title_label = PokerStyle.body_label("", UIScale.BODY, Palette.TEXT, PokerType.strong())
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_title_label)
	var subtitle := PokerStyle.body_label(
		tr("table_subtitle"), UIScale.MICRO, Palette.TEXT_MUTE)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(subtitle)

	var emote := Button.new()
	PokerStyle.apply_icon_button(emote, 100, "ghost")
	_center_icon(emote, "heart", 48)
	emote.pressed.connect(func() -> void: emote_pressed.emit())
	bar.add_child(emote)

	var menu := Button.new()
	PokerStyle.apply_icon_button(menu, 100, "ghost")
	_center_icon(menu, "menu", 48)
	menu.pressed.connect(_on_menu_button_pressed)
	bar.add_child(menu)


## 把线稿图标铺满一个圆形图标按钮（按钮自身只负责背景与热区）。
func _center_icon(btn: Button, icon_name: String, box: float) -> void:
	var icon := PokerSkin.icon_rect(icon_name, box)
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	btn.add_child(icon)


func _build_opponent_seats() -> void:
	for i in SEAT_POSITIONS:
		var seat := SeatUI.new()
		seat.position = SEAT_POSITIONS[i]
		add_child(seat)
		seats[i] = seat


func _build_center() -> void:
	# 底池药丸（mockup pot pill）：公共牌上方居中，深底 + 金 28% 描边全圆角
	var pot_wrap := CenterContainer.new()
	pot_wrap.position = Vector2(0, 690)
	pot_wrap.size = Vector2(1080, 150)
	pot_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(pot_wrap)

	_pot_panel = PanelContainer.new()
	var pill := StyleBoxFlat.new()
	pill.bg_color = Color("#060E0D", 0.7)
	pill.border_color = Color(Palette.GOLD, 0.28)
	pill.set_border_width_all(Palette.HAIRLINE_W)
	pill.set_corner_radius_all(PokerStyle.RADIUS_PILL)
	pill.content_margin_left = 34
	pill.content_margin_right = 34
	pill.content_margin_top = 16
	pill.content_margin_bottom = 16
	pill.anti_aliasing = true
	_pot_panel.add_theme_stylebox_override("panel", pill)
	_pot_panel.visible = false
	pot_wrap.add_child(_pot_panel)

	var pot_row := HBoxContainer.new()
	pot_row.add_theme_constant_override("separation", 14)
	pot_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_pot_panel.add_child(pot_row)
	pot_row.add_child(PokerSkin.chip_rect(Vector2(34, 34)))
	_pot_label = PokerStyle.body_label(
		"", UIScale.MONEY, PokerStyle.GOLD_BRIGHT, PokerType.numeric())
	_pot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pot_row.add_child(_pot_label)

	var row := HBoxContainer.new()
	row.position = COMMUNITY_POS
	row.add_theme_constant_override("separation", COMMUNITY_SEP)
	add_child(row)
	for i in 5:
		var card := PlayingCard.new()
		card.custom_minimum_size = COMMUNITY_CARD_SIZE
		row.add_child(card)
		community_cards.append(card)


func _build_hero_zone() -> void:
	# 实时最佳牌型提示（R-7.5.1，可在设置关闭——空文本即隐藏）：公共牌正下方
	_hand_hint = PokerStyle.body_label("", UIScale.BODY, PokerStyle.TEAL)
	_hand_hint.position = Vector2(0, 1090)
	_hand_hint.size = Vector2(1080, 56)
	_hand_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_hand_hint)

	_hero_bet_label = PokerStyle.body_label(
		"", UIScale.LABEL, PokerStyle.GOLD_BRIGHT, PokerType.numeric())
	_hero_bet_label.position = Vector2(0, 1230)
	_hero_bet_label.size = Vector2(1080, 52)
	_hero_bet_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_hero_bet_label)

	# 英雄底牌大图：约 22% 屏宽/张（R-7.2.3）
	var hero_row := HBoxContainer.new()
	hero_row.position = HERO_CARDS_POS
	hero_row.add_theme_constant_override("separation", HERO_CARDS_SEP)
	add_child(hero_row)
	for i in 2:
		var card := PlayingCard.new()
		card.custom_minimum_size = HERO_CARD_SIZE
		hero_row.add_child(card)
		hero_cards.append(card)

	_hero_seat_ui = SeatUI.new()
	_hero_seat_ui.hero_mode = true
	_hero_seat_ui.position = HERO_SEAT_POS
	add_child(_hero_seat_ui)
	seats[0] = _hero_seat_ui

	# 行动区锚定屏幕底部：20:9 等更高的机型上多出的高度给牌桌，三键永远贴底
	action_panel = ActionPanel.new()
	action_panel.anchor_left = 0.0
	action_panel.anchor_right = 0.0
	action_panel.anchor_top = 1.0
	action_panel.anchor_bottom = 1.0
	action_panel.offset_left = ACTION_PANEL_POS.x
	action_panel.offset_top = ACTION_PANEL_POS.y - 2340.0
	action_panel.offset_right = ACTION_PANEL_POS.x + 1040.0
	action_panel.offset_bottom = -20.0
	add_child(action_panel)


func _build_overlays() -> void:
	# 临时牌和筹码统一放在这一层，动画结束或跳过时可以一次清空。
	_motion_layer = Control.new()
	_motion_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_motion_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_motion_layer)

	_banner_label = PokerStyle.title_label("", UIScale.TITLE)
	_banner_label.position = Vector2(0, 600)
	_banner_label.size = Vector2(1080, 100)
	add_child(_banner_label)


## 牌桌菜单（设计稿）：只做视图，退出/补码交回 TableController 既有流程。
func _build_menu() -> void:
	_menu = TableMenu.new()
	add_child(_menu)
	_menu.leave_requested.connect(func() -> void: back_pressed.emit())
	_menu.topup_requested.connect(func() -> void: menu_pressed.emit())


func _on_menu_button_pressed() -> void:
	AudioManager.play_sfx("button")
	_menu.open()


## —— 视图 API（由 TableController 调用）——


func set_title(text: String) -> void:
	_title_label.text = text


func set_pot(main_amount: int, side_amounts: Array = []) -> void:
	if main_amount <= 0 and side_amounts.is_empty():
		_pot_label.text = ""
		_pot_panel.visible = false
		return
	# R-7.2.2：有边池时分行显示「主池 / 边池1…」
	var text := "%s  %s" % [tr("table_pot"), GameData.format_chips(main_amount)]
	for i in side_amounts.size():
		text += "\n%s%d %s" % [tr("table_side_pot"), i + 1, GameData.format_chips(side_amounts[i])]
	_pot_label.text = text
	_pot_panel.visible = true


func set_community(codes: Array, highlight: Array = []) -> void:
	for i in 5:
		_reset_card_visual(community_cards[i])
		if i < codes.size():
			community_cards[i].set_card(codes[i])
			community_cards[i].set_highlight(highlight.has(codes[i]))
		else:
			community_cards[i].set_card("")
			community_cards[i].set_highlight(false)


func set_hero_cards(codes: Array, highlight: Array = []) -> void:
	for i in 2:
		_reset_card_visual(hero_cards[i])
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
	_banner_label.scale = Vector2.ONE
	_banner_label.modulate = Color.WHITE


## —— 代码动效（不依赖额外逐帧美术）——


func set_action_seat(seat: int) -> void:
	_active_seat = seat
	for i in seats:
		(seats[i] as SeatUI).set_active(i == seat)


## 两轮依次向在手玩家发牌；对手收到牌背后淡出，英雄牌到位时翻到正面。
func animate_hole_deal(cards_by_seat: Dictionary, hero_seat: int) -> float:
	if _motion_disabled() or _motion_layer == null:
		for card in hero_cards:
			_reset_card_visual(card)
		return 0.0
	for card in hero_cards:
		card.modulate.a = 0.0
		card.scale = Vector2.ONE

	var seat_ids: Array = cards_by_seat.keys()
	seat_ids.sort()
	var step := 0
	for round_index in 2:
		for raw_seat in seat_ids:
			var seat := int(raw_seat)
			if not seats.has(seat):
				continue
			var is_hero := seat == hero_seat
			var final_card: PlayingCard = hero_cards[round_index] if is_hero else null
			var flying_size := final_card.size if is_hero else Vector2(66, 92)
			var flying := _spawn_flying_card("back", flying_size)
			var start := MOTION_DECK_CENTER - flying_size / 2.0
			var target: Vector2
			if is_hero:
				target = _motion_local_position(final_card)
			else:
				# 落点对准头像 tile 中心：牌背短暂盖头像可以，压住名牌不行（顶部重叠修复）
				var seat_ui: SeatUI = seats[seat]
				target = seat_ui.position + SeatUI.AVATAR_POS + Vector2(
					SeatUI.AVATAR_SIZE / 2.0 - flying_size.x / 2.0,
					SeatUI.AVATAR_SIZE / 2.0 - flying_size.y / 2.0)
			var finish := _finish_card_arrival.bind(flying, final_card)
			Motion.fly_arc(
				flying, start, target, Motion.DEAL, step * Motion.DEAL_STAGGER,
				72.0 + float(step % 3) * 18.0,
				Vector2(0.42, 0.42), Vector2.ONE,
				-0.12 if step % 2 == 0 else 0.12, finish)
			step += 1
	return Motion.DEAL + float(step) * Motion.DEAL_STAGGER + Motion.FLIP


## 只动画本街新增的公共牌；牌背飞抵后横向翻开正面。
func animate_community_deal(new_codes: Array, all_codes: Array) -> float:
	set_community(all_codes)
	var first := maxi(0, all_codes.size() - new_codes.size())
	if _motion_disabled() or _motion_layer == null:
		return 0.0
	for offset in new_codes.size():
		var index := first + offset
		if index >= community_cards.size():
			continue
		var final_card := community_cards[index]
		final_card.modulate.a = 0.0
		final_card.scale = Vector2.ONE
		var flying := _spawn_flying_card("back", final_card.size)
		var start := MOTION_DECK_CENTER - final_card.size / 2.0
		var target := _motion_local_position(final_card)
		Motion.fly_arc(
			flying, start, target, Motion.DEAL, offset * 0.08,
			82.0 + offset * 12.0,
			Vector2(0.55, 0.55), Vector2.ONE,
			-0.10 if offset % 2 == 0 else 0.10,
			_finish_card_arrival.bind(flying, final_card))
	return Motion.DEAL + Motion.FLIP + maxf(0.0, float(new_codes.size() - 1) * 0.08)


func animate_blinds(posts: Array) -> float:
	if _motion_disabled():
		return 0.0
	for post: Dictionary in posts:
		_spawn_chips_to_pot(int(post["seat"]), 2, 0.0)
	return Motion.BET_CHIPS + 0.12


func animate_chips_to_pot(seat: int, all_in: bool = false) -> float:
	if _motion_disabled():
		return 0.0
	_spawn_chips_to_pot(seat, 5 if all_in else 3, 0.0)
	return Motion.BET_CHIPS + 0.14


func animate_pot_award(shares: Array) -> float:
	if _motion_disabled():
		return 0.0
	for share_index in shares.size():
		var share: Dictionary = shares[share_index]
		var seat := int(share["seat"])
		if not seats.has(seat):
			continue
		var seat_ui: SeatUI = seats[seat]
		seat_ui.celebrate()
		var chip_size := Vector2(42, 42)
		var target := _seat_chip_anchor(seat_ui, chip_size)
		for chip_index in 4:
			var chip := _spawn_chip(chip_size)
			var delay := share_index * 0.05 + chip_index * 0.045
			Motion.fly_arc(
				chip, MOTION_POT_CENTER - chip_size / 2.0, target,
				Motion.POT_COLLECT, delay, 82.0 + chip_index * 17.0,
				Vector2(0.82, 0.82), Vector2.ONE,
				0.16 if chip_index % 2 == 0 else -0.16,
				_discard_motion_node.bind(chip))
	return Motion.POT_COLLECT + 0.28


func animate_banner() -> void:
	if _banner_label.text == "":
		return
	_banner_label.modulate.a = 1.0
	Motion.pulse(_banner_label, 1.08, 0.38)


## AnimationQueue.skip_all() 会调用这里：清临时节点，并把持久控件恢复最终状态。
func skip_motion() -> void:
	if _motion_layer != null:
		for child in _motion_layer.get_children():
			child.visible = false
			child.queue_free()
	for card in hero_cards:
		_reset_card_visual(card)
	for card in community_cards:
		_reset_card_visual(card)
	for seat in seats.values():
		(seat as SeatUI).reset_transient_motion()
	if _banner_label != null:
		_banner_label.scale = Vector2.ONE


func suppress_motion() -> void:
	_motion_suppressed = true
	skip_motion()


func resume_motion() -> void:
	_motion_suppressed = false


func _motion_disabled() -> bool:
	return _motion_suppressed or Motion.is_instant()


func _spawn_flying_card(code: String, card_size: Vector2) -> PlayingCard:
	var card := PlayingCard.new()
	card.static_display = true
	card.custom_minimum_size = card_size
	card.size = card_size
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_motion_layer.add_child(card)
	card.set_card(code)
	return card


func _spawn_chip(chip_size: Vector2) -> Control:
	var chip := PokerSkin.chip_rect(chip_size)
	chip.size = chip_size
	_motion_layer.add_child(chip)
	return chip


func _spawn_chips_to_pot(seat: int, count: int, initial_delay: float) -> void:
	if not seats.has(seat) or _motion_layer == null:
		return
	var seat_ui: SeatUI = seats[seat]
	var chip_size := Vector2(38, 38)
	var start := _seat_chip_anchor(seat_ui, chip_size)
	var target := MOTION_POT_CENTER - chip_size / 2.0
	for index in count:
		var chip := _spawn_chip(chip_size)
		Motion.fly_arc(
			chip, start + Vector2(index * 3.0, -index * 2.0), target,
			Motion.BET_CHIPS, initial_delay + index * 0.045,
			64.0 + index * 16.0,
			Vector2.ONE, Vector2(0.82, 0.82),
			-0.16 if index % 2 == 0 else 0.16,
			_discard_motion_node.bind(chip))


## 席位筹码堆的画面锚点：对手在筹码行、英雄药丸在中部，两种形态都按实际尺寸取。
func _seat_chip_anchor(seat_ui: SeatUI, chip_size: Vector2) -> Vector2:
	var local_y := SeatUI.STACK_TOP + 8.0
	if seat_ui.hero_mode:
		local_y = seat_ui.size.y / 2.0 - chip_size.y / 2.0
	return seat_ui.position + Vector2(seat_ui.size.x / 2.0 - chip_size.x / 2.0, local_y)


func _motion_local_position(item: Control) -> Vector2:
	return item.global_position - _motion_layer.global_position


func _finish_card_arrival(flying: Control, final_card: PlayingCard) -> void:
	_discard_motion_node(flying)
	if final_card != null and is_instance_valid(final_card):
		Motion.flip_in(final_card)


func _discard_motion_node(item: Control) -> void:
	if is_instance_valid(item):
		item.visible = false
		item.queue_free()


func _reset_card_visual(card: PlayingCard) -> void:
	if card == null:
		return
	card.modulate = Color.WHITE
	card.scale = Vector2.ONE
	card.rotation = 0.0


## 牌桌的提示落在英雄席位下方、预选行上方的窄条里（比大厅的默认位置高）。
## 控制器有 11 处调用，这里保留方法名当薄壳，转交全局 Toast。
func show_toast(text: String, duration: float = 2.0) -> void:
	Toast.show_at(text, TOAST_Y, "plain", duration)


## 表情飞掷动画（R-6.4.3）
func throw_emote(icon: String, from_seat: int, to_seat: int) -> void:
	if not seats.has(from_seat) or not seats.has(to_seat):
		return
	var flying := Label.new()
	flying.text = icon
	flying.add_theme_font_size_override("font_size", UIScale.s(60))
	# 落点取席位头像中心（两种席位形态都按实际尺寸估）
	var from_ui: SeatUI = seats[from_seat]
	var to_ui: SeatUI = seats[to_seat]
	flying.position = from_ui.position + Vector2(
		from_ui.size.x / 2.0 - 30, minf(SeatUI.AVATAR_SIZE, from_ui.size.y) / 2.0 - 20)
	add_child(flying)
	var target: Vector2 = to_ui.position + Vector2(
		to_ui.size.x / 2.0 - 30, minf(SeatUI.AVATAR_SIZE, to_ui.size.y) / 2.0 - 20)
	var tween := create_tween()
	tween.tween_property(flying, "position", target, 0.5 * SettingsManager.anim_scale())
	tween.tween_interval(0.8)
	tween.tween_callback(flying.queue_free)
