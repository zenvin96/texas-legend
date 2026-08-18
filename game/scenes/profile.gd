extends Control
## 个人资料页（PRD 7.1 / R-13.2）：头像昵称、等级 XP、统计面板、分桌统计。
## 纯展示 + 昵称编辑；数据只读自 PlayerData（11.2 统计计数器）。
## 骨架走 PageShell，卡片/行走 GoldPanel + StatRow。

const AVATAR_SIZE := 177.0
const MIN_TOUCH := 88.0
## 分桌统计两列的定宽
const COL_HANDS := 180.0
const COL_PROFIT := 270.0
## 近期战绩条形图：最近 N 手（mockup profile 图表）
const TREND_BARS := 14
const TREND_H := 266.0

var _nickname_edit: LineEdit
var _level_label: Label
var _xp_bar: ProgressBar
var _xp_text_label: Label
var _stat_tiles: Dictionary = {}  # key -> {value: Label, sub: Label}
var _per_level_rows: Dictionary = {}  # table id -> {hands: Label, profit: Label}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var shell := PageShell.make(tr("profile_title"), "profile")
	add_child(shell)
	shell.body.add_child(_build_identity_panel())
	shell.body.add_child(_build_stats_grid())
	var trend := _build_trend_panel()
	if trend != null:
		shell.body.add_child(trend)
	shell.body.add_child(_build_per_level_panel())

	_refresh_all()

	PlayerData.stats_changed.connect(_refresh_all)
	PlayerData.xp_changed.connect(func(_xp: int, _level: int) -> void: _refresh_xp())


## —— 身份卡（mockup 06 profile）：金渐变头像 tile 左置，昵称/等级 XP 右列 ——


func _build_identity_panel() -> Control:
	var panel := GoldPanel.new()
	panel.padding = 34

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 36)
	panel.add_child(row)

	row.add_child(_build_avatar())

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	col.add_theme_constant_override("separation", 10)
	row.add_child(col)
	col.add_child(_build_nickname())
	col.add_child(_build_level_block())
	return panel


func _build_avatar() -> Control:
	# 英雄同款金渐变 tile（mockup profile 64px avatar），叠已装备的 emoji
	var disc := Panel.new()
	disc.custom_minimum_size = Vector2(AVATAR_SIZE, AVATAR_SIZE)
	disc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	disc.add_theme_stylebox_override(
		"panel", PokerStyle.avatar_box(AVATAR_SIZE, false, true))

	var avatar_id := String(PlayerData.equipped.get("avatar", "avatar_01"))
	var item := GameData.shop_item(avatar_id)
	var emoji := Label.new()
	emoji.text = String(item.get("icon", "🙂"))
	emoji.set_anchors_preset(Control.PRESET_FULL_RECT)
	emoji.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	emoji.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	emoji.add_theme_font_size_override("font_size", UIScale.s(96))
	disc.add_child(emoji)
	return disc


func _build_nickname() -> Control:
	_nickname_edit = LineEdit.new()
	_nickname_edit.text = PlayerData.nickname
	_nickname_edit.placeholder_text = tr("profile_nickname")
	_nickname_edit.max_length = 20
	_nickname_edit.custom_minimum_size = Vector2(0, MIN_TOUCH)
	_nickname_edit.alignment = HORIZONTAL_ALIGNMENT_LEFT
	# mockup 里名字是纯文本：输入框描边只在聚焦时出现
	_nickname_edit.flat = true
	_nickname_edit.add_theme_font_override("font", PokerType.strong())
	_nickname_edit.add_theme_font_size_override("font_size", UIScale.s(UIScale.TITLE))
	_nickname_edit.text_submitted.connect(func(_t: String) -> void:
		_commit_nickname(_nickname_edit.text)
		_nickname_edit.release_focus())
	_nickname_edit.focus_exited.connect(func() -> void: _commit_nickname(_nickname_edit.text))
	return _nickname_edit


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

	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_BEGIN
	head.add_theme_constant_override("separation", 12)
	head.add_child(PokerSkin.icon_rect("trophy", 48))
	_level_label = PokerStyle.body_label(
		"", UIScale.LABEL, PokerStyle.GOLD_BRIGHT, PokerType.numeric())
	head.add_child(_level_label)
	box.add_child(head)

	# 底槽与填充由 poker_theme.tres 提供，这里不再覆盖 stylebox
	_xp_bar = ProgressBar.new()
	_xp_bar.custom_minimum_size = Vector2(0, 28)
	_xp_bar.show_percentage = false
	box.add_child(_xp_bar)

	_xp_text_label = PokerStyle.body_label(
		"", UIScale.CAPTION, PokerStyle.IVORY_DIM, PokerType.numeric())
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


## —— 统计 tile 2×2（mockup profileStats：大数值 + overline + 脚注）——


func _build_stats_grid() -> Control:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 20)
	for key: String in ["profit", "win_rate", "biggest_pot", "streak"]:
		grid.add_child(_make_stat_tile(key))
	return grid


func _make_stat_tile(key: String) -> Control:
	var captions := {
		"profit": "stats_total_profit", "win_rate": "stats_win_rate",
		"biggest_pot": "stats_biggest_pot", "streak": "stats_win_streak",
	}
	var tile := PanelContainer.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box: StyleBox = PokerStyle.glass(Palette.RADIUS_ROW, Color(1, 1, 1, 0.06))
	box.content_margin_left = 38
	box.content_margin_right = 38
	box.content_margin_top = 34
	box.content_margin_bottom = 34
	tile.add_theme_stylebox_override("panel", box)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	tile.add_child(col)
	col.add_child(PokerStyle.overline_label(tr(String(captions[key]))))
	var value := PokerStyle.body_label("-", UIScale.STAT, PokerStyle.IVORY, PokerType.numeric())
	col.add_child(value)
	var sub := PokerStyle.body_label("", UIScale.CAPTION, Palette.TEXT_OFF)
	sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(sub)
	_stat_tiles[key] = {"value": value, "sub": sub}
	return tile


func _set_tile(key: String, value_text: String, sub_text: String, color: Color = PokerStyle.IVORY) -> void:
	var tile: Dictionary = _stat_tiles[key]
	(tile["value"] as Label).text = value_text
	(tile["value"] as Label).add_theme_color_override("font_color", color)
	(tile["sub"] as Label).text = sub_text


func _refresh_stats() -> void:
	var stats: Dictionary = PlayerData.stats
	var hands_played := int(stats.get("hands_played", 0))
	var best_hand_rank := int(stats.get("best_hand_rank", 0))

	var profit := StatRow.signed(int(stats.get("total_profit", 0)))
	_set_tile("profit", profit[0],
		"%s %d" % [tr("stats_hands_played"), hands_played], profit[1])
	_set_tile("win_rate", _percent_text(int(stats.get("hands_won", 0)), hands_played),
		"%s %s" % [tr("stats_showdown_rate"), _percent_text(
			int(stats.get("showdowns_won", 0)), int(stats.get("showdowns_seen", 0)))])
	_set_tile("biggest_pot", GameData.format_chips(int(stats.get("biggest_pot_won", 0))),
		"%s %s" % [tr("stats_best_hand"),
			tr(HandRank.NAME_KEYS[best_hand_rank]) if best_hand_rank > 0 else "-"],
		PokerStyle.GOLD_BRIGHT)
	_set_tile("streak", str(int(stats.get("max_win_streak", 0))),
		tr("stats_current_streak").format(
			{"n": int(stats.get("current_win_streak", 0))}), PokerStyle.TEAL)


func _percent_text(part: int, total: int) -> String:
	if total <= 0:
		return "-"
	return "%d%%" % int(round(100.0 * part / total))


## —— 近期战绩条形图（mockup profile Last 30 days → 最近 ≤14 手净胜）——


func _build_trend_panel() -> Control:
	var records := PlayerData.read_history()
	if records.size() < 2:
		return null
	var recent := records.slice(maxi(0, records.size() - TREND_BARS))

	var panel := GoldPanel.new()
	panel.padding = 34
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	panel.add_child(box)

	var net_sum := 0
	var peak := 1
	for record: Dictionary in recent:
		var net := int(record.get("net", 0))
		net_sum += net
		peak = maxi(peak, absi(net))

	var head := HBoxContainer.new()
	box.add_child(head)
	var title := PokerStyle.body_label(tr("profile_recent"), UIScale.BODY, PokerStyle.IVORY)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var sum_text := StatRow.signed(net_sum)
	head.add_child(PokerStyle.body_label(
		String(sum_text[0]), UIScale.LABEL, sum_text[1], PokerType.numeric()))

	var chart := HBoxContainer.new()
	chart.custom_minimum_size = Vector2(0, TREND_H)
	chart.add_theme_constant_override("separation", 10)
	box.add_child(chart)
	for record: Dictionary in recent:
		chart.add_child(_trend_bar(int(record.get("net", 0)), peak))

	var foot := HBoxContainer.new()
	box.add_child(foot)
	var oldest := PokerStyle.body_label(
		_short_time(int(recent[0].get("ts", 0))), UIScale.MICRO, Palette.TEXT_OFF)
	oldest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(oldest)
	foot.add_child(PokerStyle.body_label(
		_short_time(int(recent[recent.size() - 1].get("ts", 0))),
		UIScale.MICRO, Palette.TEXT_OFF))
	return panel


## 单根柱：高度 ∝ |净胜|；正=薄荷（大赢实色）、负=红 55%、零=白 10%（mockup chart 配色）
func _trend_bar(net: int, peak: int) -> Control:
	var cell := VBoxContainer.new()
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cell.add_child(spacer)

	var ratio := float(absi(net)) / float(peak)
	var height := maxf(16.0, (TREND_H - 16.0) * ratio)
	var color := Palette.hairline(0.10)
	if net > 0:
		color = Palette.MINT if ratio > 0.7 else Color(Palette.MINT, 0.45)
	elif net < 0:
		color = Color(Palette.DANGER, 0.55)
	var bar := Panel.new()
	bar.custom_minimum_size = Vector2(0, height)
	bar.add_theme_stylebox_override("panel", PokerStyle.inset(8, color))
	cell.add_child(bar)
	return cell


func _short_time(ts: int) -> String:
	var bias_seconds := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var d := Time.get_datetime_dict_from_unix_time(ts + bias_seconds)
	return "%02d-%02d" % [int(d["month"]), int(d["day"])]


## —— 分桌统计（R-13.2 + 11.2 per_level_hands/per_level_profit）——


func _build_per_level_panel() -> Control:
	var panel := GoldPanel.new()
	panel.padding = 28
	var content := _panel_content(panel, tr("stats_per_level"))
	content.add_child(_build_column_header())
	for table_def: Dictionary in GameData.tables():
		content.add_child(_make_level_row(table_def))
	return panel


func _build_column_header() -> Control:
	var header := StatRow.make("")
	header.custom_minimum_size = Vector2(0, 48)
	header.add_column(tr("session_hands"), COL_HANDS, PokerStyle.IVORY_DIM)
	header.add_column(tr("stats_total_profit"), COL_PROFIT, PokerStyle.IVORY_DIM)
	for label in header.get_children():
		(label as Control).add_theme_font_size_override(
			"font_size", UIScale.s(UIScale.CAPTION))
	return header


func _make_level_row(table_def: Dictionary) -> Control:
	var row := StatRow.make(tr(String(table_def["name_key"])))
	var hands_label := row.add_column("", COL_HANDS)
	var profit_label := row.add_column("", COL_PROFIT)
	_per_level_rows[String(table_def["id"])] = {"hands": hands_label, "profit": profit_label}
	return row


func _refresh_per_level() -> void:
	var stats: Dictionary = PlayerData.stats
	var per_level_hands: Dictionary = stats.get("per_level_hands", {})
	var per_level_profit: Dictionary = stats.get("per_level_profit", {})
	for id: String in _per_level_rows:
		var rows: Dictionary = _per_level_rows[id]
		(rows["hands"] as Label).text = str(int(per_level_hands.get(id, 0)))
		var profit := StatRow.signed(int(per_level_profit.get(id, 0)))
		var profit_label := rows["profit"] as Label
		profit_label.text = String(profit[0])
		profit_label.add_theme_color_override("font_color", profit[1])


## 面板通用内容槽：区块标题 + 金色菱形分隔。
func _panel_content(panel: GoldPanel, title_text: String) -> VBoxContainer:
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)

	var title := PokerStyle.body_label(title_text, UIScale.HEAD, PokerStyle.GOLD_BRIGHT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)
	content.add_child(PokerStyle.ornament(PageShell.CONTENT_W - 200))
	return content


func _refresh_all() -> void:
	_refresh_xp()
	_refresh_stats()
	_refresh_per_level()
