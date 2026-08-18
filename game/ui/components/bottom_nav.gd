class_name BottomNav
extends Control
## 底部导航栏（一级页共用）。mockup 语言：4 个一级入口 + 「更多」抽屉——
## 7 项塞进 390px 设计宽每格只剩 50px，是 codex 审查点名的拥挤源。
## 成就/排行/历史/设置收进「更多」底部抽屉；当前页在抽屉内时「更多」高亮。
## 只做路由跳转，不持有任何业务状态。

## 76px 设计高（Spec §3 / mockup 导航条）
const NAV_HEIGHT := 210.0

## 一级入口：[场景名, 文案 key, PokerSkin 图标名]
const ITEMS := [
	["lobby", "lobby_title", "home"],
	["shop", "lobby_shop", "shop"],
	["profile", "lobby_profile", "profile"],
]
## 「更多」抽屉里的入口
const MORE_ITEMS := [
	["achievements", "lobby_achievements", "trophy"],
	["leaderboard", "lobby_leaderboard", "tables"],
	["history", "lobby_history", "history"],
	["settings", "lobby_settings", "settings"],
]

var current: String = "lobby"

var _sheet: Control


func setup(current_scene: String) -> void:
	current = current_scene
	custom_minimum_size = Vector2(PageShell.CONTENT_W, NAV_HEIGHT)
	_build()


func _build() -> void:
	for child in get_children():
		child.queue_free()

	# mockup 导航条：nav_bar 深底 + 白 7% 发丝边，无金框
	var panel := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(Palette.NAV_BAR, 0.97)
	box.border_color = Palette.hairline(0.07)
	box.set_border_width_all(Palette.HAIRLINE_W)
	box.set_corner_radius_all(Palette.RADIUS_ROW)
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	box.anti_aliasing = true
	panel.add_theme_stylebox_override("panel", box)
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	panel.add_child(row)

	for entry in ITEMS:
		var scene_name := String(entry[0])
		row.add_child(_build_item(
			tr(String(entry[1])), String(entry[2]),
			scene_name == current, _on_pressed.bind(scene_name)))
	row.add_child(_build_item(
		tr("nav_more"), "menu", _in_more(current), _on_more_pressed))


func _in_more(scene_name: String) -> bool:
	for entry in MORE_ITEMS:
		if String(entry[0]) == scene_name:
			return true
	return false


func _build_item(text: String, icon: String, active: bool, on_tap: Callable) -> Control:
	var btn := Button.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 168)
	btn.clip_text = true
	# mockup 导航：不画按钮底，只靠图标/文字变金表达激活态
	PokerStyle.apply_button(btn, "plain")
	btn.tooltip_text = text
	btn.pressed.connect(on_tap)

	# 按钮内部自绘图标 + 文案（Button 本身只当热区与背景）
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(box)

	var icon_rect := PokerSkin.icon_rect(icon, 52, active)
	icon_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(icon_rect)

	var text_label := Label.new()
	text_label.text = text
	text_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.MICRO))
	text_label.add_theme_color_override(
		"font_color", Palette.GOLD if active else Palette.TEXT_OFF)
	text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(text_label)

	return btn


func _on_pressed(scene_name: String) -> void:
	AudioManager.play_sfx("button")
	if scene_name == current:
		return
	SceneRouter.goto(scene_name)


## —— 「更多」底部抽屉 ——


func _on_more_pressed() -> void:
	AudioManager.play_sfx("button")
	if is_instance_valid(_sheet):
		_sheet.queue_free()
		_sheet = null
		return
	_sheet = _build_sheet()
	get_tree().root.add_child(_sheet)


func _build_sheet() -> Control:
	var overlay := Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.6)
	overlay.add_child(dim)

	var blocker := Button.new()
	blocker.flat = true
	blocker.set_anchors_preset(Control.PRESET_FULL_RECT)
	PokerStyle.apply_button(blocker, "plain")
	blocker.pressed.connect(overlay.queue_free)
	overlay.add_child(blocker)

	# 底部抽屉：上圆角面板贴底，行是无边框内嵌面（去线框语言）
	var sheet := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Palette.PANEL
	box.border_color = Palette.hairline(0.08)
	box.set_border_width_all(Palette.HAIRLINE_W)
	box.corner_radius_top_left = Palette.RADIUS_FEATURE
	box.corner_radius_top_right = Palette.RADIUS_FEATURE
	box.content_margin_left = 40
	box.content_margin_right = 40
	box.content_margin_top = 30
	box.content_margin_bottom = 40 + PokerStyle.safe_bottom()
	box.anti_aliasing = true
	sheet.add_theme_stylebox_override("panel", box)
	sheet.anchor_left = 0.0
	sheet.anchor_right = 1.0
	sheet.anchor_top = 1.0
	sheet.anchor_bottom = 1.0
	sheet.grow_vertical = Control.GROW_DIRECTION_BEGIN
	overlay.add_child(sheet)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	sheet.add_child(col)

	for entry in MORE_ITEMS:
		var scene_name := String(entry[0])
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 132)
		PokerStyle.apply_button(btn, "ghost")
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			var sb: StyleBoxFlat = btn.get_theme_stylebox(state)
			sb.set_border_width_all(0)  # 抽屉行只点染不描边
		var row := HBoxContainer.new()
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.add_theme_constant_override("separation", 20)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(row)
		var active := scene_name == current
		row.add_child(PokerSkin.icon_rect(String(entry[2]), 48, active))
		var lbl := PokerStyle.body_label(
			tr(String(entry[1])), UIScale.HEAD,
			Palette.GOLD if active else Palette.TEXT)
		row.add_child(lbl)
		btn.pressed.connect(func() -> void:
			AudioManager.play_sfx("button")
			overlay.queue_free()
			if scene_name != current:
				SceneRouter.goto(scene_name))
		col.add_child(btn)

	return overlay
