class_name SettingsScene
extends Control
## 设置页（PRD 7.7）：音量分轨、触觉、左右手、四色牌、屏幕常亮、语言、动画速度、
## 行动倒计时、大字号、重看引导、隐私政策/免责声明/发牌公平性、版本号。
## 所有控件初值来自 SettingsManager.get_value；改值即经 SettingsManager.set_value 落盘。
##
## 版式：四个 GoldPanel 分组（音频 / 玩法 / 显示 / 关于）。
## 改造前是十六行裸标签直接贴在纯色底上，没有任何层次。

const ROW_MIN_HEIGHT := 116.0
## 九宫格按钮贴图原高 112；低于这个值上下各 40px 的边距会把渐变挤扁
const CONTROL_MIN_HEIGHT := 112.0
const GROUP_ICON_BOX := 48.0

## [tr_key, anim_speed 取值]（R-7.4.3）
const ANIM_SPEED_OPTIONS := [
	["settings_anim_normal", "normal"],
	["settings_anim_fast", "fast"],
	["settings_anim_instant", "instant"],
]
## 行动倒计时候选秒数，0 = 关闭（R-3.9.3）
const TIMEOUT_OPTIONS := [15, 30, 60, 0]

const LANGUAGE_CODES := ["zh_CN", "en"]
## 语言选择器条目按惯例以本族语自称展示，不随界面语言翻译
const LANGUAGE_LABELS := ["中文", "English"]

var _dialog_overlay: Control


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var shell := PageShell.make(tr("settings_title"), "settings")
	add_child(shell)
	shell.body.add_theme_constant_override("separation", 26)

	var audio := _add_group(shell.body, "settings_group_audio", "music")
	_add_slider_row(audio, "settings_bgm", "bgm_volume")
	_add_slider_row(audio, "settings_sfx", "sfx_volume")
	_add_toggle_row(audio, "settings_haptics", "haptics_enabled")

	var gameplay := _add_group(shell.body, "settings_group_gameplay", "cards")
	_add_anim_speed_row(gameplay)
	_add_timeout_row(gameplay)
	_add_toggle_row(gameplay, "settings_left_handed", "left_handed")
	_add_toggle_row(gameplay, "settings_hand_hint", "show_hand_hint")
	_add_toggle_row(gameplay, "settings_winner_highlight", "show_winner_highlight")
	_add_button_row(gameplay, "settings_replay_ftue", _on_replay_ftue_pressed)

	var display := _add_group(shell.body, "settings_group_display", "settings")
	_add_language_row(display)
	_add_toggle_row(display, "settings_four_color", "four_color_deck")
	_add_text_scale_row(display)
	_add_toggle_row(display, "settings_keep_screen", "keep_screen_on")

	var about := _add_group(shell.body, "settings_group_about", "info")
	_add_button_row(about, "settings_privacy",
		func() -> void: _show_dialog("settings_privacy", "settings_privacy_text"))
	_add_button_row(about, "settings_disclaimer",
		func() -> void: _show_dialog("settings_disclaimer", "disclaimer_full"))
	_add_button_row(about, "fairness_title",
		func() -> void: _show_dialog("fairness_title", "fairness_text"))
	_add_version_label(about)


## —— 分组外壳 ——


func _add_group(parent: VBoxContainer, title_key: String, icon: String) -> VBoxContainer:
	var panel := GoldPanel.new()
	panel.padding = 26
	parent.add_child(panel)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	panel.add_child(content)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	head.add_child(PokerSkin.icon_rect(icon, GROUP_ICON_BOX))
	head.add_child(PokerStyle.body_label(
		tr(title_key), UIScale.HEAD, PokerStyle.GOLD_BRIGHT))
	content.add_child(head)
	content.add_child(PokerStyle.ornament(PageShell.CONTENT_W - 240))

	return content


func _row_label(text: String) -> Label:
	var label := PokerStyle.body_label(text, UIScale.BODY, PokerStyle.IVORY)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


## 标签与控件同一行（开关这类窄控件）
func _inline_row(parent: VBoxContainer, label_key: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, ROW_MIN_HEIGHT)
	row.add_theme_constant_override("separation", 16)
	parent.add_child(row)
	row.add_child(_row_label(tr(label_key)))
	return row


## 标签在上、控件占满下一行（滑条与分段选择器）
func _stacked_row(parent: VBoxContainer, label_key: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	parent.add_child(box)
	box.add_child(_row_label(tr(label_key)))
	return box


## —— 各类行 ——


func _add_slider_row(parent: VBoxContainer, label_key: String, setting_key: String) -> void:
	var box := _stacked_row(parent, label_key)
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


func _add_toggle_row(parent: VBoxContainer, label_key: String, setting_key: String) -> void:
	var row := _inline_row(parent, label_key)
	row.add_child(PokerStyle.toggle_button(
		bool(SettingsManager.get_value(setting_key)),
		func(pressed: bool) -> void: SettingsManager.set_value(setting_key, pressed)))


func _add_text_scale_row(parent: VBoxContainer) -> void:
	var row := _inline_row(parent, "settings_text_scale")
	row.add_child(PokerStyle.toggle_button(
		float(SettingsManager.get_value("text_scale")) > 1.0,
		func(pressed: bool) -> void:
			SettingsManager.set_value("text_scale", 1.15 if pressed else 1.0)
			# 字号是在场景构建时读取的，改完立即重建本页才能所见即所得
			get_tree().reload_current_scene()))


func _add_language_row(parent: VBoxContainer) -> void:
	var box := _stacked_row(parent, "settings_language")
	var current := LANGUAGE_CODES.find(String(SettingsManager.get_value("language")))
	box.add_child(SegmentedControl.make(
		LANGUAGE_LABELS, maxi(0, current),
		func(index: int) -> void:
			SettingsManager.set_value("language", LANGUAGE_CODES[index])
			get_tree().reload_current_scene()))


func _add_anim_speed_row(parent: VBoxContainer) -> void:
	var box := _stacked_row(parent, "settings_anim_speed")
	var labels: Array = []
	var values: Array[String] = []
	for pair: Array in ANIM_SPEED_OPTIONS:
		labels.append(tr(String(pair[0])))
		values.append(String(pair[1]))
	var current := values.find(String(SettingsManager.get_value("anim_speed")))
	box.add_child(SegmentedControl.make(
		labels, maxi(0, current),
		func(index: int) -> void:
			SettingsManager.set_value("anim_speed", values[index])))


func _add_timeout_row(parent: VBoxContainer) -> void:
	var box := _stacked_row(parent, "settings_timeout")
	var labels: Array = []
	for seconds: int in TIMEOUT_OPTIONS:
		labels.append(tr("settings_timeout_off") if seconds == 0 else str(seconds))
	var current := TIMEOUT_OPTIONS.find(int(SettingsManager.get_value("action_timeout")))
	box.add_child(SegmentedControl.make(
		labels, maxi(0, current),
		func(index: int) -> void:
			SettingsManager.set_value("action_timeout", TIMEOUT_OPTIONS[index])))


func _add_button_row(parent: VBoxContainer, label_key: String, on_pressed: Callable) -> void:
	var button := GoldButton.make(tr(label_key), "ghost", UIScale.LABEL)
	button.custom_minimum_size = Vector2(0, CONTROL_MIN_HEIGHT)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.pressed.connect(on_pressed)
	parent.add_child(button)


func _add_version_label(parent: VBoxContainer) -> void:
	var version := String(ProjectSettings.get_setting("application/config/version", ""))
	var label := PokerStyle.body_label(
		"%s %s" % [tr("settings_version"), version], UIScale.CAPTION, PokerStyle.IVORY_DIM)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.custom_minimum_size = Vector2(0, 60)
	parent.add_child(label)


func _on_replay_ftue_pressed() -> void:
	SettingsManager.set_value("ftue_seen", false)
	Toast.show_text(tr("common_ok"))


## —— 长文弹层（隐私政策 / 免责声明 / 发牌公平性）——
## 原本用 AcceptDialog：它是独立 Window，不吃 1080 设计坐标的拉伸，
## 固定 960×1000 在大字号下还会把免责声明裁掉。改走项目自己的模态外壳。


func _show_dialog(title_key: String, text_key: String) -> void:
	if _dialog_overlay != null:
		_dialog_overlay.queue_free()

	var parts := PokerStyle.modal(self, Vector2(940, 1400), true)
	_dialog_overlay = parts[0]
	var panel: PanelContainer = parts[1]

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	panel.add_child(box)

	box.add_child(PokerStyle.title_label(tr(title_key), UIScale.TITLE))
	box.add_child(PokerStyle.ornament(820))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)

	var text := PokerStyle.body_label(tr(text_key), UIScale.BODY, PokerStyle.IVORY)
	text.custom_minimum_size = Vector2(820, 0)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scroll.add_child(text)
	PokerStyle.enable_touch_scroll(scroll)

	var close := GoldButton.make(tr("common_close"), "gold", UIScale.HEAD)
	close.custom_minimum_size = Vector2(0, 112)
	close.pressed.connect(func() -> void:
		AudioManager.play_sfx("button")
		_dialog_overlay.queue_free()
		_dialog_overlay = null)
	box.add_child(close)
