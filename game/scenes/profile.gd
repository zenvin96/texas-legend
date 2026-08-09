extends Control
## 个人资料页（PRD 7.1 / R-13.2）：头像昵称、等级 XP、统计面板、分桌统计。
## 纯展示 + 昵称编辑；数据只读自 PlayerData（11.2 统计计数器）。
## 骨架走 PageShell，卡片/行走 GoldPanel + StatRow。

const AVATAR_SIZE := 220.0
const RING_OVERHANG := 18.0
const MIN_TOUCH := 88.0
## 分桌统计两列的定宽
const COL_HANDS := 180.0
const COL_PROFIT := 270.0

var _nickname_edit: LineEdit
var _level_label: Label
var _xp_bar: ProgressBar
var _xp_text_label: Label
var _stats_rows: Dictionary = {}  # stat_key -> StatRow
var _per_level_rows: Dictionary = {}  # table id -> {hands: Label, profit: Label}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var shell := PageShell.make(tr("profile_title"), "profile")
	add_child(shell)
	shell.body.add_child(_build_identity_panel())
	shell.body.add_child(_build_stats_panel())
	shell.body.add_child(_build_per_level_panel())

	_refresh_all()

	PlayerData.stats_changed.connect(_refresh_all)
	PlayerData.xp_changed.connect(func(_xp: int, _level: int) -> void: _refresh_xp())


## —— 身份卡：头像 + 昵称 + 等级 XP ——


func _build_identity_panel() -> Control:
	var panel := GoldPanel.new()
	panel.padding = 28

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	panel.add_child(box)

	box.add_child(_build_avatar())
	box.add_child(_build_nickname())
	box.add_child(_build_level_block())
	return panel


func _build_avatar() -> Control:
	var center := CenterContainer.new()

	var frame := Control.new()
	var box := AVATAR_SIZE + RING_OVERHANG
	frame.custom_minimum_size = Vector2(box, box)
	center.add_child(frame)

	var disc := Panel.new()
	disc.position = Vector2(RING_OVERHANG / 2.0, RING_OVERHANG / 2.0)
	disc.size = Vector2(AVATAR_SIZE, AVATAR_SIZE)
	disc.add_theme_stylebox_override("panel", _avatar_box())
	frame.add_child(disc)

	# 写实头像已带圆形 alpha 遮罩（tools/gen_art_assets.py 后处理），直接铺即可；
	# 缺图时退回商店定义里的 emoji（PokerSkin.avatar 对非 avatar_* id 返回 null）
	var avatar_id := String(PlayerData.equipped.get("avatar", "avatar_01"))
	var art := PokerSkin.avatar(avatar_id)
	if art != null:
		var rect := TextureRect.new()
		rect.texture = art
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		disc.add_child(rect)
	else:
		var item := GameData.shop_item(avatar_id)
		var emoji := Label.new()
		emoji.text = String(item.get("icon", "🙂"))
		emoji.set_anchors_preset(Control.PRESET_FULL_RECT)
		emoji.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		emoji.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		emoji.add_theme_font_size_override("font_size", UIScale.s(120))
		disc.add_child(emoji)

	# 金色雕花头像环压在外圈（纯装饰，与牌桌席位同款）
	var ring := PokerSkin.ornament_rect("avatar_ring_256", Vector2(box, box))
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.add_child(ring)

	return center


func _avatar_box() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(PokerStyle.EMERALD_DEEP, 0.95)
	sb.set_corner_radius_all(int(AVATAR_SIZE / 2.0))
	sb.shadow_color = PokerStyle.SHADOW
	sb.shadow_size = 8
	sb.anti_aliasing = true
	return sb


func _build_nickname() -> Control:
	var center := CenterContainer.new()
	_nickname_edit = LineEdit.new()
	_nickname_edit.text = PlayerData.nickname
	_nickname_edit.placeholder_text = tr("profile_nickname")
	_nickname_edit.max_length = 20
	_nickname_edit.custom_minimum_size = Vector2(460, MIN_TOUCH)
	_nickname_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nickname_edit.add_theme_font_override("font", PokerType.strong())
	_nickname_edit.add_theme_font_size_override("font_size", UIScale.s(UIScale.BODY))
	_nickname_edit.text_submitted.connect(func(_t: String) -> void:
		_commit_nickname(_nickname_edit.text)
		_nickname_edit.release_focus())
	_nickname_edit.focus_exited.connect(func() -> void: _commit_nickname(_nickname_edit.text))
	center.add_child(_nickname_edit)
	return center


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
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 12)
	head.add_child(PokerSkin.icon_rect("trophy", 48))
	_level_label = PokerStyle.body_label(
		"", UIScale.HEAD, PokerStyle.GOLD_BRIGHT, PokerType.numeric())
	head.add_child(_level_label)
	box.add_child(head)

	# 底槽与填充由 poker_theme.tres 提供，这里不再覆盖 stylebox
	_xp_bar = ProgressBar.new()
	_xp_bar.custom_minimum_size = Vector2(0, 28)
	_xp_bar.show_percentage = false
	box.add_child(_xp_bar)

	_xp_text_label = PokerStyle.body_label(
		"", UIScale.CAPTION, PokerStyle.IVORY_DIM, PokerType.numeric())
	_xp_text_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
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
	var panel := GoldPanel.new()
	panel.padding = 28
	var content := _panel_content(panel, tr("profile_stats"))

	var keys := [
		"stats_hands_played", "stats_win_rate", "stats_showdown_rate",
		"stats_total_profit", "stats_biggest_pot", "stats_best_hand", "stats_win_streak",
	]
	for key: String in keys:
		var row := StatRow.make(tr(key), "-")
		_stats_rows[key] = row
		content.add_child(row)

	return panel


func _refresh_stats() -> void:
	var stats: Dictionary = PlayerData.stats
	var hands_played := int(stats.get("hands_played", 0))
	var best_hand_rank := int(stats.get("best_hand_rank", 0))

	(_stats_rows["stats_hands_played"] as StatRow).set_value(str(hands_played))
	(_stats_rows["stats_win_rate"] as StatRow).set_value(
		_percent_text(int(stats.get("hands_won", 0)), hands_played))
	(_stats_rows["stats_showdown_rate"] as StatRow).set_value(_percent_text(
		int(stats.get("showdowns_won", 0)), int(stats.get("showdowns_seen", 0))))

	var profit := StatRow.signed(int(stats.get("total_profit", 0)))
	(_stats_rows["stats_total_profit"] as StatRow).set_value(profit[0], profit[1])

	(_stats_rows["stats_biggest_pot"] as StatRow).set_value(
		GameData.format_chips(int(stats.get("biggest_pot_won", 0))))
	(_stats_rows["stats_best_hand"] as StatRow).set_value(
		tr(HandRank.NAME_KEYS[best_hand_rank]) if best_hand_rank > 0 else "-")
	(_stats_rows["stats_win_streak"] as StatRow).set_value(
		str(int(stats.get("max_win_streak", 0))))


func _percent_text(part: int, total: int) -> String:
	if total <= 0:
		return "-"
	return "%d%%" % int(round(100.0 * part / total))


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
