extends Control
## 大厅（PRD 7.1）：余额常显、每日奖励、选桌（含锁定态与买入弹窗）、底部导航。
## 纯视图 + 直接读写 PlayerData/GameData（大厅无独立控制器，逻辑很薄）。
## 视觉：程序化深蓝黑背景打底，卡片/面板走 PokerStyle 与 game/ui/components/。

const TITLE_TOP := 26.0
const BALANCE_TOP := 196.0
const DAILY_TOP := 400.0
const DAILY_PANEL_H := 470.0
const LIST_TOP := 900.0
const NAV_BOTTOM_MARGIN := 26.0
## 与 PageShell 同一套 mockup 侧距（18px 设计 ≈ 50）
const SIDE_MARGIN := 50.0
const CONTENT_W := 980.0
## 竖向滚动条宽度：内容让开这一条，卡片右侧描边才不会被裁掉
const SCROLLBAR_W := 28.0

const DAILY_POPUP_W := 920.0
const DAILY_POPUP_H := 1420.0
const BUYIN_PANEL_W := 940.0
const BUYIN_PANEL_H := 780.0

## 保证「进 app 自动弹一次」只在本进程发生一次（R-6.1.2）
static var _daily_auto_shown_this_process: bool = false

var _safe_top: float = 0.0

var _balance_label: Label
var _daily_strip: HBoxContainer
var _daily_inline_button: GoldButton
var _list_vbox: VBoxContainer

var _daily_overlay: Control
var _daily_rows_box: VBoxContainer
var _daily_claim_button: Button

var _buyin_overlay: Control
var _buyin_title: Label
var _buyin_amount_label: Label
var _buyin_slider: HSlider
var _buyin_topup_check: Button
var _buyin_hint_label: Label
var _buyin_claim_button: Button
var _buyin_sit_button: Button
var _buyin_level: Dictionary = {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_safe_top = PokerStyle.safe_top()
	PokerStyle.background_layer(self)
	_build_header()
	_build_daily_panel()
	_build_table_list()
	_build_bottom_nav()
	_build_daily_popup()
	_build_buyin_popup()

	PlayerData.balance_changed.connect(_on_balance_changed)
	PlayerData.level_up.connect(_on_level_up)
	PlayerData.achievement_unlocked.connect(_on_achievement_unlocked)
	PlayerData.daily_claimed.connect(_on_daily_claimed)

	AudioManager.play_bgm("lobby")

	if not _daily_auto_shown_this_process:
		_daily_auto_shown_this_process = true
		if bool(PlayerData.daily_status().get("can_claim", false)):
			_open_daily_popup()


func _nav_top() -> float:
	return 2340.0 - BottomNav.NAV_HEIGHT - NAV_BOTTOM_MARGIN


## 关掉所有常驻弹层（视觉自检截大厅底色时用；玩家路径不调用）。
func close_popups() -> void:
	_daily_overlay.visible = false
	_buyin_overlay.visible = false


## —— 顶部：标题 + 余额 ——


func _build_header() -> void:
	var title := PokerStyle.title_label(tr("app_name"), UIScale.DISPLAY)
	title.position = Vector2(0, TITLE_TOP + _safe_top)
	title.size = Vector2(1080, 132)
	add_child(title)

	var ornament := PokerStyle.ornament(440)
	ornament.position = Vector2((1080.0 - 440.0) / 2.0, TITLE_TOP + _safe_top + 136)
	add_child(ornament)

	# 余额药丸（mockup balance pill）：panel_alt 底 + 发丝边，overline 标签 + 等宽金额
	var pill_wrap := CenterContainer.new()
	pill_wrap.position = Vector2(0, BALANCE_TOP + _safe_top)
	pill_wrap.size = Vector2(1080, 150)
	add_child(pill_wrap)

	var pill := PanelContainer.new()
	var pill_box := StyleBoxFlat.new()
	pill_box.bg_color = Palette.PANEL_ALT
	pill_box.border_color = Palette.hairline(0.07)
	pill_box.set_border_width_all(Palette.HAIRLINE_W)
	pill_box.set_corner_radius_all(Palette.RADIUS_CHIP + 3)
	pill_box.content_margin_left = 40
	pill_box.content_margin_right = 40
	pill_box.content_margin_top = 18
	pill_box.content_margin_bottom = 18
	pill_box.anti_aliasing = true
	pill.add_theme_stylebox_override("panel", pill_box)
	pill_wrap.add_child(pill)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	pill.add_child(row)

	row.add_child(PokerSkin.chip_rect(Vector2(56, 56)))

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	row.add_child(col)
	col.add_child(PokerStyle.overline_label(tr("lobby_balance")))

	_balance_label = PokerStyle.body_label(
		"", UIScale.MONEY, Palette.TEXT, PokerType.numeric())
	col.add_child(_balance_label)
	_update_balance_label()


func _update_balance_label() -> void:
	_balance_label.text = GameData.format_chips(PlayerData.balance)


## —— 每日奖励金色玻璃面板（R-6.1.2）——


func _build_daily_panel() -> void:
	var panel := GoldPanel.new()
	panel.padding = 24
	panel.position = Vector2(SIDE_MARGIN, DAILY_TOP + _safe_top)
	panel.size = Vector2(CONTENT_W, DAILY_PANEL_H)
	add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)

	box.add_child(PokerStyle.title_label(tr("daily_title"), UIScale.HEAD))

	_daily_strip = HBoxContainer.new()
	_daily_strip.add_theme_constant_override("separation", 8)
	_daily_strip.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_daily_strip)

	_daily_inline_button = GoldButton.make("", "gold", UIScale.HEAD)
	_daily_inline_button.custom_minimum_size = Vector2(0, 144)
	_daily_inline_button.pressed.connect(_on_daily_button_pressed)
	box.add_child(_daily_inline_button)

	_refresh_daily_panel()


func _refresh_daily_panel() -> void:
	for child in _daily_strip.get_children():
		child.queue_free()

	var rewards: Array = GameData.economy()["daily_rewards"]
	var status := PlayerData.daily_status()
	var day_index := int(status.get("day_index", 1))
	var can_claim := bool(status.get("can_claim", false))

	for i in rewards.size():
		var day := i + 1
		var claimed := day < day_index or (day == day_index and not can_claim)
		var current := day == day_index and can_claim
		_daily_strip.add_child(_build_daily_chip(day, int(rewards[i]), claimed, current))

	_daily_inline_button.text = tr("daily_claim").format(
		{"amount": GameData.format_chips(int(status.get("next_amount", 0)))})
	_daily_inline_button.disabled = not can_claim
	_daily_inline_button.variant = "gold" if can_claim else "ghost"


func _build_daily_chip(day: int, amount: int, claimed: bool, current: bool) -> Control:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 6)

	var day_label := PokerStyle.body_label(tr("daily_day").format({"day": day}), UIScale.CAPTION,
		PokerStyle.GOLD_BRIGHT if current else PokerStyle.IVORY_DIM)
	day_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	day_label.clip_text = true
	col.add_child(day_label)

	var chip := Panel.new()
	chip.custom_minimum_size = Vector2(0, 96)
	chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# mockup 页签语言：当天金色点染 + 金边，已领薄荷描边；未来日只点染不描边
	var box := StyleBoxFlat.new()
	box.bg_color = Color(Palette.GOLD, 0.16) if current else Color(1, 1, 1, 0.045)
	if current or claimed:
		box.border_color = Palette.GOLD_TEXT if current else Color(Palette.MINT, 0.5)
		box.set_border_width_all(Palette.HAIRLINE_W)
	box.set_corner_radius_all(Palette.RADIUS_CHIP)
	box.anti_aliasing = true
	chip.add_theme_stylebox_override("panel", box)
	col.add_child(chip)

	var mark_name := "check" if claimed else ("chip" if current else "lock")
	var mark := PokerSkin.icon_rect(mark_name, 52, claimed)
	mark.set_anchors_preset(Control.PRESET_FULL_RECT)
	if not claimed and not current:
		mark.modulate = Color(1, 1, 1, 0.5)
	chip.add_child(mark)

	var amount_label := PokerStyle.body_label(GameData.format_chips(amount), UIScale.CAPTION,
		PokerStyle.GOLD_BRIGHT if current else PokerStyle.IVORY_DIM, PokerType.numeric())
	amount_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	amount_label.clip_text = true
	col.add_child(amount_label)
	return col


## —— 选桌列表 ——


func _build_table_list() -> void:
	var top := LIST_TOP + _safe_top
	var bottom := _nav_top() - 20.0
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(SIDE_MARGIN, top)
	scroll.size = Vector2(CONTENT_W, bottom - top)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	_list_vbox = VBoxContainer.new()
	_list_vbox.custom_minimum_size = Vector2(CONTENT_W - SCROLLBAR_W, 0)
	_list_vbox.add_theme_constant_override("separation", 20)
	scroll.add_child(_list_vbox)

	_refresh_table_list()


func _refresh_table_list() -> void:
	for child in _list_vbox.get_children():
		child.queue_free()
	for level_def: Dictionary in GameData.tables():
		var card := TableLevelCard.new()
		_list_vbox.add_child(card)
		card.setup(level_def, PlayerData.is_table_unlocked(level_def), PlayerData.balance)
		card.play_pressed.connect(_on_table_selected)


## —— 底部导航 ——


func _build_bottom_nav() -> void:
	var nav := BottomNav.new()
	nav.position = Vector2(SIDE_MARGIN, _nav_top())
	nav.size = Vector2(CONTENT_W, BottomNav.NAV_HEIGHT)
	add_child(nav)
	nav.setup("lobby")


## —— 弹层通用外壳 ——


## 大厅的两个弹层常驻在树上、靠 visible 开关，所以走 modal 的 on_dismiss 分支而不是销毁。
func _build_overlay(panel_size: Vector2, on_dismiss: Callable) -> Array:
	var parts := PokerStyle.modal(self, panel_size, false, on_dismiss)
	var overlay: Control = parts[0]
	overlay.visible = false
	return parts


## —— 每日奖励弹层（进 app 自动弹一次）——


func _build_daily_popup() -> void:
	var parts := _build_overlay(
		Vector2(DAILY_POPUP_W, DAILY_POPUP_H),
		func() -> void: _daily_overlay.visible = false)
	_daily_overlay = parts[0]
	var panel: PanelContainer = parts[1]

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	panel.add_child(vbox)

	vbox.add_child(PokerStyle.title_label(tr("daily_title"), UIScale.TITLE))
	vbox.add_child(PokerStyle.ornament(DAILY_POPUP_W - 64))

	_daily_rows_box = VBoxContainer.new()
	_daily_rows_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_daily_rows_box.add_theme_constant_override("separation", 8)
	vbox.add_child(_daily_rows_box)

	var streak_hint := PokerStyle.body_label(
		tr("daily_streak_hint"), UIScale.CAPTION, PokerStyle.IVORY_DIM)
	streak_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	streak_hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	vbox.add_child(streak_hint)

	_daily_claim_button = GoldButton.make("", "gold", UIScale.HEAD)
	_daily_claim_button.custom_minimum_size = Vector2(0, 144)
	_daily_claim_button.pressed.connect(_on_daily_claim_pressed)
	vbox.add_child(_daily_claim_button)

	var close_btn := GoldButton.make(tr("common_close"), "ghost", UIScale.BODY)
	close_btn.custom_minimum_size = Vector2(0, 122)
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
	var row := GoldPanel.new()
	row.radius = 14
	row.padding = 16
	row.custom_minimum_size = Vector2(0, 112)
	if is_current:
		row.variant = "emerald"

	var hbox := HBoxContainer.new()
	row.add_child(hbox)
	var day_label := PokerStyle.body_label(tr("daily_day").format({"day": day}), UIScale.BODY,
		PokerStyle.IVORY if is_current else PokerStyle.IVORY_DIM)
	day_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(day_label)
	hbox.add_child(PokerStyle.body_label(GameData.format_chips(amount), UIScale.BODY,
		PokerStyle.GOLD_BRIGHT if is_current else PokerStyle.GOLD, PokerType.numeric()))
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


func _on_daily_button_pressed() -> void:
	AudioManager.play_sfx("button")
	_open_daily_popup()


func _on_daily_claim_pressed() -> void:
	AudioManager.play_sfx("button")
	PlayerData.claim_daily()


func _on_daily_claimed(_day_index: int, amount: int) -> void:
	AudioManager.play_sfx("daily")
	Toast.show_text(tr("daily_claimed_toast").format({"amount": GameData.format_chips(amount)}))
	_daily_overlay.visible = false
	_refresh_daily_panel()


## —— 买入弹窗（R-3.8.2）——


func _build_buyin_popup() -> void:
	var parts := _build_overlay(Vector2(BUYIN_PANEL_W, BUYIN_PANEL_H), _close_buyin_popup)
	_buyin_overlay = parts[0]
	var panel: PanelContainer = parts[1]

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	panel.add_child(vbox)

	_buyin_title = PokerStyle.title_label("", UIScale.HEAD)
	_buyin_title.autowrap_mode = TextServer.AUTOWRAP_WORD
	vbox.add_child(_buyin_title)
	vbox.add_child(PokerStyle.ornament(BUYIN_PANEL_W - 64))

	var buyin_caption := PokerStyle.body_label(
		tr("lobby_buy_in"), UIScale.LABEL, PokerStyle.IVORY_DIM)
	buyin_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(buyin_caption)

	_buyin_amount_label = PokerStyle.title_label("", UIScale.HERO)
	vbox.add_child(_buyin_amount_label)

	_buyin_slider = HSlider.new()
	_buyin_slider.custom_minimum_size = Vector2(0, 96)
	_buyin_slider.value_changed.connect(_on_buyin_slider_changed)
	vbox.add_child(_buyin_slider)

	_buyin_topup_check = PokerStyle.toggle_chip(
		tr("lobby_auto_topup"), false, func(_pressed: bool) -> void: pass)
	vbox.add_child(_buyin_topup_check)

	_buyin_hint_label = PokerStyle.body_label("", UIScale.LABEL, PokerStyle.CORAL)
	_buyin_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_buyin_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	vbox.add_child(_buyin_hint_label)

	_buyin_claim_button = GoldButton.make(tr("bankruptcy_claim"), "gold", UIScale.HEAD)
	_buyin_claim_button.custom_minimum_size = Vector2(0, 144)
	_buyin_claim_button.pressed.connect(_on_bankruptcy_claim_pressed)
	vbox.add_child(_buyin_claim_button)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 16)
	vbox.add_child(btn_row)
	var cancel_btn := GoldButton.make(tr("common_cancel"), "ghost", UIScale.HEAD)
	cancel_btn.custom_minimum_size = Vector2(0, 122)
	cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_btn.pressed.connect(_close_buyin_popup)
	btn_row.add_child(cancel_btn)
	_buyin_sit_button = GoldButton.make(tr("lobby_sit_down"), "gold", UIScale.HEAD)
	_buyin_sit_button.custom_minimum_size = Vector2(0, 144)
	_buyin_sit_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
		PokerStyle.set_toggle(_buyin_topup_check, false)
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
	Toast.show_text(tr("level_up_toast").format(
		{"level": new_level, "reward": GameData.format_chips(coin_reward)}))


func _on_achievement_unlocked(_id: String, definition: Dictionary) -> void:
	Toast.show_text(tr("ach_unlocked_toast").format(
		{"name": tr(String(definition.get("name_key", "")))}))
