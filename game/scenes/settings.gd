class_name SettingsScene
extends Control
## 设置页（PRD 7.7）：音量分轨、触觉、左右手、四色牌、屏幕常亮、语言、动画速度、
## 行动倒计时、大字号、重看引导、隐私政策/免责声明/发牌公平性、版本号。
## 所有控件初值来自 SettingsManager.get_value；改值即经 SettingsManager.set_value 落盘。

const ROW_MIN_HEIGHT := 96.0
const CONTROL_MIN_HEIGHT := 88.0
const LABEL_FONT_SIZE := 30
const CONTROL_FONT_SIZE := 28

## [tr_key, anim_speed 取值]（R-7.4.3）
const ANIM_SPEED_OPTIONS := [
	["settings_anim_normal", "normal"],
	["settings_anim_fast", "fast"],
	["settings_anim_instant", "instant"],
]
## 行动倒计时候选秒数，0 = 关闭（R-3.9.3）
const TIMEOUT_OPTIONS := [15, 30, 60, 0]

var _content: VBoxContainer
var _toast_label: Label
var _info_dialog: AcceptDialog


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_build_top_bar()
	_build_content()
	_build_overlays()


func _build_background() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.08, 0.1, 0.09)
	add_child(bg)


func _safe_top() -> float:
	# 刘海/圆角安全区下移顶栏（R-15.3）
	var safe := DisplayServer.get_display_safe_area()
	var win_size := DisplayServer.window_get_size()
	if win_size.y <= 0:
		return 0.0
	return float(safe.position.y) * (2340.0 / float(win_size.y))


func _build_top_bar() -> void:
	var top := _safe_top()
	var bar := HBoxContainer.new()
	bar.position = Vector2(20, 16 + top)
	bar.size = Vector2(1040, 80)
	add_child(bar)
	var back := Button.new()
	back.text = "‹ %s" % tr("common_back")
	back.custom_minimum_size = Vector2(190, CONTROL_MIN_HEIGHT)
	back.add_theme_font_size_override("font_size", UIScale.s(30))
	back.pressed.connect(func() -> void: SceneRouter.goto("lobby"))
	bar.add_child(back)
	var title := Label.new()
	title.text = tr("settings_title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", UIScale.s(34))
	bar.add_child(title)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(190, CONTROL_MIN_HEIGHT)
	bar.add_child(spacer)


func _build_content() -> void:
	var top := _safe_top()
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(0, 112 + top)
	scroll.size = Vector2(1080, 2340 - 112 - top - 24)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	var margin := MarginContainer.new()
	margin.custom_minimum_size = Vector2(1080, 0)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 40)
	scroll.add_child(margin)

	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 30)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(_content)

	_add_slider_row("settings_bgm", "bgm_volume")
	_add_slider_row("settings_sfx", "sfx_volume")
	_add_toggle_row("settings_haptics", "haptics_enabled")
	_add_toggle_row("settings_left_handed", "left_handed")
	_add_toggle_row("settings_four_color", "four_color_deck")
	_add_toggle_row("settings_keep_screen", "keep_screen_on")
	_add_language_row()
	_add_anim_speed_row()
	_add_timeout_row()
	_add_text_scale_row()
	_add_toggle_row("settings_hand_hint", "show_hand_hint")
	_add_toggle_row("settings_winner_highlight", "show_winner_highlight")
	_add_button_row("settings_replay_ftue", _on_replay_ftue_pressed)
	_add_button_row(
		"settings_privacy",
		func() -> void: _show_dialog("settings_privacy", "settings_privacy_text"))
	_add_button_row(
		"settings_disclaimer",
		func() -> void: _show_dialog("settings_disclaimer", "disclaimer_full"))
	_add_button_row(
		"fairness_title",
		func() -> void: _show_dialog("fairness_title", "fairness_text"))
	_add_version_label()


func _row_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", LABEL_FONT_SIZE)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _add_slider_row(label_key: String, setting_key: String) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_content.add_child(box)
	box.add_child(_row_label(tr(label_key)))
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.value = float(SettingsManager.get_value(setting_key))
	slider.custom_minimum_size = Vector2(0, CONTROL_MIN_HEIGHT)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(
		func(v: float) -> void: SettingsManager.set_value(setting_key, v))
	box.add_child(slider)


func _add_toggle_row(label_key: String, setting_key: String) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, ROW_MIN_HEIGHT)
	_content.add_child(row)
	row.add_child(_row_label(tr(label_key)))
	var check := CheckButton.new()
	check.button_pressed = bool(SettingsManager.get_value(setting_key))
	check.custom_minimum_size = Vector2(140, CONTROL_MIN_HEIGHT)
	check.toggled.connect(
		func(pressed: bool) -> void: SettingsManager.set_value(setting_key, pressed))
	row.add_child(check)


func _add_text_scale_row() -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, ROW_MIN_HEIGHT)
	_content.add_child(row)
	row.add_child(_row_label(tr("settings_text_scale")))
	var check := CheckButton.new()
	check.button_pressed = float(SettingsManager.get_value("text_scale")) > 1.0
	check.custom_minimum_size = Vector2(140, CONTROL_MIN_HEIGHT)
	check.toggled.connect(func(pressed: bool) -> void:
		SettingsManager.set_value("text_scale", 1.15 if pressed else 1.0))
	row.add_child(check)


func _add_language_row() -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, ROW_MIN_HEIGHT)
	_content.add_child(row)
	row.add_child(_row_label(tr("settings_language")))
	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(280, CONTROL_MIN_HEIGHT)
	option.add_theme_font_size_override("font_size", CONTROL_FONT_SIZE)
	# 语言选择器条目按惯例以本族语自称展示（中文/English），不随界面语言翻译
	option.add_item("中文", 0)
	option.add_item("English", 1)
	var codes := ["zh_CN", "en"]
	var current := String(SettingsManager.get_value("language"))
	option.selected = maxi(0, codes.find(current))
	option.item_selected.connect(func(index: int) -> void:
		SettingsManager.set_value("language", codes[index])
		get_tree().reload_current_scene())
	row.add_child(option)


func _add_anim_speed_row() -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, ROW_MIN_HEIGHT)
	_content.add_child(row)
	row.add_child(_row_label(tr("settings_anim_speed")))
	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(280, CONTROL_MIN_HEIGHT)
	option.add_theme_font_size_override("font_size", CONTROL_FONT_SIZE)
	var values: Array[String] = []
	for pair: Array in ANIM_SPEED_OPTIONS:
		option.add_item(tr(String(pair[0])))
		values.append(String(pair[1]))
	var current := String(SettingsManager.get_value("anim_speed"))
	option.selected = maxi(0, values.find(current))
	option.item_selected.connect(func(index: int) -> void:
		SettingsManager.set_value("anim_speed", values[index]))
	row.add_child(option)


func _add_timeout_row() -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, ROW_MIN_HEIGHT)
	_content.add_child(row)
	row.add_child(_row_label(tr("settings_timeout")))
	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(280, CONTROL_MIN_HEIGHT)
	option.add_theme_font_size_override("font_size", CONTROL_FONT_SIZE)
	for seconds: int in TIMEOUT_OPTIONS:
		option.add_item(tr("settings_timeout_off") if seconds == 0 else str(seconds))
	var current := int(SettingsManager.get_value("action_timeout"))
	option.selected = maxi(0, TIMEOUT_OPTIONS.find(current))
	option.item_selected.connect(func(index: int) -> void:
		SettingsManager.set_value("action_timeout", TIMEOUT_OPTIONS[index]))
	row.add_child(option)


func _add_button_row(label_key: String, on_pressed: Callable) -> void:
	var button := Button.new()
	button.text = tr(label_key)
	button.custom_minimum_size = Vector2(0, CONTROL_MIN_HEIGHT)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", CONTROL_FONT_SIZE)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.pressed.connect(on_pressed)
	_content.add_child(button)


func _add_version_label() -> void:
	var label := Label.new()
	var version := String(ProjectSettings.get_setting("application/config/version", ""))
	label.text = "%s %s" % [tr("settings_version"), version]
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", UIScale.s(26))
	label.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	label.custom_minimum_size = Vector2(0, 60)
	_content.add_child(label)


func _on_replay_ftue_pressed() -> void:
	SettingsManager.set_value("ftue_seen", false)
	_show_toast(tr("common_ok"))


func _build_overlays() -> void:
	_toast_label = Label.new()
	_toast_label.position = Vector2(0, 2340 - 140)
	_toast_label.size = Vector2(1080, 60)
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", UIScale.s(28))
	_toast_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
	add_child(_toast_label)

	_info_dialog = AcceptDialog.new()
	_info_dialog.dialog_autowrap = true
	_info_dialog.size = Vector2i(920, 900)
	add_child(_info_dialog)


func _show_toast(text: String, duration: float = 2.0) -> void:
	_toast_label.text = text
	var tween := create_tween()
	tween.tween_interval(duration)
	tween.tween_callback(func() -> void:
		if _toast_label.text == text:
			_toast_label.text = "")


func _show_dialog(title_key: String, text_key: String) -> void:
	_info_dialog.title = tr(title_key)
	_info_dialog.dialog_text = tr(text_key)
	_info_dialog.ok_button_text = tr("common_close")
	_info_dialog.get_ok_button().add_theme_font_size_override("font_size", CONTROL_FONT_SIZE)
	_info_dialog.get_label().add_theme_font_size_override("font_size", UIScale.s(26))
	_info_dialog.popup_centered()
