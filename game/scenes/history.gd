extends Control
## 手牌历史列表（PRD 第 8 章）：PlayerData.read_history() 逆序（最新在前）垂直滚动。
## 每行（R-8.2）：时间 / 桌型 / 我的底牌 / 盈亏（红绿）/ 最终牌型；点击「回放」进牌桌重演（R-8.3）。

const ROW_HEIGHT := 200.0
const ROW_SPACING := 16.0
const CONTENT_WIDTH := 1040.0

const COLOR_BG := Color(0.13, 0.14, 0.17, 1.0)
const COLOR_BORDER := Color(0.24, 0.25, 0.29, 1.0)
const COLOR_TIME := Color(0.6, 0.62, 0.66)
const COLOR_TABLE := Color(0.85, 0.85, 0.9)
const COLOR_HOLE := Color(1.0, 0.95, 0.8)
const COLOR_RANK := Color(0.7, 0.85, 0.95)
const COLOR_WIN := Color(0.45, 0.85, 0.5)
const COLOR_LOSS := Color(0.92, 0.4, 0.4)

var _title_label: Label
var _empty_label: Label
var _list_box: VBoxContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_build_top_bar()
	_build_list()
	_refresh()


func _build_background() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.07, 0.08, 0.1, 1.0)
	add_child(bg)


func _build_top_bar() -> void:
	var safe_top := PokerStyle.safe_top()

	var back := Button.new()
	back.text = "‹ %s" % tr("common_back")
	back.position = Vector2(20, 36 + safe_top)
	back.custom_minimum_size = Vector2(250, 96)
	back.add_theme_font_size_override("font_size", UIScale.s(UIScale.BODY))
	back.pressed.connect(_on_back_pressed)
	add_child(back)

	_title_label = Label.new()
	_title_label.text = tr("history_title")
	_title_label.position = Vector2(0, 40 + safe_top)
	_title_label.size = Vector2(1080, 100)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	PokerType.apply(_title_label, PokerType.title())
	_title_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.TITLE))
	_title_label.add_theme_color_override("font_color", Color(1, 1, 1))
	add_child(_title_label)


func _build_list() -> void:
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(20, 216)
	scroll.size = Vector2(CONTENT_WIDTH, 2340 - 216 - 40)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.custom_minimum_size = Vector2(CONTENT_WIDTH, 0)
	_list_box.add_theme_constant_override("separation", int(ROW_SPACING))
	scroll.add_child(_list_box)

	_empty_label = Label.new()
	_empty_label.text = tr("history_empty")
	_empty_label.position = Vector2(20, 900)
	_empty_label.size = Vector2(CONTENT_WIDTH, 80)
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.BODY))
	_empty_label.add_theme_color_override("font_color", COLOR_TIME)
	_empty_label.visible = false
	add_child(_empty_label)


func _refresh() -> void:
	# read_history() 按写入顺序返回（旧→新）；列表显示最新在前（R-8.2）
	var records := PlayerData.read_history()
	records.reverse()

	for child in _list_box.get_children():
		child.queue_free()

	var has_records := not records.is_empty()
	_empty_label.visible = not has_records
	_list_box.get_parent().visible = has_records
	for record: Dictionary in records:
		_list_box.add_child(_build_row(record))


func _build_row(record: Dictionary) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(CONTENT_WIDTH, ROW_HEIGHT)
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_BG
	style.border_color = COLOR_BORDER
	style.set_border_width_all(2)
	style.set_corner_radius_all(14)
	style.content_margin_left = 20
	style.content_margin_right = 20
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", style)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	panel.add_child(row)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 6)
	row.add_child(info)

	var top_line := HBoxContainer.new()
	top_line.add_theme_constant_override("separation", 12)
	info.add_child(top_line)

	var time_label := Label.new()
	time_label.text = _format_time(int(record.get("ts", 0)))
	time_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.CAPTION))
	time_label.add_theme_color_override("font_color", COLOR_TIME)
	top_line.add_child(time_label)

	var table_label := Label.new()
	table_label.text = _table_name(String(record.get("table_id", "")))
	table_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.LABEL))
	table_label.add_theme_color_override("font_color", COLOR_TABLE)
	top_line.add_child(table_label)

	var bottom_line := HBoxContainer.new()
	bottom_line.add_theme_constant_override("separation", 16)
	info.add_child(bottom_line)

	var hole_label := Label.new()
	hole_label.text = _format_hole(record.get("hero_hole", []))
	PokerType.apply(hole_label, PokerType.numeric())
	hole_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.HEAD))
	hole_label.add_theme_color_override("font_color", COLOR_HOLE)
	bottom_line.add_child(hole_label)

	var rank_key := String(record.get("best_rank_key", ""))
	if rank_key != "":
		var rank_label := Label.new()
		rank_label.text = tr(rank_key)
		rank_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.LABEL))
		rank_label.add_theme_color_override("font_color", COLOR_RANK)
		bottom_line.add_child(rank_label)

	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(330, 0)
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	side.add_theme_constant_override("separation", 8)
	row.add_child(side)

	var net := int(record.get("net", 0))
	var net_label := Label.new()
	net_label.text = tr("history_net").format({"net": _format_net(net)})
	net_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	PokerType.apply(net_label, PokerType.numeric())
	net_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.BODY))
	net_label.add_theme_color_override("font_color", COLOR_WIN if net >= 0 else COLOR_LOSS)
	side.add_child(net_label)

	var replay_btn := Button.new()
	replay_btn.text = tr("history_replay")
	replay_btn.custom_minimum_size = Vector2(266, 96)
	replay_btn.add_theme_font_size_override("font_size", UIScale.s(UIScale.LABEL))
	replay_btn.pressed.connect(_on_replay_pressed.bind(record))
	side.add_child(replay_btn)

	return panel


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


func _format_hole(codes: Array) -> String:
	var parts: Array[String] = []
	for c in codes:
		parts.append(Card.from_code(String(c)).display())
	return " ".join(parts)


func _format_net(net: int) -> String:
	var text := GameData.format_chips(net)
	return ("+" + text) if net > 0 else text


func _on_replay_pressed(record: Dictionary) -> void:
	AudioManager.play_sfx("button")
	SceneRouter.goto("table", {"replay": TableEngine.normalize_json_numbers(record)})


func _on_back_pressed() -> void:
	AudioManager.play_sfx("button")
	SceneRouter.goto("lobby")
