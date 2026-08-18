extends Control
## 商店（PRD 6.4 / 18.2 表 7）：头像/卡背/桌布/表情四类，代码构建（R-10.3 场景路由）。
## 头像/卡背/桌布走 拥有→装备 状态机（PlayerData.owns/equip_item/can_buy/buy_item）；
## 表情为单次消耗道具，实际购买发生在牌桌内（table_controller._throw_emote），
## 本页只作展示目录，不提供购买入口。
## 视觉：与大厅同一套程序化深底，页签/卡片/按钮统一走 PokerStyle 与组件。

const TYPE_ORDER: Array[String] = ["avatar", "card_back", "table_theme", "emote"]
const TAB_LABEL_KEYS: Array[String] = ["shop_avatars", "shop_card_backs", "shop_themes", "shop_emotes"]

const SIDE_MARGIN := 50.0
const CONTENT_W := 980.0
const CARD_W := 478.0
const CARD_H := 380.0
const TABS_TOP := 140.0
const CONTENT_TOP := 258.0
const NAV_BOTTOM_MARGIN := 26.0

var _balance_label: Label
var _tab_buttons: Array[GoldButton] = []
var _grid: GridContainer
var _current_type: String = "avatar"
var _safe_top: float = 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_safe_top = PokerStyle.safe_top()
	PokerStyle.background_layer(self)
	_build_top_bar()
	_build_content()
	_build_tabs()
	_build_bottom_nav()
	PlayerData.balance_changed.connect(_on_balance_changed)
	PlayerData.level_up.connect(_on_level_up)
	_select_tab(0)


func _nav_top() -> float:
	return 2340.0 - BottomNav.NAV_HEIGHT - NAV_BOTTOM_MARGIN


## 页头与二级页共用 PageHeader；余额药丸是有状态的，塞进右侧槽位由本页持有。
func _build_top_bar() -> void:
	var header := PageHeader.make(tr("shop_title"))
	add_child(header)

	var pill := PanelContainer.new()
	var pill_box := StyleBoxFlat.new()
	pill_box.bg_color = Palette.PANEL_ALT
	pill_box.border_color = Palette.hairline(0.07)
	pill_box.set_border_width_all(Palette.HAIRLINE_W)
	pill_box.set_corner_radius_all(Palette.RADIUS_CHIP + 3)
	pill_box.content_margin_left = 26
	pill_box.content_margin_right = 26
	pill_box.content_margin_top = 12
	pill_box.content_margin_bottom = 12
	pill_box.anti_aliasing = true
	pill.add_theme_stylebox_override("panel", pill_box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	pill.add_child(row)
	row.add_child(PokerSkin.chip_rect(Vector2(40, 40)))
	_balance_label = PokerStyle.body_label(
		"", UIScale.MONEY, Palette.TEXT, PokerType.numeric())
	row.add_child(_balance_label)
	header.set_right(pill)
	_update_balance_label()


func _build_tabs() -> void:
	var row := HBoxContainer.new()
	row.position = Vector2(SIDE_MARGIN, TABS_TOP + _safe_top)
	row.size = Vector2(CONTENT_W, 96)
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
	scroll.position = Vector2(SIDE_MARGIN, content_y)
	scroll.size = Vector2(CONTENT_W, _nav_top() - content_y - 70.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 24)
	_grid.add_theme_constant_override("v_separation", 24)
	scroll.add_child(_grid)


func _build_bottom_nav() -> void:
	var nav := BottomNav.new()
	nav.position = Vector2(SIDE_MARGIN, _nav_top())
	nav.size = Vector2(CONTENT_W, BottomNav.NAV_HEIGHT)
	add_child(nav)
	nav.setup("shop")

## —— 页签 ——


func _select_tab(index: int) -> void:
	_current_type = TYPE_ORDER[index]
	# mockup 页签：激活 = 实底金 + 深墨字，未激活 = 描边
	for i in _tab_buttons.size():
		_tab_buttons[i].variant = "gold" if i == index else "ghost"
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

	# 价格条用内嵌面（无边框）：卡片里只有最外层描边，去掉「框套框」的线框感
	var price_row := PanelContainer.new()
	var price_inset := PokerStyle.inset()
	price_inset.content_margin_left = 10
	price_inset.content_margin_right = 10
	price_inset.content_margin_top = 8
	price_inset.content_margin_bottom = 8
	price_row.add_theme_stylebox_override("panel", price_inset)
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
		_:  # avatar / emote：板岩渐变圆角方块 + 大号 emoji（与牌桌席位同一语言）
			var tile := Panel.new()
			tile.custom_minimum_size = Vector2(136, 136)
			tile.add_theme_stylebox_override("panel", PokerStyle.avatar_box(136.0))
			var lbl := Label.new()
			lbl.text = String(item.get("icon", ""))
			lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
			lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			lbl.add_theme_font_size_override("font_size", UIScale.s(66))
			tile.add_child(lbl)
			wrap.add_child(tile)
	return wrap


## 卡背预览：与 PlayingCard 的程序牌背同一语言（主题色深底 + 发丝框 + 中央花色）
func _card_back_preview(item: Dictionary) -> Control:
	var tint := Color(String(item.get("color", "#2255aa")))
	var frame := Panel.new()
	frame.custom_minimum_size = Vector2(100, 140)
	var box := StyleBoxFlat.new()
	box.bg_color = tint.darkened(0.35)
	box.border_color = Palette.hairline(0.12)
	box.set_border_width_all(3)
	box.set_corner_radius_all(14)
	box.anti_aliasing = true
	frame.add_theme_stylebox_override("panel", box)

	var mark := Label.new()
	mark.text = "♠"
	mark.set_anchors_preset(Control.PRESET_FULL_RECT)
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mark.add_theme_font_size_override("font_size", UIScale.s(56))
	mark.add_theme_color_override("font_color", Color(tint.lightened(0.55), 0.4))
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(mark)
	return frame


func _table_theme_preview(item: Dictionary) -> Control:
	var frame := Panel.new()
	frame.custom_minimum_size = Vector2(190, 126)
	var rim_box := StyleBoxFlat.new()
	rim_box.bg_color = Color(String(item.get("rim", "#171E26")))
	rim_box.border_color = Palette.hairline(0.12)
	rim_box.set_border_width_all(3)
	rim_box.set_corner_radius_all(20)
	rim_box.anti_aliasing = true
	frame.add_theme_stylebox_override("panel", rim_box)

	var felt := Panel.new()
	felt.position = Vector2(16, 14)
	felt.size = Vector2(158, 98)
	var felt_box := StyleBoxFlat.new()
	felt_box.bg_color = Color(String(item.get("felt", "#16564A")))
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
				Toast.show_text(tr("shop_not_enough_coins"), "warn")
			"level":
				Toast.show_text(
					tr("shop_need_level").format({"level": res.get("need_level", 0)}), "warn")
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
