extends Control
## 离桌结算页（PRD 7.1）：读 SceneRouter.params 里的 {net, hands, duration, best_category}，
## 居中大卡片展示本次盈亏 / 手数 / 时长 / 最佳牌型 / 余额现值，按钮回大厅。

const BG_COLOR := Color(0.07, 0.08, 0.10)
const PANEL_COLOR := Color(0.13, 0.14, 0.18)
const TEXT_COLOR := Color(0.92, 0.92, 0.95)
const MUTED_COLOR := Color(0.62, 0.63, 0.68)
const ACCENT_COLOR := Color(0.95, 0.75, 0.2)
const POSITIVE_COLOR := Color(0.42, 0.85, 0.48)
const NEGATIVE_COLOR := Color(0.95, 0.4, 0.4)

const CARD_WIDTH := 920.0
const MIN_TOUCH := 88.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var background := ColorRect.new()
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.color = BG_COLOR
	add_child(background)

	var params: Dictionary = SceneRouter.params
	var net := int(params.get("net", 0))
	var hands := int(params.get("hands", 0))
	var duration := int(params.get("duration", 0))
	var best_category := int(params.get("best_category", 0))

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	center.add_child(_build_card(net, hands, duration, best_category))

	AudioManager.play_sfx("win_big" if net > 0 else "win_small")


func _build_card(net: int, hands: int, duration: int, best_category: int) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(CARD_WIDTH, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_COLOR
	style.set_corner_radius_all(24)
	style.set_border_width_all(2)
	style.border_color = ACCENT_COLOR
	style.content_margin_left = 44
	style.content_margin_right = 44
	style.content_margin_top = 44
	style.content_margin_bottom = 44
	panel.add_theme_stylebox_override("panel", style)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 22)
	panel.add_child(content)

	var title := Label.new()
	title.text = tr("session_title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	PokerType.apply(title, PokerType.title())
	title.add_theme_font_size_override("font_size", UIScale.s(UIScale.TITLE))
	title.add_theme_color_override("font_color", TEXT_COLOR)
	content.add_child(title)

	content.add_child(_build_net_block(net))
	content.add_child(_build_stat_row("session_hands", str(hands)))
	content.add_child(_build_stat_row("session_duration", _format_duration(duration)))
	# PRD 7.1 清单：获得 XP 与连胜
	var params := SceneRouter.params
	content.add_child(_build_stat_row("session_xp", "+%d" % int(params.get("xp_gained", 0))))
	content.add_child(_build_stat_row("session_streak", str(int(params.get("win_streak", 0)))))
	if best_category > 0:
		content.add_child(_build_stat_row(
			"session_best_hand", tr(HandRank.NAME_KEYS[best_category])))
	content.add_child(_build_stat_row("lobby_balance", GameData.format_chips(PlayerData.balance)))

	var button := Button.new()
	button.text = tr("session_back_lobby")
	button.custom_minimum_size = Vector2(0, MIN_TOUCH + 12)
	button.add_theme_font_size_override("font_size", UIScale.s(UIScale.HEAD))
	button.pressed.connect(_on_back_pressed)
	content.add_child(button)

	return panel


func _build_net_block(net: int) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)

	var label := Label.new()
	label.text = tr("session_net")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", UIScale.s(UIScale.LABEL))
	label.add_theme_color_override("font_color", MUTED_COLOR)
	box.add_child(label)

	var value := Label.new()
	value.text = _signed_chips_exact(net)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	PokerType.apply(value, PokerType.numeric())
	value.add_theme_font_size_override("font_size", UIScale.s(UIScale.HERO))
	value.add_theme_color_override(
		"font_color", POSITIVE_COLOR if net >= 0 else NEGATIVE_COLOR)
	box.add_child(value)

	return box


func _build_stat_row(label_key: String, value_text: String) -> Control:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, 76)

	var label := Label.new()
	label.text = tr(label_key)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", UIScale.s(UIScale.BODY))
	label.add_theme_color_override("font_color", MUTED_COLOR)
	row.add_child(label)

	var value := Label.new()
	value.text = value_text
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	PokerType.apply(value, PokerType.numeric())
	value.add_theme_font_size_override("font_size", UIScale.s(UIScale.BODY))
	value.add_theme_color_override("font_color", TEXT_COLOR)
	row.add_child(value)

	return row


func _signed_chips_exact(amount: int) -> String:
	var text := GameData.format_chips_exact(amount)
	return ("+" + text) if amount >= 0 else text


func _format_duration(seconds: int) -> String:
	var s := maxi(0, seconds)
	return "%02d:%02d" % [s / 60, s % 60]


func _on_back_pressed() -> void:
	AudioManager.play_sfx("button")
	SceneRouter.goto("lobby")
