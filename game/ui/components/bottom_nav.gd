class_name BottomNav
extends Control
## 底部导航栏（大厅 / 商店等一级页共用）。
## 只做路由跳转，不持有任何业务状态；当前页高亮为青绿激活态。

## 76px 设计高（Spec §3 / mockup 导航条）
const NAV_HEIGHT := 210.0

## [场景名, 文案 key, PokerSkin 图标名]
const ITEMS := [
	["lobby", "lobby_title", "home"],
	["shop", "lobby_shop", "shop"],
	["profile", "lobby_profile", "profile"],
	["achievements", "lobby_achievements", "trophy"],
	["leaderboard", "lobby_leaderboard", "tables"],
	["history", "lobby_history", "history"],
	["settings", "lobby_settings", "settings"],
]

var current: String = "lobby"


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
		row.add_child(_build_item(String(entry[0]), String(entry[1]), String(entry[2])))


func _build_item(scene_name: String, text_key: String, icon: String) -> Control:
	var active := scene_name == current
	var btn := Button.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 168)
	btn.clip_text = true
	# mockup 导航：不画按钮底，只靠图标/文字变金表达激活态
	PokerStyle.apply_button(btn, "plain")
	btn.tooltip_text = tr(text_key)
	btn.pressed.connect(_on_pressed.bind(scene_name))

	# 按钮内部自绘图标 + 文案（Button 本身只当热区与背景）
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(box)

	var icon_rect := PokerSkin.icon_rect(icon, 56, active)
	icon_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(icon_rect)

	var text_label := Label.new()
	text_label.text = tr(text_key)
	text_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# 英文标签更长，超宽时省略号收尾而不是硬裁
	text_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	# 7 格分 1040 宽，每格仅 ~142px：MICRO 是全局字号下限，再大英文就要吃省略号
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
