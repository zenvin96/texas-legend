extends Control
## 商店（PRD 6.4 / 18.2 表 7）：头像/卡背/桌布/表情四类，代码构建（R-10.3 场景路由）。
## 头像/卡背/桌布走 拥有→装备 状态机（PlayerData.owns/equip_item/can_buy/buy_item）；
## 表情为单次消耗道具，实际购买发生在牌桌内（table_controller._throw_emote），
## 本页只作展示目录，不提供购买入口。
## 视觉：与大厅同一张背景 + 更重的压暗，页签/卡片/按钮统一走 PokerStyle 与组件。

const BACKGROUND := preload("res://assets/generated/art/lobby_background.png")
const CARD_BACK_TEXTURE := preload("res://assets/generated/poker-card-back-emerald.png")

const TYPE_ORDER: Array[String] = ["avatar", "card_back", "table_theme", "emote"]
const TAB_LABEL_KEYS: Array[String] = ["shop_avatars", "shop_card_backs", "shop_themes", "shop_emotes"]

const CARD_W := 490.0
const CARD_H := 380.0
const TABS_TOP := 140.0
const CONTENT_TOP := 258.0
const NAV_BOTTOM_MARGIN := 26.0

var _balance_label: Label
var _tab_buttons: Array[GoldButton] = []
var _grid: GridContainer
var _toast_label: Label
var _current_type: String = "avatar"
var _safe_top: float = 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_safe_top = PokerStyle.safe_top()
	PokerStyle.background_layer(self, BACKGROUND, 0.55)
	_build_top_bar()
	_build_content()
	_build_tabs()
	_build_bottom_nav()
	_build_overlays()
	PlayerData.balance_changed.connect(_on_balance_changed)
	PlayerData.level_up.connect(_on_level_up)
	_select_tab(0)


func _nav_top() -> float:
	return 2340.0 - BottomNav.NAV_HEIGHT - NAV_BOTTOM_MARGIN


func _build_top_bar() -> void:
	var bar := HBoxContainer.new()
	bar.position = Vector2(20, 16 + _safe_top)
	bar.size = Vector2(1040, 104)
	bar.add_theme_constant_override("separation", 16)
	add_child(bar)

	var back := Button.new()
	PokerStyle.apply_icon_button(back, 88, "ghost")
	back.tooltip_text = tr("common_back")
	var back_icon := PokerSkin.icon_rect("back", 42)
	back_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.add_child(back_icon)
	back.pressed.connect(func() -> void:
		AudioManager.play_sfx("button")
		SceneRouter.goto("lobby"))
	bar.add_child(back)

	var title := PokerStyle.title_label(tr("shop_title"), UIScale.TITLE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(title)

	var pill := GoldPanel.new()
	pill.radius = 26
	pill.padding = 16
	bar.add_child(pill)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	pill.add_child(row)
	row.add_child(PokerSkin.ornament_rect("poker_chip_256", Vector2(44, 44)))
	_balance_label = PokerStyle.body_label(
		"", UIScale.BODY, PokerStyle.IVORY, PokerType.numeric())
	row.add_child(_balance_label)
	_update_balance_label()


func _build_tabs() -> void:
	var row := HBoxContainer.new()
	row.position = Vector2(20, TABS_TOP + _safe_top)
	row.size = Vector2(1040, 96)
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	for i in TYPE_ORDER.size():
		var b := GoldButton.make(tr(TAB_LABEL_KEYS[i]), "ghost", UIScale.LABEL)
		b.clip_text = true
		b.custom_minimum_size = Vector2(0, 96)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_select_tab.bind(i))
		row.add_child(b)
		_tab_buttons.append(b)


func _build_content() -> void:
	var content_y := CONTENT_TOP + _safe_top
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(20, content_y)
	scroll.size = Vector2(1040, _nav_top() - content_y - 70.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 24)
	_grid.add_theme_constant_override("v_separation", 24)
	scroll.add_child(_grid)


func _build_bottom_nav() -> void:
	var nav := BottomNav.new()
	nav.position = Vector2(20, _nav_top())
	nav.size = Vector2(1040, BottomNav.NAV_HEIGHT)
	add_child(nav)
	nav.setup("shop")


func _build_overlays() -> void:
	_toast_label = PokerStyle.title_label("", UIScale.HEAD, PokerStyle.CORAL)
	_toast_label.position = Vector2(0, _nav_top() - 96.0)
	_toast_label.size = Vector2(1080, 82)
	add_child(_toast_label)


## —— 页签 ——


func _select_tab(index: int) -> void:
	_current_type = TYPE_ORDER[index]
	for i in _tab_buttons.size():
		_tab_buttons[i].variant = "teal" if i == index else "ghost"
	_refresh_grid()


## —— 商品网格 ——


func _refresh_grid() -> void:
	for child in _grid.get_children():
		child.queue_free()
	for item: Dictionary in GameData.shop_items():
		if String(item["type"]) != _current_type:
			continue
		_grid.add_child(_build_card(item))


func _build_card(item: Dictionary) -> Control:
	var id := String(item["id"])
	var item_type := String(item["type"])
	var owned := item_type != "emote" and PlayerData.owns(id)
	var equipped_now := String(PlayerData.equipped.get(item_type, "")) == id

	var panel := GoldPanel.new()
	panel.padding = 20
	panel.custom_minimum_size = Vector2(CARD_W, CARD_H)
	if equipped_now:
		panel.variant = "emerald"

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	vbox.add_child(_build_icon(item, item_type))

	var name_lbl := PokerStyle.body_label(
		tr(String(item["name_key"])), UIScale.BODY, PokerStyle.IVORY)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.clip_text = true
	vbox.add_child(name_lbl)

	var price_row := GoldPanel.new()
	price_row.radius = 14
	price_row.padding = 10
	price_row.custom_minimum_size = Vector2(0, 88)
	vbox.add_child(price_row)
	var price_box := HBoxContainer.new()
	price_box.alignment = BoxContainer.ALIGNMENT_CENTER
	price_box.add_theme_constant_override("separation", 10)
	price_row.add_child(price_box)
	var price_color := Color(PokerStyle.IVORY_DIM, 0.6) if owned else PokerStyle.GOLD_BRIGHT
	var price_chip := PokerSkin.ornament_rect("poker_chip_256", Vector2(38, 38))
	if owned:
		price_chip.modulate = Color(1, 1, 1, 0.5)
	price_box.add_child(price_chip)
	price_box.add_child(PokerStyle.body_label(
		GameData.format_chips(int(item["price"])), UIScale.BODY, price_color, PokerType.numeric()))

	if item_type == "emote":
		# 表情为单次消耗道具（R-6.4.3），本页只展示价格，不在此处购买（购买发生在牌桌内）。
		var note := PokerStyle.body_label("×1", UIScale.LABEL, PokerStyle.IVORY_DIM)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vbox.add_child(note)
		return panel

	vbox.add_child(_build_state_control(item, id, item_type, owned, equipped_now))
	return panel


func _build_icon(item: Dictionary, item_type: String) -> Control:
	var wrap := CenterContainer.new()
	wrap.custom_minimum_size = Vector2(0, 140)
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	match item_type:
		"card_back":
			wrap.add_child(_card_back_preview(item))
		"table_theme":
			wrap.add_child(_table_theme_preview(item))
		_:  # avatar / emote：写实立绘或大号 emoji，统一放在金环里
			var ring := Panel.new()
			ring.custom_minimum_size = Vector2(136, 136)
			var box := StyleBoxFlat.new()
			box.bg_color = Color(PokerStyle.EMERALD_DEEP, 0.95)
			box.border_color = PokerStyle.GOLD
			box.set_border_width_all(3)
			box.set_corner_radius_all(68)
			box.anti_aliasing = true
			ring.add_theme_stylebox_override("panel", box)
			var portrait := PokerSkin.avatar(String(item["id"]))
			if portrait != null:
				var art := TextureRect.new()
				art.texture = portrait
				art.set_anchors_preset(Control.PRESET_FULL_RECT)
				art.offset_left = 3
				art.offset_top = 3
				art.offset_right = -3
				art.offset_bottom = -3
				art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
				art.mouse_filter = Control.MOUSE_FILTER_IGNORE
				ring.add_child(art)
			else:
				var lbl := Label.new()
				lbl.text = String(item.get("icon", ""))
				lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
				lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				lbl.add_theme_font_size_override("font_size", UIScale.s(66))
				ring.add_child(lbl)
			wrap.add_child(ring)
	return wrap


## 卡背预览：翡翠卡背用贴图，其余用同色纯底（与 PlayingCard 保持一致）
func _card_back_preview(item: Dictionary) -> Control:
	var tint := Color(String(item.get("color", "#2255aa")))
	var frame := Panel.new()
	frame.custom_minimum_size = Vector2(100, 140)
	frame.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	var box := StyleBoxFlat.new()
	box.bg_color = tint.darkened(0.4)
	box.border_color = PokerStyle.GOLD
	box.set_border_width_all(3)
	box.set_corner_radius_all(14)
	box.anti_aliasing = true
	frame.add_theme_stylebox_override("panel", box)

	var tex := TextureRect.new()
	tex.texture = CARD_BACK_TEXTURE
	tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if String(item["id"]) != "back_emerald":
		tex.self_modulate = tint.lightened(0.45)
	frame.add_child(tex)
	return frame


func _table_theme_preview(item: Dictionary) -> Control:
	var frame := Panel.new()
	frame.custom_minimum_size = Vector2(190, 126)
	var rim_box := StyleBoxFlat.new()
	rim_box.bg_color = Color(String(item.get("rim", "#0e3322")))
	rim_box.border_color = PokerStyle.GOLD
	rim_box.set_border_width_all(3)
	rim_box.set_corner_radius_all(20)
	rim_box.anti_aliasing = true
	frame.add_theme_stylebox_override("panel", rim_box)

	var felt := Panel.new()
	felt.position = Vector2(16, 14)
	felt.size = Vector2(158, 98)
	var felt_box := StyleBoxFlat.new()
	felt_box.bg_color = Color(String(item.get("felt", "#1a5c3a")))
	felt_box.set_corner_radius_all(14)
	felt_box.anti_aliasing = true
	felt.add_theme_stylebox_override("panel", felt_box)
	frame.add_child(felt)
	return frame


## 已装备 / 已拥有(可装备) / 可买(含等级门槛) 三态（R-6.4.1/2）
func _build_state_control(
	item: Dictionary, id: String, item_type: String, owned: bool, equipped_now: bool
) -> Control:
	if equipped_now:
		var btn := GoldButton.make(tr("shop_equipped"), "teal", UIScale.HEAD)
		btn.disabled = true
		btn.custom_minimum_size = Vector2(0, 100)
		return btn
	if owned:
		var btn := GoldButton.make(tr("shop_equip"), "gold", UIScale.HEAD)
		btn.custom_minimum_size = Vector2(0, 100)
		btn.pressed.connect(_on_equip_pressed.bind(id))
		return btn
	var need_level := int(item.get("unlock_level", 0))
	if need_level > 0 and PlayerData.level < need_level:
		var lock_btn := GoldButton.make(
			tr("shop_need_level").format({"level": need_level}), "danger", UIScale.LABEL)
		lock_btn.disabled = true
		lock_btn.custom_minimum_size = Vector2(0, 100)
		return lock_btn
	var buy_btn := GoldButton.make(tr("shop_buy"), "green", UIScale.HEAD)
	buy_btn.custom_minimum_size = Vector2(0, 100)
	buy_btn.pressed.connect(_on_buy_pressed.bind(id))
	return buy_btn


## —— 交互 ——


func _on_buy_pressed(id: String) -> void:
	var res := PlayerData.can_buy(id)
	if not bool(res.get("ok", false)):
		match String(res.get("reason", "")):
			"balance":
				_show_toast(tr("shop_not_enough_coins"))
			"level":
				_show_toast(tr("shop_need_level").format({"level": res.get("need_level", 0)}))
		return
	if PlayerData.buy_item(id):
		AudioManager.play_sfx("button")
		AudioManager.haptic("light")
		_refresh_grid()


func _on_equip_pressed(id: String) -> void:
	PlayerData.equip_item(id)
	AudioManager.play_sfx("button")
	AudioManager.haptic("light")
	_refresh_grid()


func _on_balance_changed(_new_balance: int) -> void:
	_update_balance_label()


func _on_level_up(_new_level: int, _reward: int) -> void:
	_refresh_grid()


func _update_balance_label() -> void:
	_balance_label.text = GameData.format_chips(PlayerData.balance)


func _show_toast(text: String, duration: float = 2.0) -> void:
	_toast_label.text = text
	var tween := create_tween()
	tween.tween_interval(duration)
	tween.tween_callback(func() -> void:
		if _toast_label.text == text:
			_toast_label.text = "")
