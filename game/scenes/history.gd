extends Control
## 手牌历史列表（PRD 第 8 章）：PlayerData.read_history() 逆序（最新在前）垂直滚动。
## 每行（R-8.2）：时间 / 桌型 / 我的底牌（两张小牌面）/ 牌型 / 盈亏（红绿）+「回放」（R-8.3）。

const ROW_MIN_HEIGHT := 200.0
const MINI_CARD_SIZE := Vector2(76, 106)
const SIDE_WIDTH := 330.0

var _shell: PageShell
var _list_box: VBoxContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	_shell = PageShell.make(tr("history_title"), "history")
	add_child(_shell)
	_shell.body.add_theme_constant_override("separation", 16)
	_list_box = _shell.body

	_refresh()


func _refresh() -> void:
	# read_history() 按写入顺序返回（旧→新）；列表显示最新在前（R-8.2）
	var records := PlayerData.read_history()
	records.reverse()

	for child in _list_box.get_children():
		child.queue_free()

	if records.is_empty():
		_list_box.alignment = BoxContainer.ALIGNMENT_CENTER
		_list_box.add_child(_build_empty_state())
		return

	_list_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	for record: Dictionary in records:
		_list_box.add_child(_build_row(record))


func _build_empty_state() -> Control:
	var panel := GoldPanel.new()
	panel.padding = 40

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 20)
	panel.add_child(box)

	var icon := PokerSkin.icon_rect("cards", 120)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(icon)

	var text := PokerStyle.body_label(
		tr("history_empty"), UIScale.BODY, PokerStyle.IVORY_DIM)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(text)
	return panel


func _build_row(record: Dictionary) -> Control:
	var card := ListCard.make("glass", ROW_MIN_HEIGHT)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.add_theme_constant_override("separation", 10)
	card.row.add_child(info)

	var top_line := HBoxContainer.new()
	top_line.add_theme_constant_override("separation", 12)
	info.add_child(top_line)
	top_line.add_child(PokerStyle.body_label(
		_format_time(int(record.get("ts", 0))), UIScale.CAPTION, PokerStyle.IVORY_DIM))
	top_line.add_child(PokerStyle.body_label(
		_table_name(String(record.get("table_id", ""))), UIScale.LABEL, PokerStyle.IVORY))

	var bottom_line := HBoxContainer.new()
	bottom_line.add_theme_constant_override("separation", 16)
	info.add_child(bottom_line)
	bottom_line.add_child(_build_hole_cards(record.get("hero_hole", [])))

	var rank_key := String(record.get("best_rank_key", ""))
	if rank_key != "":
		var rank := PokerStyle.body_label(tr(rank_key), UIScale.LABEL, PokerStyle.TEAL)
		rank.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		bottom_line.add_child(rank)

	card.row.add_child(_build_side(record))
	return card


## 底牌直接用牌面控件的缩小版，比 "A♠ K♥" 文本可读得多
func _build_hole_cards(codes: Array) -> Control:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	for code in codes:
		var card := PlayingCard.new()
		card.custom_minimum_size = MINI_CARD_SIZE
		card.static_display = true
		box.add_child(card)
		card.set_card(String(code))
	return box


func _build_side(record: Dictionary) -> Control:
	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(SIDE_WIDTH, 0)
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	side.add_theme_constant_override("separation", 10)

	var net := StatRow.signed(int(record.get("net", 0)))
	var net_label := PokerStyle.body_label(
		tr("history_net").format({"net": net[0]}), UIScale.HEAD, net[1],
		PokerType.numeric())
	net_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	side.add_child(net_label)

	var replay := GoldButton.make(tr("history_replay"), "green", UIScale.LABEL)
	replay.custom_minimum_size = Vector2(266, 96)
	replay.size_flags_horizontal = Control.SIZE_SHRINK_END
	replay.pressed.connect(_on_replay_pressed.bind(record))
	side.add_child(replay)
	return side


func _format_time(ts: int) -> String:
	# get_datetime_dict_from_unix_time 恒为 UTC，需加本地时区偏移（分钟）
	var bias_seconds := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var d := Time.get_datetime_dict_from_unix_time(ts + bias_seconds)
	return "%02d-%02d %02d:%02d" % [int(d["month"]), int(d["day"]), int(d["hour"]), int(d["minute"])]


func _table_name(table_id: String) -> String:
	var def := GameData.table_by_id(table_id)
	if def.is_empty():
		return table_id
	return tr(String(def.get("name_key", "")))


func _on_replay_pressed(record: Dictionary) -> void:
	AudioManager.play_sfx("button")
	SceneRouter.goto("table", {"replay": TableEngine.normalize_json_numbers(record)})
