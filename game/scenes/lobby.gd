extends Control
## 大厅（PRD 7.1）：余额常显、每日奖励、选桌（含锁定态与买入弹窗）、底部导航。
## 纯视图 + 直接读写 PlayerData/GameData（大厅无独立控制器，逻辑很薄）。

const LIST_TOP := 220.0
const NAV_HEIGHT := 214.0
const NAV_BOTTOM_MARGIN := 26.0
const CARD_UNLOCKED_H := 156.0
const CARD_LOCKED_H := 226.0
const DAILY_PANEL_W := 920.0
const DAILY_PANEL_H := 1160.0
const BUYIN_PANEL_W := 940.0
const BUYIN_PANEL_H := 900.0

## 底部导航（key, SceneRouter 场景名）
const NAV_ITEMS := [
	["lobby_shop", "shop"],
	["lobby_profile", "profile"],
	["lobby_achievements", "achievements"],
	["lobby_leaderboard", "leaderboard"],
	["lobby_history", "history"],
	["lobby_settings", "settings"],
]

## 保证「进 app 自动弹一次」只在本进程发生一次（R-6.1.2）
static var _daily_auto_shown_this_process: bool = false

var _safe_top: float = 0.0

var _balance_label: Label
var _daily_button: Button
var _list_vbox: VBoxContainer
var _toast_label: Label

var _daily_overlay: Control
var _daily_rows_box: VBoxContainer
var _daily_claim_button: Button

var _buyin_overlay: Control
var _buyin_title: Label
var _buyin_amount_label: Label
var _buyin_slider: HSlider
var _buyin_topup_check: CheckBox
var _buyin_hint_label: Label
var _buyin_claim_button: Button
var _buyin_sit_button: Button
var _buyin_level: Dictionary = {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_compute_safe_top()
	_build_background()
	_build_top_bar()
	_build_table_list()
	_build_bottom_nav()
	_build_daily_popup()
	_build_buyin_popup()
	_build_toast()

	PlayerData.balance_changed.connect(_on_balance_changed)
	PlayerData.level_up.connect(_on_level_up)
	PlayerData.achievement_unlocked.connect(_on_achievement_unlocked)
	PlayerData.daily_claimed.connect(_on_daily_claimed)

	AudioManager.play_bgm("lobby")
	_refresh_daily_button_highlight()

	if not _daily_auto_shown_this_process:
		_daily_auto_shown_this_process = true
		if bool(PlayerData.daily_status().get("can_claim", false)):
			_open_daily_popup()


func _compute_safe_top() -> void:
	# 刘海/圆角安全区（R-15.3），基准坐标系换算
	var safe := DisplayServer.get_display_safe_area()
	var win_size := DisplayServer.window_get_size()
	if win_size.y > 0:
		_safe_top = float(safe.position.y) * (2340.0 / float(win_size.y))


func _nav_top() -> float:
	return 2340.0 - NAV_HEIGHT - NAV_BOTTOM_MARGIN


## —— 构建：背景/顶栏 ——


func _build_background() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.07, 0.08, 0.1, 1.0)
	add_child(bg)


func _build_top_bar() -> void:
	var title := Label.new()
	title.text = tr("app_name")
	title.position = Vector2(0, 24 + _safe_top)
	title.size = Vector2(1080, 60)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", UIScale.s(42))
	title.add_theme_color_override("font_color", Color(1, 1, 1))
	add_child(title)

	var row := HBoxContainer.new()
	row.position = Vector2(20, 100 + _safe_top)
	row.size = Vector2(1040, 96)
	row.add_theme_constant_override("separation", 16)
	add_child(row)

	_balance_label = Label.new()
	_balance_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_balance_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_balance_label.add_theme_font_size_override("font_size", UIScale.s(32))
	_balance_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	row.add_child(_balance_label)
	_update_balance_label()

	_daily_button = Button.new()
	_daily_button.custom_minimum_size = Vector2(280, 92)
	_daily_button.add_theme_font_size_override("font_size", UIScale.s(27))
	_daily_button.pressed.connect(_on_daily_button_pressed)
	row.add_child(_daily_button)


func _update_balance_label() -> void:
	_balance_label.text = "%s  %s" % [tr("lobby_balance"), GameData.format_chips(PlayerData.balance)]


## —— 构建：选桌列表 ——


func _build_table_list() -> void:
	var top := LIST_TOP + _safe_top
	var bottom := _nav_top() - 20.0
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(20, top)
	scroll.size = Vector2(1040, bottom - top)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	_list_vbox = VBoxContainer.new()
	_list_vbox.custom_minimum_size = Vector2(1040, 0)
	_list_vbox.add_theme_constant_override("separation", 18)
	scroll.add_child(_list_vbox)

	_refresh_table_list()


func _refresh_table_list() -> void:
	for child in _list_vbox.get_children():
		child.queue_free()
	for level_def: Dictionary in GameData.tables():
		_list_vbox.add_child(_build_table_card(level_def))


func _build_table_card(level_def: Dictionary) -> Control:
	var unlocked := PlayerData.is_table_unlocked(level_def)
	var card_h := CARD_UNLOCKED_H if unlocked else CARD_LOCKED_H

	var card := Control.new()
	card.custom_minimum_size = Vector2(1040, card_h)

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.14, 0.18, 0.15, 1.0) if unlocked else Color(0.12, 0.12, 0.13, 1.0)
	style.border_color = Color(0.35, 0.75, 0.5, 1.0) if unlocked else Color(0.3, 0.3, 0.32, 1.0)
	style.set_border_width_all(2)
	style.set_corner_radius_all(14)
	var bg_panel := Panel.new()
	bg_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_panel.add_theme_stylebox_override("panel", style)
	card.add_child(bg_panel)

	var vbox := VBoxContainer.new()
	vbox.position = Vector2(24, 16)
	vbox.size = Vector2(1040 - 48, card_h - 32)
	vbox.add_theme_constant_override("separation", 6)
	card.add_child(vbox)

	var name_label := Label.new()
	name_label.text = tr(String(level_def["name_key"]))
	name_label.add_theme_font_size_override("font_size", UIScale.s(34))
	name_label.add_theme_color_override(
		"font_color", Color(1, 1, 1) if unlocked else Color(0.55, 0.55, 0.58))
	vbox.add_child(name_label)

	var blinds_label := Label.new()
	blinds_label.text = "%s %s / %s %s" % [
		tr("table_sb"), GameData.format_chips(int(level_def["sb"])),
		tr("table_bb"), GameData.format_chips(int(level_def["bb"])),
	]
	blinds_label.add_theme_font_size_override("font_size", UIScale.s(26))
	blinds_label.add_theme_color_override(
		"font_color", Color(0.85, 0.85, 0.85) if unlocked else Color(0.5, 0.5, 0.52))
	vbox.add_child(blinds_label)

	var buyin_label := Label.new()
	buyin_label.text = "%s %s – %s" % [
		tr("lobby_buy_in"), GameData.format_chips(int(level_def["buy_in_min"])),
		GameData.format_chips(int(level_def["buy_in_max"])),
	]
	buyin_label.add_theme_font_size_override("font_size", UIScale.s(24))
	buyin_label.add_theme_color_override(
		"font_color", Color(0.7, 0.85, 0.75) if unlocked else Color(0.48, 0.48, 0.5))
	vbox.add_child(buyin_label)

	if unlocked:
		var overlay := Button.new()
		overlay.flat = true
		overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		overlay.pressed.connect(_on_table_selected.bind(level_def))
		card.add_child(overlay)
	else:
		var hint := Label.new()
		hint.text = tr("lobby_locked_hint").format(
			{"amount": GameData.format_chips(int(level_def["unlock_balance"]))})
		hint.add_theme_font_size_override("font_size", UIScale.s(22))
		hint.add_theme_color_override("font_color", Color(0.95, 0.65, 0.35))
		vbox.add_child(hint)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(0, 22)
		bar.min_value = 0
		bar.max_value = maxi(int(level_def["unlock_balance"]), 1)
		bar.value = clampi(PlayerData.balance, 0, int(level_def["unlock_balance"]))
		bar.show_percentage = false
		vbox.add_child(bar)

	return card


## —— 构建：底部导航 ——


func _build_bottom_nav() -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.position = Vector2(20, _nav_top())
	grid.size = Vector2(1040, NAV_HEIGHT)
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	add_child(grid)
	for entry in NAV_ITEMS:
		var key: String = entry[0]
		var scene_name: String = entry[1]
		var btn := Button.new()
		btn.text = tr(key)
		btn.clip_text = true
		btn.custom_minimum_size = Vector2(336, 100)
		btn.add_theme_font_size_override("font_size", UIScale.s(26))
		btn.pressed.connect(_on_nav_pressed.bind(scene_name))
		grid.add_child(btn)


func _on_nav_pressed(scene_name: String) -> void:
	AudioManager.play_sfx("button")
	SceneRouter.goto(scene_name)


## —— 构建：toast ——


func _build_toast() -> void:
	_toast_label = Label.new()
	_toast_label.position = Vector2(0, LIST_TOP + _safe_top - 10.0)
	_toast_label.size = Vector2(1080, 50)
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", UIScale.s(28))
	_toast_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
	add_child(_toast_label)


func _show_toast(text: String, duration: float = 2.2) -> void:
	_toast_label.text = text
	var tween := create_tween()
	tween.tween_interval(duration)
	tween.tween_callback(func() -> void:
		if _toast_label.text == text:
			_toast_label.text = "")


## —— 弹层通用样式 ——


func _popup_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.13, 0.16, 0.98)
	style.border_color = Color(0.4, 0.42, 0.48, 1.0)
	style.set_border_width_all(2)
	style.set_corner_radius_all(18)
	style.content_margin_left = 28
	style.content_margin_right = 28
	style.content_margin_top = 24
	style.content_margin_bottom = 24
	return style


## —— 每日奖励弹层（R-6.1.2）——


func _build_daily_popup() -> void:
	_daily_overlay = Control.new()
	_daily_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_daily_overlay.visible = false
	add_child(_daily_overlay)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.62)
	_daily_overlay.add_child(dim)
	var dim_btn := Button.new()
	dim_btn.flat = true
	dim_btn.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim_btn.pressed.connect(func() -> void: _daily_overlay.visible = false)
	_daily_overlay.add_child(dim_btn)

	var panel := PanelContainer.new()
	panel.position = Vector2((1080.0 - DAILY_PANEL_W) / 2.0, (2340.0 - DAILY_PANEL_H) / 2.0)
	panel.size = Vector2(DAILY_PANEL_W, DAILY_PANEL_H)
	panel.add_theme_stylebox_override("panel", _popup_style())
	_daily_overlay.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = tr("daily_title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", UIScale.s(36))
	vbox.add_child(title)

	_daily_rows_box = VBoxContainer.new()
	_daily_rows_box.add_theme_constant_override("separation", 8)
	vbox.add_child(_daily_rows_box)

	var streak_hint := Label.new()
	streak_hint.text = tr("daily_streak_hint")
	streak_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	streak_hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	streak_hint.add_theme_font_size_override("font_size", UIScale.s(22))
	streak_hint.add_theme_color_override("font_color", Color(0.75, 0.78, 0.82))
	vbox.add_child(streak_hint)

	_daily_claim_button = Button.new()
	_daily_claim_button.custom_minimum_size = Vector2(0, 96)
	_daily_claim_button.add_theme_font_size_override("font_size", UIScale.s(30))
	_daily_claim_button.pressed.connect(_on_daily_claim_pressed)
	vbox.add_child(_daily_claim_button)

	var close_btn := Button.new()
	close_btn.text = tr("common_close")
	close_btn.custom_minimum_size = Vector2(0, 88)
	close_btn.add_theme_font_size_override("font_size", UIScale.s(28))
	close_btn.pressed.connect(func() -> void: _daily_overlay.visible = false)
	vbox.add_child(close_btn)


func _refresh_daily_popup_rows() -> void:
	for child in _daily_rows_box.get_children():
		child.queue_free()
	var rewards: Array = GameData.economy()["daily_rewards"]
	var status := PlayerData.daily_status()
	var day_index := int(status.get("day_index", 1))
	var can_claim := bool(status.get("can_claim", false))
	for i in rewards.size():
		var day := i + 1
		var is_current := day == day_index and can_claim
		_daily_rows_box.add_child(_build_daily_row(day, int(rewards[i]), is_current))


func _build_daily_row(day: int, amount: int, is_current: bool) -> PanelContainer:
	var row := PanelContainer.new()
	row.custom_minimum_size = Vector2(0, 64)
	var row_style := StyleBoxFlat.new()
	row_style.bg_color = Color(0.3, 0.24, 0.08, 1.0) if is_current else Color(0.18, 0.19, 0.22, 1.0)
	row_style.set_corner_radius_all(10)
	row_style.content_margin_left = 16
	row_style.content_margin_right = 16
	row_style.content_margin_top = 6
	row_style.content_margin_bottom = 6
	row.add_theme_stylebox_override("panel", row_style)

	var hbox := HBoxContainer.new()
	row.add_child(hbox)
	var day_label := Label.new()
	day_label.text = tr("daily_day").format({"day": day})
	day_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	day_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	day_label.add_theme_font_size_override("font_size", UIScale.s(26))
	hbox.add_child(day_label)
	var amount_label := Label.new()
	amount_label.text = GameData.format_chips(amount)
	amount_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	amount_label.add_theme_font_size_override("font_size", UIScale.s(26))
	amount_label.add_theme_color_override(
		"font_color", Color(1.0, 0.95, 0.5) if is_current else Color(1.0, 0.85, 0.4))
	hbox.add_child(amount_label)
	return row


func _refresh_daily_claim_button() -> void:
	var status := PlayerData.daily_status()
	_daily_claim_button.text = tr("daily_claim").format(
		{"amount": GameData.format_chips(int(status.get("next_amount", 0)))})
	_daily_claim_button.disabled = not bool(status.get("can_claim", false))


func _open_daily_popup() -> void:
	_refresh_daily_popup_rows()
	_refresh_daily_claim_button()
	_daily_overlay.visible = true


func _refresh_daily_button_highlight() -> void:
	var can_claim := bool(PlayerData.daily_status().get("can_claim", false))
	_daily_button.text = ("★ " + tr("lobby_daily_reward")) if can_claim else tr("lobby_daily_reward")
	if can_claim:
		_daily_button.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
	else:
		_daily_button.remove_theme_color_override("font_color")


func _on_daily_button_pressed() -> void:
	AudioManager.play_sfx("button")
	_open_daily_popup()


func _on_daily_claim_pressed() -> void:
	AudioManager.play_sfx("button")
	PlayerData.claim_daily()


func _on_daily_claimed(_day_index: int, amount: int) -> void:
	AudioManager.play_sfx("daily")
	_show_toast(tr("daily_claimed_toast").format({"amount": GameData.format_chips(amount)}))
	_daily_overlay.visible = false
	_refresh_daily_button_highlight()


## —— 买入弹窗（R-3.8.2）——


func _build_buyin_popup() -> void:
	_buyin_overlay = Control.new()
	_buyin_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_buyin_overlay.visible = false
	add_child(_buyin_overlay)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.62)
	_buyin_overlay.add_child(dim)
	var dim_btn := Button.new()
	dim_btn.flat = true
	dim_btn.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim_btn.pressed.connect(_close_buyin_popup)
	_buyin_overlay.add_child(dim_btn)

	var panel := PanelContainer.new()
	panel.position = Vector2((1080.0 - BUYIN_PANEL_W) / 2.0, (2340.0 - BUYIN_PANEL_H) / 2.0)
	panel.size = Vector2(BUYIN_PANEL_W, BUYIN_PANEL_H)
	panel.add_theme_stylebox_override("panel", _popup_style())
	_buyin_overlay.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	panel.add_child(vbox)

	_buyin_title = Label.new()
	_buyin_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_buyin_title.autowrap_mode = TextServer.AUTOWRAP_WORD
	_buyin_title.add_theme_font_size_override("font_size", UIScale.s(32))
	vbox.add_child(_buyin_title)

	var buyin_caption := Label.new()
	buyin_caption.text = tr("lobby_buy_in")
	buyin_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	buyin_caption.add_theme_font_size_override("font_size", UIScale.s(24))
	buyin_caption.add_theme_color_override("font_color", Color(0.75, 0.78, 0.82))
	vbox.add_child(buyin_caption)

	_buyin_amount_label = Label.new()
	_buyin_amount_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_buyin_amount_label.add_theme_font_size_override("font_size", UIScale.s(46))
	_buyin_amount_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.5))
	vbox.add_child(_buyin_amount_label)

	_buyin_slider = HSlider.new()
	_buyin_slider.custom_minimum_size = Vector2(0, 96)
	_buyin_slider.value_changed.connect(_on_buyin_slider_changed)
	vbox.add_child(_buyin_slider)

	_buyin_topup_check = CheckBox.new()
	_buyin_topup_check.text = tr("lobby_auto_topup")
	_buyin_topup_check.add_theme_font_size_override("font_size", UIScale.s(27))
	vbox.add_child(_buyin_topup_check)

	_buyin_hint_label = Label.new()
	_buyin_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_buyin_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_buyin_hint_label.add_theme_font_size_override("font_size", UIScale.s(24))
	_buyin_hint_label.add_theme_color_override("font_color", Color(1.0, 0.6, 0.45))
	vbox.add_child(_buyin_hint_label)

	_buyin_claim_button = Button.new()
	_buyin_claim_button.text = tr("bankruptcy_claim")
	_buyin_claim_button.custom_minimum_size = Vector2(0, 92)
	_buyin_claim_button.add_theme_font_size_override("font_size", UIScale.s(28))
	_buyin_claim_button.pressed.connect(_on_bankruptcy_claim_pressed)
	vbox.add_child(_buyin_claim_button)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 16)
	vbox.add_child(btn_row)
	var cancel_btn := Button.new()
	cancel_btn.text = tr("common_cancel")
	cancel_btn.custom_minimum_size = Vector2(0, 92)
	cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_btn.add_theme_font_size_override("font_size", UIScale.s(28))
	cancel_btn.pressed.connect(_close_buyin_popup)
	btn_row.add_child(cancel_btn)
	_buyin_sit_button = Button.new()
	_buyin_sit_button.text = tr("lobby_sit_down")
	_buyin_sit_button.custom_minimum_size = Vector2(0, 92)
	_buyin_sit_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_buyin_sit_button.add_theme_font_size_override("font_size", UIScale.s(28))
	_buyin_sit_button.pressed.connect(_on_sit_down_pressed)
	btn_row.add_child(_buyin_sit_button)


func _on_table_selected(level_def: Dictionary) -> void:
	AudioManager.play_sfx("button")
	_buyin_level = level_def
	var bb := int(level_def["bb"])
	var buy_min := int(level_def["buy_in_min"])
	var buy_max_cfg := int(level_def["buy_in_max"])
	var balance := PlayerData.balance
	var buy_max := mini(buy_max_cfg, balance)
	var can_afford := balance >= buy_min

	_buyin_title.text = "%s   %s %s / %s %s" % [
		tr(String(level_def["name_key"])),
		tr("table_sb"), GameData.format_chips(int(level_def["sb"])),
		tr("table_bb"), GameData.format_chips(bb),
	]

	_buyin_slider.visible = can_afford
	_buyin_topup_check.visible = can_afford
	_buyin_amount_label.visible = can_afford
	_buyin_sit_button.disabled = not can_afford
	_buyin_hint_label.visible = not can_afford

	if can_afford:
		var max_v := maxi(buy_max, buy_min)
		_buyin_slider.min_value = buy_min
		_buyin_slider.max_value = max_v
		_buyin_slider.step = bb
		var default_v: int = clampi(100 * bb, buy_min, max_v)
		_buyin_slider.value = default_v
		_buyin_amount_label.text = GameData.format_chips(default_v)
		_buyin_topup_check.button_pressed = false
	else:
		_buyin_hint_label.text = tr("table_bust_no_funds")

	var aid := PlayerData.bankruptcy_status()
	_buyin_claim_button.visible = not can_afford and bool(aid.get("can_claim", false))

	_buyin_overlay.visible = true


func _on_buyin_slider_changed(value: float) -> void:
	_buyin_amount_label.text = GameData.format_chips(int(value))


func _close_buyin_popup() -> void:
	_buyin_overlay.visible = false


func _on_bankruptcy_claim_pressed() -> void:
	AudioManager.play_sfx("button")
	PlayerData.claim_bankruptcy_aid()


func _on_sit_down_pressed() -> void:
	if _buyin_sit_button.disabled:
		return
	AudioManager.play_sfx("button")
	var amount := int(_buyin_slider.value)
	var table_id := String(_buyin_level.get("id", ""))
	var auto_topup := _buyin_topup_check.button_pressed
	_buyin_overlay.visible = false
	SceneRouter.goto("table", {"table_id": table_id, "buy_in": amount, "auto_topup": auto_topup})


## —— PlayerData 信号回调 ——


func _on_balance_changed(_new_balance: int) -> void:
	_update_balance_label()
	_refresh_table_list()
	if _buyin_overlay.visible and not _buyin_level.is_empty():
		_on_table_selected(_buyin_level)


func _on_level_up(new_level: int, coin_reward: int) -> void:
	_show_toast(tr("level_up_toast").format(
		{"level": new_level, "reward": GameData.format_chips(coin_reward)}))


func _on_achievement_unlocked(_id: String, definition: Dictionary) -> void:
	_show_toast(tr("ach_unlocked_toast").format(
		{"name": tr(String(definition.get("name_key", "")))}))
