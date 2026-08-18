class_name TableMenu
extends Control
## 牌桌菜单弹层。
## 半透明遮罩 + 中央金色玻璃面板：继续游戏 / 牌局历史 / 设置 / 退出牌局 + 音效、振动开关。
## 纯视图层：不碰牌局状态，遮罩会吞掉点击，牌桌照常在底层运行；
## 「退出牌局 / 补码」通过信号交回 TableController 的既有流程处理。

signal leave_requested
signal topup_requested

const PANEL_W := 880.0


var _panel: GoldPanel
var _sub_overlay: Control
var _sub_body: VBoxContainer
var _sub_title: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build()


func open() -> void:
	# 弹层建立时父节点可能还没完成布局，打开时按父容器实际尺寸再对齐一次
	size = get_parent_area_size()
	visible = true
	_close_sub()
	move_to_front()


func close() -> void:
	visible = false


## —— 构建 ——


func _build() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.72)
	add_child(dim)
	# 吞掉遮罩上的点击，避免误触底层牌桌
	var blocker := Button.new()
	blocker.flat = true
	blocker.set_anchors_preset(Control.PRESET_FULL_RECT)
	blocker.pressed.connect(close)
	PokerStyle.apply_button(blocker, "plain")
	add_child(blocker)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_panel = GoldPanel.new()
	_panel.radius = PokerStyle.RADIUS_PANEL
	_panel.padding = 36
	_panel.custom_minimum_size = Vector2(PANEL_W, 0)
	center.add_child(_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 22)
	_panel.add_child(box)

	box.add_child(_build_header())
	box.add_child(_menu_row("play", tr("menu_resume"), PokerStyle.TEAL, close, false, true))
	box.add_child(_menu_row("history", tr("menu_history"), PokerStyle.GOLD_BRIGHT, _open_history))
	box.add_child(_menu_row("settings", tr("menu_settings"), PokerStyle.GOLD_BRIGHT, _open_settings))
	box.add_child(_menu_row("plus", tr("menu_topup"), PokerStyle.GOLD_BRIGHT, _on_topup))
	box.add_child(_menu_row("close", tr("menu_leave"), PokerStyle.CORAL, _on_leave, true))
	box.add_child(PokerStyle.ornament(PANEL_W - 72))
	box.add_child(_build_switch_row())

	_build_sub_overlay()


func _build_header() -> Control:
	var header := Control.new()
	header.custom_minimum_size = Vector2(0, 128)

	var title := PokerStyle.title_label(tr("menu_title"), UIScale.TITLE)
	title.set_anchors_preset(Control.PRESET_FULL_RECT)
	header.add_child(title)

	var close_btn := Button.new()
	PokerStyle.apply_icon_button(close_btn, 84, "ghost")
	close_btn.position = Vector2(PANEL_W - 72 - 84, 6)
	var close_icon := PokerSkin.icon_rect("close", 40)
	close_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	close_btn.add_child(close_icon)
	close_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("button")
		close())
	header.add_child(close_btn)
	return header


func _on_topup() -> void:
	close()
	topup_requested.emit()


func _on_leave() -> void:
	close()
	leave_requested.emit()


## 一行菜单项：圆形图标 + 文案 + 右侧箭头
func _menu_row(icon: String, text: String, color: Color, on_press: Callable,
		danger: bool = false, active_icon: bool = false) -> Control:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 132)
	PokerStyle.apply_button(btn, "danger" if danger else "ghost")
	btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("button")
		on_press.call())

	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 24
	row.offset_right = -24
	row.add_theme_constant_override("separation", 24)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(row)

	var badge := PokerSkin.icon_rect(icon, 56, active_icon)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(badge)

	var label := PokerStyle.body_label(text, UIScale.HEAD, color)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(label)

	var chevron := PokerStyle.body_label("›", UIScale.HEAD, color)
	chevron.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(chevron)
	return btn


## 底部：音效 / 振动 两个开关
func _build_switch_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	row.alignment = BoxContainer.ALIGNMENT_CENTER

	row.add_child(_switch("sound_on", tr("menu_sfx"),
		float(SettingsManager.get_value("sfx_volume")) > 0.0,
		func(on: bool) -> void: SettingsManager.set_value("sfx_volume", 1.0 if on else 0.0)))

	var sep := Panel.new()
	sep.custom_minimum_size = Vector2(2, 60)
	sep.add_theme_stylebox_override("panel", PokerStyle.divider())
	row.add_child(sep)

	row.add_child(_switch("music", tr("menu_vibration"),
		bool(SettingsManager.get_value("haptics_enabled")),
		func(on: bool) -> void: SettingsManager.set_value("haptics_enabled", on)))
	return row


func _switch(icon: String, text: String, value: bool, on_toggle: Callable) -> Control:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.alignment = BoxContainer.ALIGNMENT_CENTER

	box.add_child(PokerSkin.icon_rect(icon, 44))
	box.add_child(PokerStyle.body_label(text, UIScale.LABEL, PokerStyle.IVORY))

	box.add_child(PokerStyle.toggle_button(value, func(pressed: bool) -> void:
		on_toggle.call(pressed)
		AudioManager.play_sfx("button"), 150))
	return box


## —— 二级面板（牌局历史 / 设置）：叠在菜单之上，同样不触碰牌局状态 ——


func _build_sub_overlay() -> void:
	_sub_overlay = Control.new()
	_sub_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sub_overlay.visible = false
	add_child(_sub_overlay)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.6)
	_sub_overlay.add_child(dim)
	var blocker := Button.new()
	blocker.flat = true
	blocker.set_anchors_preset(Control.PRESET_FULL_RECT)
	PokerStyle.apply_button(blocker, "plain")
	blocker.pressed.connect(_close_sub)
	_sub_overlay.add_child(blocker)

	var panel := GoldPanel.new()
	panel.radius = PokerStyle.RADIUS_PANEL
	panel.padding = 32
	panel.position = Vector2((1080.0 - 940.0) / 2.0, 480.0)
	panel.size = Vector2(940, 1240)
	_sub_overlay.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	panel.add_child(box)

	_sub_title = PokerStyle.title_label("", UIScale.TITLE)
	box.add_child(_sub_title)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)

	_sub_body = VBoxContainer.new()
	_sub_body.custom_minimum_size = Vector2(870, 0)
	_sub_body.add_theme_constant_override("separation", 14)
	scroll.add_child(_sub_body)
	PokerStyle.enable_touch_scroll(scroll)

	var back := GoldButton.make(tr("common_close"), "ghost", UIScale.BODY)
	back.custom_minimum_size = Vector2(0, 92)
	back.pressed.connect(func() -> void:
		AudioManager.play_sfx("button")
		_close_sub())
	box.add_child(back)


func _close_sub() -> void:
	if _sub_overlay != null:
		_sub_overlay.visible = false


func _open_sub(title: String) -> void:
	_sub_title.text = title
	for child in _sub_body.get_children():
		child.queue_free()
	_sub_overlay.visible = true
	_sub_overlay.move_to_front()


func _open_history() -> void:
	_open_sub(tr("menu_history"))
	var records := PlayerData.read_history()
	records.reverse()
	if records.is_empty():
		_sub_body.add_child(
			PokerStyle.body_label(tr("history_empty"), UIScale.BODY, PokerStyle.IVORY_DIM))
		return
	for i in mini(records.size(), 20):
		_sub_body.add_child(_history_row(records[i]))


func _history_row(record: Dictionary) -> Control:
	var panel := GoldPanel.new()
	panel.padding = 18
	panel.radius = 16
	panel.custom_minimum_size = Vector2(0, 148)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	panel.add_child(row)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 4)
	row.add_child(info)

	var holes: Array = record.get("hero_hole", [])
	var parts: Array[String] = []
	for code in holes:
		parts.append(Card.from_code(String(code)).display())
	info.add_child(PokerStyle.body_label(
		" ".join(parts), UIScale.HEAD, PokerStyle.GOLD_BRIGHT, PokerType.numeric()))

	var rank_key := String(record.get("best_rank_key", ""))
	if rank_key != "":
		info.add_child(PokerStyle.body_label(tr(rank_key), UIScale.CAPTION, PokerStyle.IVORY_DIM))

	var net := int(record.get("net", 0))
	var net_text := GameData.format_chips(net)
	if net > 0:
		net_text = "+" + net_text
	var net_label := PokerStyle.body_label(
		net_text, UIScale.HEAD, PokerStyle.TEAL if net >= 0 else PokerStyle.CORAL,
		PokerType.numeric())
	net_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	net_label.custom_minimum_size = Vector2(290, 0)
	row.add_child(net_label)
	return panel


func _open_settings() -> void:
	_open_sub(tr("menu_settings"))
	_sub_body.add_child(_switch_line(tr("settings_four_color"),
		bool(SettingsManager.get_value("four_color_deck")),
		func(on: bool) -> void: SettingsManager.set_value("four_color_deck", on)))
	_sub_body.add_child(_switch_line(tr("settings_hand_hint"),
		bool(SettingsManager.get_value("show_hand_hint")),
		func(on: bool) -> void: SettingsManager.set_value("show_hand_hint", on)))
	_sub_body.add_child(_switch_line(tr("settings_keep_screen"),
		bool(SettingsManager.get_value("keep_screen_on")),
		func(on: bool) -> void: SettingsManager.set_value("keep_screen_on", on)))
	_sub_body.add_child(_anim_speed_line())


func _switch_line(text: String, value: bool, on_toggle: Callable) -> Control:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, 108)
	row.add_theme_constant_override("separation", 16)
	var label := PokerStyle.body_label(text, UIScale.BODY, PokerStyle.IVORY)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	row.add_child(PokerStyle.toggle_button(value, on_toggle))
	return row


func _anim_speed_line() -> Control:
	const ORDER := ["normal", "fast", "instant"]
	const KEYS := ["settings_anim_normal", "settings_anim_fast", "settings_anim_instant"]
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, 108)
	row.add_theme_constant_override("separation", 16)
	var label := PokerStyle.body_label(tr("settings_anim_speed"), UIScale.BODY, PokerStyle.IVORY)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var btn := GoldButton.new()
	btn.variant = "ghost"
	btn.font_size = UIScale.LABEL
	btn.custom_minimum_size = Vector2(230, 88)
	# lambda 捕获局部变量是按值的，索引放进字典里才能跨次点击累加
	var state := {"i": maxi(ORDER.find(String(SettingsManager.get_value("anim_speed"))), 0)}
	btn.text = tr(KEYS[int(state["i"])])
	btn.pressed.connect(func() -> void:
		state["i"] = (int(state["i"]) + 1) % ORDER.size()
		SettingsManager.set_value("anim_speed", ORDER[int(state["i"])])
		btn.text = tr(KEYS[int(state["i"])])
		AudioManager.play_sfx("button"))
	row.add_child(btn)
	return row
