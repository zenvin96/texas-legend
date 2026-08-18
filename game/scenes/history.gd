extends Control
## 手牌历史（mockup 07 Hand history & replayer）：三块会话统计 tile +
## 最新一手展开卡（底牌|公共牌 + 逐街回溯 + 回放 CTA）+ 紧凑行列表（整行点按回放）。
## 空态照 mockup 09：虚线牌影 + 一条主出路。

const MINI_CARD := Vector2(72, 100)
const TINY_CARD := Vector2(66, 92)
const ROW_MIN_H := 176.0
const STREET_KEYS := {
	"preflop": "hist_street_pre", "flop": "hist_street_flop",
	"turn": "hist_street_turn", "river": "hist_street_river",
}

var _shell: PageShell


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	_shell = PageShell.make(tr("history_title"), "history", "lobby", true)
	add_child(_shell)
	_shell.body.add_theme_constant_override("separation", 22)

	_refresh()


func _refresh() -> void:
	# read_history() 按写入顺序返回（旧→新）；列表显示最新在前（R-8.2）
	var records := PlayerData.read_history()
	records.reverse()

	for child in _shell.body.get_children():
		child.queue_free()

	if records.is_empty():
		_shell.body.alignment = BoxContainer.ALIGNMENT_CENTER
		_shell.body.add_child(_build_empty_state())
		return

	_shell.body.alignment = BoxContainer.ALIGNMENT_BEGIN
	_shell.header.set_subtitle(tr("hist_recent_scope").format({"n": records.size()}))
	_shell.body.add_child(_build_stat_tiles(records))
	_shell.body.add_child(_build_expanded_card(records[0]))
	for i in range(1, records.size()):
		_shell.body.add_child(_build_row(records[i]))


## —— 顶部统计 tile（mockup sessionStats：Net / Hands / 胜手率）——


func _build_stat_tiles(records: Array) -> Control:
	var net_sum := 0
	var wins := 0
	for record: Dictionary in records:
		var net := int(record.get("net", 0))
		net_sum += net
		if net > 0:
			wins += 1
	var win_rate := "%d%%" % int(round(100.0 * wins / records.size()))
	var net_text := StatRow.signed(net_sum)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	row.add_child(_stat_tile(tr("hist_stat_net"), String(net_text[0]), net_text[1]))
	row.add_child(_stat_tile(tr("hist_stat_hands"), str(records.size()), Palette.TEXT))
	row.add_child(_stat_tile(tr("hist_stat_winrate"), win_rate, Palette.TEXT))
	return row


func _stat_tile(caption: String, value: String, color: Color) -> Control:
	var tile := PanelContainer.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box: StyleBox = PokerStyle.glass(Palette.RADIUS_ROW - 4, Color(1, 1, 1, 0.06))
	box.content_margin_left = 32
	box.content_margin_right = 32
	box.content_margin_top = 26
	box.content_margin_bottom = 26
	tile.add_theme_stylebox_override("panel", box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	tile.add_child(col)
	col.add_child(PokerStyle.overline_label(caption))
	col.add_child(PokerStyle.body_label(value, UIScale.MONEY, color, PokerType.numeric()))
	return tile


## —— 最新一手展开卡（mockup：金发丝边 + 逐街回溯 + 回放 CTA）——


func _build_expanded_card(record: Dictionary) -> Control:
	var panel := PanelContainer.new()
	var box: StyleBox = PokerStyle.glass(
		Palette.RADIUS_ROW + 8, Color(Palette.GOLD, 0.22), Palette.HAIRLINE_W,
		Color("#101822"))
	box.set_content_margin_all(38)
	panel.add_theme_stylebox_override("panel", box)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 20)
	panel.add_child(vbox)

	# 头行：#手号 · 桌名 / 时间 —— 右侧盈亏
	var head := HBoxContainer.new()
	vbox.add_child(head)
	var head_info := VBoxContainer.new()
	head_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_info.add_theme_constant_override("separation", 4)
	head.add_child(head_info)
	head_info.add_child(PokerStyle.body_label(
		"#%d · %s" % [int(record.get("hand_id", 0)), _table_name(String(record.get("table_id", "")))],
		UIScale.LABEL, PokerStyle.IVORY))
	head_info.add_child(PokerStyle.body_label(
		_format_time(int(record.get("ts", 0))), UIScale.CAPTION, PokerStyle.IVORY_DIM))
	var net := StatRow.signed(int(record.get("net", 0)))
	var net_label := PokerStyle.body_label(
		String(net[0]), UIScale.MONEY, net[1], PokerType.numeric())
	net_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(net_label)

	# 牌行：底牌 | 竖分隔 | 公共牌 —— 右侧牌型标签
	var cards_row := HBoxContainer.new()
	cards_row.add_theme_constant_override("separation", 18)
	vbox.add_child(cards_row)
	cards_row.add_child(_cards_box(record.get("hero_hole", []), MINI_CARD))
	var board: Array = record.get("board", [])
	if not board.is_empty():
		var sep := Panel.new()
		sep.custom_minimum_size = Vector2(3, 80)
		sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sep.add_theme_stylebox_override("panel", PokerStyle.divider())
		cards_row.add_child(sep)
		cards_row.add_child(_cards_box(board, MINI_CARD))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards_row.add_child(spacer)
	var rank_key := String(record.get("best_rank_key", ""))
	if rank_key != "":
		var rank := PokerStyle.body_label(tr(rank_key), UIScale.CAPTION, PokerStyle.GOLD_BRIGHT)
		rank.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cards_row.add_child(rank)

	# 逐街回溯（旧档没有 street_actions 就不画）
	var trace := _street_trace(record)
	if not trace.is_empty():
		var trace_box := VBoxContainer.new()
		trace_box.add_theme_constant_override("separation", 10)
		vbox.add_child(trace_box)
		for line: Dictionary in trace:
			trace_box.add_child(_trace_row(line))

	var replay := _gold_tint_button("▶  %s" % tr("history_replay"))
	replay.pressed.connect(_on_replay_pressed.bind(record))
	vbox.add_child(replay)
	return panel


func _trace_row(line: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var street := PokerStyle.overline_label(String(line["street"]))
	street.custom_minimum_size = Vector2(120, 0)
	row.add_child(street)
	var text := PokerStyle.body_label(
		String(line["text"]), UIScale.CAPTION, PokerStyle.IVORY_DIM)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(text)
	row.add_child(PokerStyle.body_label(
		GameData.format_chips(int(line["pot"])), UIScale.CAPTION,
		PokerStyle.GOLD_BRIGHT, PokerType.numeric()))
	return row


## 逐街聚合 street_actions（[street, seat, action, bet_to, paid]）→
## [{street: 本地化街名, text: 行动串, pot: 街末底池}]
func _street_trace(record: Dictionary) -> Array:
	var street_actions: Array = record.get("street_actions", [])
	if street_actions.is_empty():
		return []
	var names := {}
	for s: Dictionary in record.get("seats", []):
		names[int(s["seat"])] = String(s.get("name", "?"))
	var hero := int(record.get("hero_seat", 0))
	# 盲注不产生 ACTION_TAKEN，起始底池 = SB + BB（本产品无 ante）
	var pot := int(record.get("sb", 0)) + int(record.get("bb", 0))

	var order: Array = []
	var by_street := {}
	for a: Array in street_actions:
		var street := String(a[0])
		var seat := int(a[1])
		var act := String(a[2])
		var bet_to := int(a[3])
		pot += int(a[4])
		if not by_street.has(street):
			by_street[street] = {"parts": [], "pot": pot}
			order.append(street)
		var who: String = tr("hist_you") if seat == hero else String(names.get(seat, "?"))
		var entry: Dictionary = by_street[street]
		entry["parts"].append("%s %s" % [who, _action_word(act, bet_to)])
		entry["pot"] = pot

	var lines: Array = []
	for street: String in order:
		var entry: Dictionary = by_street[street]
		lines.append({
			"street": tr(String(STREET_KEYS.get(street, street))),
			"text": " · ".join(PackedStringArray(entry["parts"])),
			"pot": entry["pot"],
		})
	return lines


func _action_word(action: String, bet_to: int) -> String:
	match action:
		"fold":
			return tr("act_fold")
		"check":
			return tr("act_check")
		"call":
			return tr("act_call")
		"bet":
			return "%s %s" % [tr("act_bet"), GameData.format_chips(bet_to)]
		"raise":
			return "%s %s" % [tr("act_raise"), GameData.format_chips(bet_to)]
	return action


## 金点染 CTA（mockup Replay hand：金 12% 底 + 金 30% 边 + 金字）
func _gold_tint_button(text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(0, 127)
	btn.add_theme_font_override("font", PokerType.strong())
	btn.add_theme_font_size_override("font_size", UIScale.s(UIScale.BODY))
	for state: Array in [
		["normal", 0.12], ["hover", 0.18], ["pressed", 0.08], ["focus", 0.12], ["disabled", 0.05],
	]:
		btn.add_theme_stylebox_override(String(state[0]), PokerStyle.glass(
			Palette.RADIUS_BUTTON - 8, Color(Palette.GOLD, 0.30), Palette.HAIRLINE_W,
			Color(Palette.GOLD, float(state[1]))))
	for color_key: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(color_key, PokerStyle.GOLD_BRIGHT)
	return btn


## —— 紧凑行（整行点按 = 回放）——


func _build_row(record: Dictionary) -> Control:
	var card := ListCard.make("glass", ROW_MIN_H)
	card.set_leading(_cards_box(record.get("hero_hole", []), TINY_CARD), 150.0)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.add_theme_constant_override("separation", 6)
	card.row.add_child(info)

	info.add_child(PokerStyle.body_label(_result_text(record), UIScale.BODY, PokerStyle.IVORY))
	var meta := "%s · %s" % [
		_format_time(int(record.get("ts", 0))),
		_table_name(String(record.get("table_id", ""))),
	]
	var rank_key := String(record.get("best_rank_key", ""))
	if rank_key != "":
		meta = "%s · %s" % [tr(rank_key), meta]
	info.add_child(PokerStyle.body_label(meta, UIScale.CAPTION, PokerStyle.IVORY_DIM))

	var net := StatRow.signed(int(record.get("net", 0)))
	var net_label := PokerStyle.body_label(
		String(net[0]), UIScale.BODY, net[1], PokerType.numeric())
	net_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	card.row.add_child(net_label)

	var tap := Button.new()
	tap.flat = true
	PokerStyle.apply_button(tap, "plain")
	card.add_child(tap)
	tap.pressed.connect(_on_replay_pressed.bind(record))
	return card


func _result_text(record: Dictionary) -> String:
	var net := int(record.get("net", 0))
	var showdown := bool(record.get("showdown", false))
	# 弃牌优先判：不贴盲注位弃牌 net 恰好是 0，不能报成「无盈亏」
	var hero := int(record.get("hero_seat", 0))
	for a: Array in record.get("street_actions", []):
		if int(a[1]) == hero and String(a[2]) == "fold":
			return tr("hist_result_fold")
	if net > 0:
		return tr("hist_result_won_sd") if showdown else tr("hist_result_won")
	if net < 0:
		return tr("hist_result_lost_sd") if showdown else tr("hist_result_lost")
	return tr("hist_result_even")


## —— 空态（mockup 09：虚线牌影 + 一条主出路）——


func _build_empty_state() -> Control:
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 40)

	# 三张空牌影：低透明发丝框，左右微旋
	var ghosts := Control.new()
	ghosts.custom_minimum_size = Vector2(0, 240)
	box.add_child(ghosts)
	var card_size := Vector2(122, 172)
	var center_x := (PageShell.CONTENT_W - PageShell.SCROLLBAR_W) / 2.0
	for entry: Array in [[-140.0, -8.0], [0.0, 0.0], [140.0, 8.0]]:
		var ghost := Panel.new()
		ghost.size = card_size
		ghost.position = Vector2(center_x + float(entry[0]) - card_size.x / 2.0, 30)
		ghost.rotation_degrees = float(entry[1])
		ghost.pivot_offset = card_size / 2.0
		var ghost_box := StyleBoxFlat.new()
		ghost_box.bg_color = Color(1, 1, 1, 0.02)
		ghost_box.border_color = Color(1, 1, 1, 0.10)
		ghost_box.set_border_width_all(Palette.HAIRLINE_W)
		ghost_box.set_corner_radius_all(22)
		ghost_box.anti_aliasing = true
		ghost.add_theme_stylebox_override("panel", ghost_box)
		ghosts.add_child(ghost)

	var title := PokerStyle.body_label(tr("hist_empty_title"), UIScale.TITLE, PokerStyle.IVORY)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var text := PokerStyle.body_label(
		tr("history_empty"), UIScale.LABEL, PokerStyle.IVORY_DIM)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(text)

	var cta := GoldButton.make(tr("hist_find_table"), "gold", UIScale.HEAD)
	cta.custom_minimum_size = Vector2(560, Palette.ACTION_BUTTON_H)
	cta.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cta.pressed.connect(func() -> void: SceneRouter.goto("lobby"))
	box.add_child(cta)
	return box


## —— 共用小件 ——


func _cards_box(codes: Array, size: Vector2) -> Control:
	var box := HBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_theme_constant_override("separation", 8)
	for code in codes:
		var card := PlayingCard.new()
		card.custom_minimum_size = size
		card.static_display = true
		box.add_child(card)
		card.set_card(String(code))
	return box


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
