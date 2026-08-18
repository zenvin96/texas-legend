extends Control
## 大厅 Home（mockup 02 Lobby「one-tap play」）：问候头（头像+欢迎语+余额药丸）
## + 「继续上局」主卡（返场玩家一步进桌）+ 每日奖励/选桌收敛成行列表 + 底部导航。
## 纯视图 + 直接读写 PlayerData/GameData（大厅无独立控制器，逻辑很薄）。

const HEADER_TOP := 40.0
const HEADER_H := 160.0
const NAV_BOTTOM_MARGIN := 26.0
## 与 PageShell 同一套 mockup 侧距（18px 设计 ≈ 50）
const SIDE_MARGIN := 50.0
const CONTENT_W := 980.0
## 竖向滚动条宽度：内容让开这一条，卡片右侧描边才不会被裁掉
const SCROLLBAR_W := 28.0
## 头像 tile：42px 设计 ≈ 116（mockup Home header）
const AVATAR_TILE := 116.0
const ROW_MIN_H := 190.0
const ICON_TILE := 106.0

const DAILY_POPUP_W := 920.0
const DAILY_POPUP_H := 1420.0
const BUYIN_PANEL_W := 940.0
const BUYIN_PANEL_H := 780.0

## 保证「进 app 自动弹一次」只在本进程发生一次（R-6.1.2）
static var _daily_auto_shown_this_process: bool = false

var _safe_top: float = 0.0

var _balance_label: Label
var _hero_box: VBoxContainer
var _hero_level: Dictionary = {}
var _rows_box: VBoxContainer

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
	_build_content()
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
	return PageShell.nav_top()


## 关掉所有常驻弹层（视觉自检截大厅底色时用；玩家路径不调用）。
func close_popups() -> void:
	_daily_overlay.visible = false
	_buyin_overlay.visible = false


## —— 问候头（mockup Home header）：金渐变头像 + 欢迎语/上次战绩 + 余额药丸 ——


func _build_header() -> void:
	var row := HBoxContainer.new()
	row.position = Vector2(SIDE_MARGIN, HEADER_TOP + _safe_top)
	row.size = Vector2(CONTENT_W, HEADER_H)
	row.add_theme_constant_override("separation", 30)
	add_child(row)

	# 头像 tile：英雄同款金渐变（145deg），叠已装备的 emoji
	var avatar := Panel.new()
	avatar.custom_minimum_size = Vector2(AVATAR_TILE, AVATAR_TILE)
	avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	avatar.add_theme_stylebox_override("panel", PokerStyle.avatar_box(AVATAR_TILE, false, true))
	var item := GameData.shop_item(String(PlayerData.equipped.get("avatar", "avatar_01")))
	var emoji := Label.new()
	emoji.text = String(item.get("icon", "🙂"))
	emoji.set_anchors_preset(Control.PRESET_FULL_RECT)
	emoji.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	emoji.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	emoji.add_theme_font_size_override("font_size", UIScale.s(64))
	avatar.add_child(emoji)
	row.add_child(avatar)

	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	texts.add_theme_constant_override("separation", 4)
	row.add_child(texts)
	var welcome := PokerStyle.body_label(
		tr("home_welcome_back").format({"name": PlayerData.nickname}),
		UIScale.HEAD, PokerStyle.IVORY)
	welcome.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	texts.add_child(welcome)
	var sub_text := _last_session_text()
	if sub_text != "":
		texts.add_child(PokerStyle.body_label(sub_text, UIScale.CAPTION, PokerStyle.IVORY_DIM))

	# 余额药丸（panel_alt 底 + 发丝边）
	var pill := PanelContainer.new()
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var pill_box := StyleBoxFlat.new()
	pill_box.bg_color = Palette.PANEL_ALT
	pill_box.border_color = Palette.hairline(0.07)
	pill_box.set_border_width_all(Palette.HAIRLINE_W)
	pill_box.set_corner_radius_all(Palette.RADIUS_CHIP + 3)
	pill_box.content_margin_left = 30
	pill_box.content_margin_right = 30
	pill_box.content_margin_top = 14
	pill_box.content_margin_bottom = 14
	pill_box.anti_aliasing = true
	pill.add_theme_stylebox_override("panel", pill_box)
	row.add_child(pill)

	var pill_row := HBoxContainer.new()
	pill_row.add_theme_constant_override("separation", 16)
	pill_row.alignment = BoxContainer.ALIGNMENT_CENTER
	pill.add_child(pill_row)
	pill_row.add_child(PokerSkin.chip_rect(Vector2(48, 48)))
	var pill_col := VBoxContainer.new()
	pill_col.add_theme_constant_override("separation", 0)
	pill_row.add_child(pill_col)
	pill_col.add_child(PokerStyle.overline_label(tr("lobby_balance")))
	_balance_label = PokerStyle.body_label(
		"", UIScale.LABEL, Palette.TEXT, PokerType.numeric())
	pill_col.add_child(_balance_label)
	_update_balance_label()


func _last_session_text() -> String:
	var last: Dictionary = PlayerData.last_session
	if last.is_empty() or int(last.get("hands", 0)) <= 0:
		return ""
	var net := StatRow.signed(int(last.get("net", 0)))
	return tr("home_last_session").format(
		{"net": net[0], "hands": int(last.get("hands", 0))})


func _update_balance_label() -> void:
	_balance_label.text = GameData.format_chips(PlayerData.balance)


## —— 主内容：滚动列（主卡 + 行列表）——


func _build_content() -> void:
	var top := HEADER_TOP + HEADER_H + 34.0 + _safe_top
	var bottom := _nav_top() - 20.0
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(SIDE_MARGIN, top)
	scroll.size = Vector2(CONTENT_W, bottom - top)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	var content := VBoxContainer.new()
	content.custom_minimum_size = Vector2(CONTENT_W - SCROLLBAR_W, 0)
	content.add_theme_constant_override("separation", 26)
	scroll.add_child(content)

	# 「继续上局」主卡：呢面绿渐变 + 金 22% 描边（mockup hero card）
	var hero_panel := GoldPanel.new()
	hero_panel.variant = "emerald"
	hero_panel.radius = Palette.RADIUS_FEATURE + 6
	hero_panel.padding = 52
	content.add_child(hero_panel)
	_hero_box = VBoxContainer.new()
	_hero_box.add_theme_constant_override("separation", 12)
	hero_panel.add_child(_hero_box)

	_rows_box = VBoxContainer.new()
	_rows_box.add_theme_constant_override("separation", 22)
	content.add_child(_rows_box)

	_refresh_hero()
	_refresh_rows()


## 主卡推荐桌：优先上次坐过且仍解锁的桌，否则解锁中的最高一档。
func _pick_hero_level() -> Dictionary:
	var last_id := String(PlayerData.last_session.get("table_id", ""))
	if last_id != "":
		var last_def := GameData.table_by_id(last_id)
		if not last_def.is_empty() and PlayerData.is_table_unlocked(last_def):
			return last_def
	var best: Dictionary = {}
	for level_def: Dictionary in GameData.tables():
		if PlayerData.is_table_unlocked(level_def):
			best = level_def
	if best.is_empty() and not GameData.tables().is_empty():
		best = GameData.tables()[0]
	return best


func _refresh_hero() -> void:
	for child in _hero_box.get_children():
		child.queue_free()
	_hero_level = _pick_hero_level()
	if _hero_level.is_empty():
		return

	var returning := not PlayerData.last_session.is_empty() \
		and String(PlayerData.last_session.get("table_id", "")) == String(_hero_level["id"])
	_hero_box.add_child(PokerStyle.overline_label(
		tr("home_continue") if returning else tr("home_recommended"), Palette.MINT))

	var name_label := PokerStyle.body_label(
		tr(String(_hero_level["name_key"])), 66, PokerStyle.IVORY, PokerType.title())
	_hero_box.add_child(name_label)

	var meta := PokerStyle.body_label(_level_meta_text(_hero_level), UIScale.LABEL,
		Color("#9FB0A9"), PokerType.numeric())
	_hero_box.add_child(meta)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 18)
	_hero_box.add_child(gap)

	var cta_row := HBoxContainer.new()
	cta_row.add_theme_constant_override("separation", 22)
	_hero_box.add_child(cta_row)
	var play := GoldButton.make(tr("home_play_now"), "gold", UIScale.HEAD)
	play.custom_minimum_size = Vector2(0, Palette.ACTION_BUTTON_H)
	play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play.pressed.connect(_on_hero_play)
	cta_row.add_child(play)
	# ⇅ 方块：打开买入弹窗自选买入额/自动补码（mockup 的 stake 调整入口）
	var adjust := GoldButton.make("⇅", "green", UIScale.HEAD)
	adjust.custom_minimum_size = Vector2(Palette.ACTION_BUTTON_H, Palette.ACTION_BUTTON_H)
	adjust.pressed.connect(func() -> void: _on_table_selected(_hero_level))
	cta_row.add_child(adjust)


func _level_meta_text(level_def: Dictionary) -> String:
	return "%s %s / %s %s · %s" % [
		tr("table_sb"), GameData.format_chips(int(level_def["sb"])),
		tr("table_bb"), GameData.format_chips(int(level_def["bb"])),
		tr("table_six_max"),
	]


## 主卡一步进桌：默认买入 100BB（PRD 买入弹窗同款默认），余额不足转买入弹窗
## （弹窗里有救济金入口）。
func _on_hero_play() -> void:
	if _hero_level.is_empty():
		return
	AudioManager.play_sfx("button")
	var buy_min := int(_hero_level["buy_in_min"])
	if PlayerData.balance < buy_min:
		_on_table_selected(_hero_level)
		return
	var bb := int(_hero_level["bb"])
	var amount := clampi(100 * bb, buy_min, mini(int(_hero_level["buy_in_max"]), PlayerData.balance))
	SceneRouter.goto("table", {
		"table_id": String(_hero_level["id"]), "buy_in": amount, "auto_topup": false})


## —— 行列表：每日奖励 + 全部桌型（mockup suggested rows）——


func _refresh_rows() -> void:
	for child in _rows_box.get_children():
		child.queue_free()
	_rows_box.add_child(_build_daily_row())
	for level_def: Dictionary in GameData.tables():
		_rows_box.add_child(_build_table_row(level_def))


## 行通用左侧图标 tile（40px 设计 ≈ 106）
func _row_icon_tile(glyph: String, fg: Color, bg: Color) -> Control:
	var tile := Panel.new()
	tile.custom_minimum_size = Vector2(ICON_TILE, ICON_TILE)
	tile.add_theme_stylebox_override("panel", PokerStyle.inset(int(ICON_TILE * 0.32), bg))
	var icon := Label.new()
	icon.text = glyph
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	icon.add_theme_font_size_override("font_size", UIScale.s(48))
	icon.add_theme_color_override("font_color", fg)
	tile.add_child(icon)
	return tile


## 把整行变成可点：ListCard 上叠一枚全幅透明按钮
func _row_tap(card: ListCard, on_tap: Callable) -> void:
	var btn := Button.new()
	btn.flat = true
	PokerStyle.apply_button(btn, "plain")
	card.add_child(btn)
	btn.pressed.connect(on_tap)


func _build_daily_row() -> Control:
	var status := PlayerData.daily_status()
	var can_claim := bool(status.get("can_claim", false))
	var card := ListCard.make("glass", ROW_MIN_H)
	card.set_leading(_row_icon_tile(
		PokerSkin.ICON_GLYPHS["gift"], Palette.GOLD_TEXT, Color(Palette.GOLD, 0.14)), ICON_TILE)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.add_theme_constant_override("separation", 6)
	card.row.add_child(info)
	info.add_child(PokerStyle.body_label(tr("daily_title"), UIScale.BODY, PokerStyle.IVORY))
	info.add_child(PokerStyle.body_label(
		tr("daily_day").format({"day": int(status.get("day_index", 1))}),
		UIScale.CAPTION, PokerStyle.IVORY_DIM))

	var side := VBoxContainer.new()
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	side.add_theme_constant_override("separation", 8)
	card.row.add_child(side)
	var amount := PokerStyle.body_label(
		"+%s" % GameData.format_chips(int(status.get("next_amount", 0))),
		UIScale.BODY, PokerStyle.GOLD_BRIGHT if can_claim else PokerStyle.IVORY_DIM,
		PokerType.numeric())
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	side.add_child(amount)
	side.add_child(_tag_chip(
		tr("home_claimable") if can_claim else tr("home_claimed"), can_claim))

	_row_tap(card, func() -> void:
		AudioManager.play_sfx("button")
		_open_daily_popup())
	return card


## 小标签（mockup row tag）：可领取 = 实底金 + 墨字；已领 = 弱色点染
func _tag_chip(text: String, hot: bool) -> Control:
	var chip := PanelContainer.new()
	chip.size_flags_horizontal = Control.SIZE_SHRINK_END
	var box := StyleBoxFlat.new()
	box.bg_color = Palette.GOLD if hot else Palette.hairline(0.05)
	box.set_corner_radius_all(14)
	box.content_margin_left = 18
	box.content_margin_right = 18
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	box.anti_aliasing = true
	chip.add_theme_stylebox_override("panel", box)
	var label := PokerStyle.overline_label(text, Palette.INK if hot else Palette.TEXT_OFF)
	chip.add_child(label)
	return chip


func _build_table_row(level_def: Dictionary) -> Control:
	var unlocked := PlayerData.is_table_unlocked(level_def)
	var card := ListCard.make("glass", ROW_MIN_H)
	card.set_leading(_row_icon_tile(
		PokerSkin.ICON_GLYPHS["spade"],
		PokerStyle.IVORY if unlocked else Palette.TEXT_OFF,
		Palette.hairline(0.06)), ICON_TILE)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.add_theme_constant_override("separation", 6)
	card.row.add_child(info)
	info.add_child(PokerStyle.body_label(
		tr(String(level_def["name_key"])), UIScale.BODY,
		PokerStyle.IVORY if unlocked else Palette.TEXT_OFF))
	var range_text := "%s/%s · %s %s – %s" % [
		GameData.format_chips(int(level_def["sb"])),
		GameData.format_chips(int(level_def["bb"])),
		tr("lobby_buy_in"),
		GameData.format_chips(int(level_def["buy_in_min"])),
		GameData.format_chips(int(level_def["buy_in_max"])),
	]
	info.add_child(PokerStyle.body_label(
		range_text, UIScale.CAPTION, PokerStyle.IVORY_DIM, PokerType.numeric()))

	if unlocked:
		var chevron := PokerStyle.body_label("›", UIScale.TITLE, Palette.TEXT_OFF)
		chevron.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		card.row.add_child(chevron)
		_row_tap(card, func() -> void: _on_table_selected(level_def))
	else:
		# 锁定态：整行降不透明度 + 锁标 + 解锁进度（R-6.1.4）
		var unlock_at := int(level_def["unlock_balance"])
		var side := VBoxContainer.new()
		side.alignment = BoxContainer.ALIGNMENT_CENTER
		side.add_theme_constant_override("separation", 8)
		side.custom_minimum_size = Vector2(300, 0)
		card.row.add_child(side)
		var hint := PokerStyle.body_label(
			tr("lobby_locked_hint").format({"amount": GameData.format_chips(unlock_at)}),
			UIScale.CAPTION, PokerStyle.IVORY_DIM)
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		side.add_child(hint)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(0, 14)
		bar.show_percentage = false
		bar.max_value = unlock_at
		bar.value = mini(PlayerData.balance, unlock_at)
		side.add_child(bar)
		var lock := PokerSkin.icon_rect("lock", 52)
		lock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		card.row.add_child(lock)
		card.modulate = Color(1, 1, 1, 0.62)
		_row_tap(card, func() -> void:
			Toast.show_text(tr("lobby_locked_hint").format(
				{"amount": GameData.format_chips(unlock_at)})))
	return card


## —— 底部导航 ——


func _build_bottom_nav() -> void:
	var nav := BottomNav.new()
	PageShell.anchor_nav_bottom(nav)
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
		_daily_rows_box.add_child(_build_daily_popup_row(day, int(rewards[i]), is_current))


func _build_daily_popup_row(day: int, amount: int, is_current: bool) -> PanelContainer:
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


func _on_daily_claim_pressed() -> void:
	AudioManager.play_sfx("button")
	PlayerData.claim_daily()


func _on_daily_claimed(_day_index: int, amount: int) -> void:
	AudioManager.play_sfx("daily")
	Toast.show_text(tr("daily_claimed_toast").format({"amount": GameData.format_chips(amount)}))
	_daily_overlay.visible = false
	_refresh_rows()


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
	_refresh_hero()
	_refresh_rows()
	if _buyin_overlay.visible and not _buyin_level.is_empty():
		_on_table_selected(_buyin_level)


func _on_level_up(new_level: int, coin_reward: int) -> void:
	Toast.show_text(tr("level_up_toast").format(
		{"level": new_level, "reward": GameData.format_chips(coin_reward)}))


func _on_achievement_unlocked(_id: String, definition: Dictionary) -> void:
	Toast.show_text(tr("ach_unlocked_toast").format(
		{"name": tr(String(definition.get("name_key", "")))}))
