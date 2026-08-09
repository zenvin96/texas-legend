extends Control
## 商店（PRD 6.4 / 18.2 表 7）：头像/卡背/桌布/表情四类，代码构建（R-10.3 场景路由）。
## 头像/卡背/桌布走 拥有→装备 状态机（PlayerData.owns/equip_item/can_buy/buy_item）；
## 表情为单次消耗道具，实际购买发生在牌桌内（table_controller._throw_emote），
## 本页只作展示目录，不提供购买入口。

const TYPE_ORDER: Array[String] = ["avatar", "card_back", "table_theme", "emote"]
const TAB_LABEL_KEYS: Array[String] = ["shop_avatars", "shop_card_backs", "shop_themes", "shop_emotes"]

const CARD_W := 508.0
const CARD_H := 340.0

var _balance_label: Label
var _tab_buttons: Array[Button] = []
var _grid: GridContainer
var _toast_label: Label
var _current_type: String = "avatar"


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_build_top_bar()
	_build_content()
	_build_tabs()
	_build_overlays()
	PlayerData.balance_changed.connect(_on_balance_changed)
	PlayerData.level_up.connect(_on_level_up)
	_select_tab(0)


func _safe_top() -> float:
	var safe := DisplayServer.get_display_safe_area()
	var win_size := DisplayServer.window_get_size()
	if win_size.y <= 0:
		return 0.0
	return float(safe.position.y) * (2340.0 / float(win_size.y))


func _build_background() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.07, 0.07, 0.09)
	add_child(bg)


func _build_top_bar() -> void:
	var safe_top := _safe_top()
	var bar := HBoxContainer.new()
	bar.position = Vector2(20, 16 + safe_top)
	bar.size = Vector2(1040, 80)
	add_child(bar)

	var back := Button.new()
	back.text = "‹ %s" % tr("common_back")
	back.custom_minimum_size = Vector2(190, 76)
	back.add_theme_font_size_override("font_size", UIScale.s(30))
	back.pressed.connect(func() -> void: SceneRouter.goto("lobby"))
	bar.add_child(back)

	var title := Label.new()
	title.text = tr("shop_title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", UIScale.s(32))
	bar.add_child(title)

	_balance_label = Label.new()
	_balance_label.custom_minimum_size = Vector2(230, 76)
	_balance_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_balance_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_balance_label.add_theme_font_size_override("font_size", UIScale.s(28))
	_balance_label.add_theme_color_override("font_color", Color(0.95, 0.8, 0.35))
	bar.add_child(_balance_label)
	_update_balance_label()


func _build_tabs() -> void:
	var safe_top := _safe_top()
	var row := HBoxContainer.new()
	row.position = Vector2(20, 112 + safe_top)
	row.size = Vector2(1040, 90)
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	for i in TYPE_ORDER.size():
		var b := Button.new()
		b.text = tr(TAB_LABEL_KEYS[i])
		b.custom_minimum_size = Vector2(0, 90)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggle_mode = true
		b.add_theme_font_size_override("font_size", UIScale.s(26))
		b.pressed.connect(_select_tab.bind(i))
		row.add_child(b)
		_tab_buttons.append(b)


func _build_content() -> void:
	var safe_top := _safe_top()
	var content_y := 218.0 + safe_top
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(20, content_y)
	scroll.size = Vector2(1040, 2340.0 - content_y - 90.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 24)
	_grid.add_theme_constant_override("v_separation", 24)
	scroll.add_child(_grid)


func _build_overlays() -> void:
	_toast_label = Label.new()
	_toast_label.position = Vector2(0, 2246)
	_toast_label.size = Vector2(1080, 50)
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", UIScale.s(28))
	_toast_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.92))
	add_child(_toast_label)


## —— 页签 ——


func _select_tab(index: int) -> void:
	_current_type = TYPE_ORDER[index]
	for i in _tab_buttons.size():
		var b := _tab_buttons[i]
		b.button_pressed = (i == index)
		b.add_theme_color_override("font_color", Color(1, 1, 1) if i == index else Color(0.7, 0.7, 0.75))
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

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(CARD_W, CARD_H)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.14, 0.14, 0.18, 0.95)
	style.set_corner_radius_all(18)
	style.set_border_width_all(2)
	style.border_color = Color(1, 1, 1, 0.08)
	style.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", style)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

	vbox.add_child(_build_icon(item, item_type))

	var name_lbl := Label.new()
	name_lbl.text = tr(String(item["name_key"]))
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_size_override("font_size", UIScale.s(28))
	vbox.add_child(name_lbl)

	var owned := item_type != "emote" and PlayerData.owns(id)

	var price_lbl := Label.new()
	price_lbl.text = "🪙 %s" % GameData.format_chips(int(item["price"]))
	price_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	price_lbl.add_theme_font_size_override("font_size", UIScale.s(26))
	price_lbl.add_theme_color_override(
		"font_color", Color(1, 1, 1, 0.45) if owned else Color(0.95, 0.8, 0.35))
	vbox.add_child(price_lbl)

	if item_type == "emote":
		# 表情为单次消耗道具（R-6.4.3），本页只展示价格，不在此处购买（购买发生在牌桌内）。
		var note := Label.new()
		note.text = "🔄 ×1"
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.add_theme_font_size_override("font_size", UIScale.s(24))
		note.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
		vbox.add_child(note)
		return panel

	vbox.add_child(_build_state_control(item, id, item_type, owned))
	return panel


func _build_icon(item: Dictionary, item_type: String) -> Control:
	var wrap := CenterContainer.new()
	wrap.custom_minimum_size = Vector2(0, 120)
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	match item_type:
		"card_back":
			var swatch := ColorRect.new()
			swatch.color = Color(String(item.get("color", "#2255aa")))
			swatch.custom_minimum_size = Vector2(88, 116)
			wrap.add_child(swatch)
		"table_theme":
			var frame := Control.new()
			frame.custom_minimum_size = Vector2(160, 100)
			var rim := ColorRect.new()
			rim.color = Color(String(item.get("rim", "#0e3322")))
			rim.set_anchors_preset(Control.PRESET_FULL_RECT)
			frame.add_child(rim)
			var felt := ColorRect.new()
			felt.color = Color(String(item.get("felt", "#1a5c3a")))
			felt.position = Vector2(14, 12)
			felt.size = Vector2(132, 76)
			frame.add_child(felt)
			wrap.add_child(frame)
		_:  # avatar / emote：大号 emoji
			var lbl := Label.new()
			lbl.text = String(item.get("icon", ""))
			lbl.add_theme_font_size_override("font_size", UIScale.s(68))
			wrap.add_child(lbl)
	return wrap


## 已装备 / 已拥有(可装备) / 可买(含等级门槛) 三态（R-6.4.1/2）
func _build_state_control(item: Dictionary, id: String, item_type: String, owned: bool) -> Control:
	var equipped_now := String(PlayerData.equipped.get(item_type, "")) == id
	if equipped_now:
		var btn := Button.new()
		btn.text = tr("shop_equipped")
		btn.disabled = true
		_style_action_button(btn)
		return btn
	if owned:
		var btn := Button.new()
		btn.text = tr("shop_equip")
		_style_action_button(btn)
		btn.pressed.connect(_on_equip_pressed.bind(id))
		return btn
	var need_level := int(item.get("unlock_level", 0))
	if need_level > 0 and PlayerData.level < need_level:
		var lock_lbl := Label.new()
		lock_lbl.text = tr("shop_need_level").format({"level": need_level})
		lock_lbl.custom_minimum_size = Vector2(0, 88)
		lock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lock_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lock_lbl.add_theme_font_size_override("font_size", UIScale.s(26))
		lock_lbl.add_theme_color_override("font_color", Color(1, 0.6, 0.6))
		return lock_lbl
	var btn := Button.new()
	btn.text = tr("shop_buy")
	_style_action_button(btn)
	btn.pressed.connect(_on_buy_pressed.bind(id))
	return btn


func _style_action_button(btn: Button) -> void:
	btn.custom_minimum_size = Vector2(0, 88)
	btn.add_theme_font_size_override("font_size", UIScale.s(28))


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
	_balance_label.text = "🪙 %s" % GameData.format_chips(PlayerData.balance)


func _show_toast(text: String, duration: float = 2.0) -> void:
	_toast_label.text = text
	var tween := create_tween()
	tween.tween_interval(duration)
	tween.tween_callback(func() -> void:
		if _toast_label.text == text:
			_toast_label.text = "")
