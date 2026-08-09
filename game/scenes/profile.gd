extends Control
## 个人资料页（PRD 7.1 / R-13.2）：头像昵称、等级 XP、统计面板、分桌统计。
## 纯展示 + 昵称编辑；数据只读自 PlayerData（11.2 统计计数器）。

const BG_COLOR := Color(0.07, 0.08, 0.10)
const PANEL_COLOR := Color(0.13, 0.14, 0.18)
const AVATAR_BG := Color(0.18, 0.19, 0.24)
const TEXT_COLOR := Color(0.92, 0.92, 0.95)
const MUTED_COLOR := Color(0.62, 0.63, 0.68)
const ACCENT_COLOR := Color(0.95, 0.75, 0.2)
const POSITIVE_COLOR := Color(0.42, 0.85, 0.48)
const NEGATIVE_COLOR := Color(0.95, 0.4, 0.4)

const AVATAR_SIZE := 220.0
const MIN_TOUCH := 88.0

var _nickname_edit: LineEdit
var _level_label: Label
var _xp_bar: ProgressBar
var _xp_text_label: Label
var _stats_rows: Dictionary = {}  # stat_key -> value Label
var _per_level_rows: Dictionary = {}  # table id -> {hands: Label, profit: Label}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.color = BG_COLOR
	add_child(background)

	var top_bar_bottom := _build_top_bar()
	_build_scroll_content(top_bar_bottom)
	_refresh_all()

	PlayerData.stats_changed.connect(_refresh_all)
	PlayerData.xp_changed.connect(func(_xp: int, _level: int) -> void: _refresh_xp())


func _build_top_bar() -> float:
	var safe_top := PokerStyle.safe_top()

	var bar := HBoxContainer.new()
	bar.position = Vector2(20, 16 + safe_top)
	bar.size = Vector2(1040, 120)
	add_child(bar)

	var back := Button.new()
	back.text = "‹ %s" % tr("common_back")
	back.custom_minimum_size = Vector2(250, 96)
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back.add_theme_font_size_override("font_size", UIScale.s(UIScale.BODY))
	back.pressed.connect(func() -> void: SceneRouter.goto("lobby"))
	bar.add_child(back)

	var title := Label.new()
	title.text = tr("profile_title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	PokerType.apply(title, PokerType.title())
	title.add_theme_font_size_override("font_size", UIScale.s(UIScale.TITLE))
	title.add_theme_color_override("font_color", TEXT_COLOR)
	bar.add_child(title)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(250, 96)
	bar.add_child(spacer)

	return 16 + safe_top + 120.0 + 20.0


func _build_scroll_content(top_offset: float) -> void:
	var scroll := ScrollContainer.new()
	scroll.anchor_left = 0.0
	scroll.anchor_top = 0.0
	scroll.anchor_right = 1.0
	scroll.anchor_bottom = 1.0
	scroll.offset_left = 0.0
	scroll.offset_right = 0.0
	scroll.offset_top = top_offset
	scroll.offset_bottom = 0.0
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 32)
	margin.add_theme_constant_override("margin_right", 32)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 60)
	scroll.add_child(margin)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 28)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(content)

	content.add_child(_build_identity_block())
	content.add_child(_build_level_block())
	content.add_child(_build_stats_panel())
	content.add_child(_build_per_level_panel())


## —— 头像 + 昵称 ——
func _build_identity_block() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	box.alignment = BoxContainer.ALIGNMENT_CENTER

	var avatar_center := CenterContainer.new()
	box.add_child(avatar_center)

	var avatar_panel := Panel.new()
	avatar_panel.custom_minimum_size = Vector2(AVATAR_SIZE, AVATAR_SIZE)
	var style := StyleBoxFlat.new()
	style.bg_color = AVATAR_BG
	style.corner_radius_top_left = int(AVATAR_SIZE / 2)
	style.corner_radius_top_right = int(AVATAR_SIZE / 2)
	style.corner_radius_bottom_left = int(AVATAR_SIZE / 2)
	style.corner_radius_bottom_right = int(AVATAR_SIZE / 2)
	style.border_width_left = 4
	style.border_width_right = 4
	style.border_width_top = 4
	style.border_width_bottom = 4
	style.border_color = ACCENT_COLOR
	avatar_panel.add_theme_stylebox_override("panel", style)
	avatar_center.add_child(avatar_panel)

	var avatar_id := String(PlayerData.equipped.get("avatar", "avatar_01"))
	var avatar_item := GameData.shop_item(avatar_id)
	var avatar_icon := Label.new()
	avatar_icon.text = String(avatar_item.get("icon", "🙂"))
	avatar_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	avatar_icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	avatar_icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	avatar_icon.add_theme_font_size_override("font_size", UIScale.s(120))
	avatar_panel.add_child(avatar_icon)

	var nickname_center := CenterContainer.new()
	box.add_child(nickname_center)
	_nickname_edit = LineEdit.new()
	_nickname_edit.text = PlayerData.nickname
	_nickname_edit.placeholder_text = tr("profile_nickname")
	_nickname_edit.max_length = 20
	_nickname_edit.custom_minimum_size = Vector2(460, MIN_TOUCH)
	_nickname_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nickname_edit.add_theme_font_size_override("font_size", UIScale.s(UIScale.BODY))
	_nickname_edit.text_submitted.connect(func(_t: String) -> void:
		_commit_nickname(_nickname_edit.text)
		_nickname_edit.release_focus())
	_nickname_edit.focus_exited.connect(func() -> void: _commit_nickname(_nickname_edit.text))
	nickname_center.add_child(_nickname_edit)

	return box


func _commit_nickname(raw: String) -> void:
	var trimmed := raw.strip_edges()
	if trimmed.is_empty():
		_nickname_edit.text = PlayerData.nickname
		return
	if trimmed.length() > 20:
		trimmed = trimmed.substr(0, 20)
	if trimmed == PlayerData.nickname:
		_nickname_edit.text = trimmed
		return
	PlayerData.nickname = trimmed
	PlayerData.save_profile()
	_nickname_edit.text = trimmed


## —— 等级 + XP 进度条 ——
func _build_level_block() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)

	_level_label = Label.new()
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	PokerType.apply(_level_label, PokerType.numeric())
	_level_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.HEAD))
	_level_label.add_theme_color_override("font_color", ACCENT_COLOR)
	box.add_child(_level_label)

	_xp_bar = ProgressBar.new()
	_xp_bar.custom_minimum_size = Vector2(0, 28)
	_xp_bar.show_percentage = false
	var fg := StyleBoxFlat.new()
	fg.bg_color = ACCENT_COLOR
	fg.corner_radius_top_left = 8
	fg.corner_radius_top_right = 8
	fg.corner_radius_bottom_left = 8
	fg.corner_radius_bottom_right = 8
	var bg := StyleBoxFlat.new()
	bg.bg_color = PANEL_COLOR
	bg.corner_radius_top_left = 8
	bg.corner_radius_top_right = 8
	bg.corner_radius_bottom_left = 8
	bg.corner_radius_bottom_right = 8
	_xp_bar.add_theme_stylebox_override("fill", fg)
	_xp_bar.add_theme_stylebox_override("background", bg)
	box.add_child(_xp_bar)

	_xp_text_label = Label.new()
	_xp_text_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_xp_text_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.CAPTION))
	_xp_text_label.add_theme_color_override("font_color", MUTED_COLOR)
	box.add_child(_xp_text_label)

	return box


func _refresh_xp() -> void:
	_level_label.text = tr("profile_level").format({"level": PlayerData.level})
	var progress := PlayerData.xp_progress()
	var current := int(progress["current"])
	var needed := maxi(1, int(progress["needed"]))
	_xp_bar.min_value = 0
	_xp_bar.max_value = needed
	_xp_bar.value = current
	_xp_text_label.text = "%d / %d" % [current, needed]


## —— 统计面板（R-13.2）——
func _build_stats_panel() -> Control:
	var panel := _make_panel()
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 18)
	panel.add_child(content)

	var title := Label.new()
	title.text = tr("profile_stats")
	title.add_theme_font_size_override("font_size", UIScale.s(UIScale.HEAD))
	title.add_theme_color_override("font_color", TEXT_COLOR)
	content.add_child(title)

	var keys := [
		"stats_hands_played", "stats_win_rate", "stats_showdown_rate",
		"stats_total_profit", "stats_biggest_pot", "stats_best_hand", "stats_win_streak",
	]
	for key: String in keys:
		var row := _make_stat_row(key)
		content.add_child(row)

	return panel


func _make_stat_row(label_key: String) -> Control:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, 76)

	var label := Label.new()
	label.text = tr(label_key)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", UIScale.s(UIScale.BODY))
	label.add_theme_color_override("font_color", MUTED_COLOR)
	row.add_child(label)

	var value := Label.new()
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	PokerType.apply(value, PokerType.numeric())
	value.add_theme_font_size_override("font_size", UIScale.s(UIScale.BODY))
	value.add_theme_color_override("font_color", TEXT_COLOR)
	row.add_child(value)

	_stats_rows[label_key] = value
	return row


func _refresh_stats() -> void:
	var stats: Dictionary = PlayerData.stats
	var hands_played := int(stats.get("hands_played", 0))
	var hands_won := int(stats.get("hands_won", 0))
	var showdowns_seen := int(stats.get("showdowns_seen", 0))
	var showdowns_won := int(stats.get("showdowns_won", 0))
	var total_profit := int(stats.get("total_profit", 0))
	var biggest_pot := int(stats.get("biggest_pot_won", 0))
	var best_hand_rank := int(stats.get("best_hand_rank", 0))
	var max_win_streak := int(stats.get("max_win_streak", 0))

	_stats_rows["stats_hands_played"].text = str(hands_played)

	var win_rate_label: Label = _stats_rows["stats_win_rate"]
	win_rate_label.text = _percent_text(hands_won, hands_played)

	var showdown_label: Label = _stats_rows["stats_showdown_rate"]
	showdown_label.text = _percent_text(showdowns_won, showdowns_seen)

	var profit_label: Label = _stats_rows["stats_total_profit"]
	profit_label.text = _signed_chips(total_profit)
	profit_label.add_theme_color_override(
		"font_color", POSITIVE_COLOR if total_profit >= 0 else NEGATIVE_COLOR)

	_stats_rows["stats_biggest_pot"].text = GameData.format_chips(biggest_pot)

	var best_hand_label: Label = _stats_rows["stats_best_hand"]
	best_hand_label.text = tr(HandRank.NAME_KEYS[best_hand_rank]) if best_hand_rank > 0 else "-"

	_stats_rows["stats_win_streak"].text = str(max_win_streak)


func _percent_text(part: int, total: int) -> String:
	if total <= 0:
		return "-"
	return "%d%%" % int(round(100.0 * part / total))


func _signed_chips(amount: int) -> String:
	var text := GameData.format_chips(amount)
	return ("+" + text) if amount > 0 else text


## —— 分桌统计（R-13.2 + 11.2 per_level_hands/per_level_profit）——
func _build_per_level_panel() -> Control:
	var panel := _make_panel()
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 18)
	panel.add_child(content)

	var title := Label.new()
	title.text = tr("stats_per_level")
	title.add_theme_font_size_override("font_size", UIScale.s(UIScale.HEAD))
	title.add_theme_color_override("font_color", TEXT_COLOR)
	content.add_child(title)

	var header := HBoxContainer.new()
	var header_spacer := Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)
	var hands_header := Label.new()
	hands_header.text = tr("session_hands")
	hands_header.custom_minimum_size = Vector2(180, 0)
	hands_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hands_header.add_theme_font_size_override("font_size", UIScale.s(UIScale.CAPTION))
	hands_header.add_theme_color_override("font_color", MUTED_COLOR)
	header.add_child(hands_header)
	var profit_header := Label.new()
	profit_header.text = tr("stats_total_profit")
	profit_header.custom_minimum_size = Vector2(270, 0)
	profit_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	profit_header.add_theme_font_size_override("font_size", UIScale.s(UIScale.CAPTION))
	profit_header.add_theme_color_override("font_color", MUTED_COLOR)
	header.add_child(profit_header)
	content.add_child(header)

	for table_def: Dictionary in GameData.tables():
		content.add_child(_make_level_row(table_def))

	return panel


func _make_level_row(table_def: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, 76)

	var name_label := Label.new()
	name_label.text = tr(String(table_def["name_key"]))
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.BODY))
	name_label.add_theme_color_override("font_color", TEXT_COLOR)
	row.add_child(name_label)

	var hands_label := Label.new()
	hands_label.custom_minimum_size = Vector2(180, 0)
	hands_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	PokerType.apply(hands_label, PokerType.numeric())
	hands_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.BODY))
	hands_label.add_theme_color_override("font_color", TEXT_COLOR)
	row.add_child(hands_label)

	var profit_label := Label.new()
	profit_label.custom_minimum_size = Vector2(270, 0)
	profit_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	PokerType.apply(profit_label, PokerType.numeric())
	profit_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.BODY))
	row.add_child(profit_label)

	_per_level_rows[String(table_def["id"])] = {"hands": hands_label, "profit": profit_label}
	return row


func _refresh_per_level() -> void:
	var stats: Dictionary = PlayerData.stats
	var per_level_hands: Dictionary = stats.get("per_level_hands", {})
	var per_level_profit: Dictionary = stats.get("per_level_profit", {})
	for id: String in _per_level_rows:
		var hands := int(per_level_hands.get(id, 0))
		var profit := int(per_level_profit.get(id, 0))
		var rows: Dictionary = _per_level_rows[id]
		(rows["hands"] as Label).text = str(hands)
		var profit_label := rows["profit"] as Label
		profit_label.text = _signed_chips(profit)
		profit_label.add_theme_color_override(
			"font_color", POSITIVE_COLOR if profit >= 0 else NEGATIVE_COLOR)


func _make_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_COLOR
	style.corner_radius_top_left = 20
	style.corner_radius_top_right = 20
	style.corner_radius_bottom_left = 20
	style.corner_radius_bottom_right = 20
	style.content_margin_left = 28
	style.content_margin_right = 28
	style.content_margin_top = 24
	style.content_margin_bottom = 24
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _refresh_all() -> void:
	_refresh_xp()
	_refresh_stats()
	_refresh_per_level()
