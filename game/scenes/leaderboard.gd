extends Control
## 本地个人纪录榜（R-6.3.1）：最高资产/最大单池/最长连胜/总盈利 + 各牌型获胜分布。
## 数据全部来自 PlayerData.stats（第 13 章本地统计计数器），不接网络。

const CARD_BG := Color(0.13, 0.16, 0.21)
const GOLD := Color(1.0, 0.9, 0.5)
const PROFIT_UP := Color(0.35, 0.85, 0.45)
const PROFIT_DOWN := Color(0.95, 0.35, 0.35)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_build_top_bar()
	_build_content()


func _build_background() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.07, 0.09, 0.13)
	add_child(bg)


func _safe_area_top() -> float:
	return PokerStyle.safe_top()


func _build_top_bar() -> void:
	var safe_top := _safe_area_top()
	var bar := HBoxContainer.new()
	bar.position = Vector2(20, 16 + safe_top)
	bar.size = Vector2(1040, 120)
	add_child(bar)

	var back := Button.new()
	back.text = "‹ %s" % tr("common_back")
	back.custom_minimum_size = Vector2(250, 96)
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back.add_theme_font_size_override("font_size", UIScale.s(UIScale.BODY))
	back.pressed.connect(_on_back_pressed)
	bar.add_child(back)

	var title := Label.new()
	title.text = tr("leaderboard_title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	PokerType.apply(title, PokerType.title())
	title.add_theme_font_size_override("font_size", UIScale.s(UIScale.TITLE))
	bar.add_child(title)

	# 与返回按钮等宽的占位，使标题真正居中（R-7 通用页头布局）
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(250, 96)
	bar.add_child(spacer)


func _on_back_pressed() -> void:
	SceneRouter.goto("lobby")


func _build_content() -> void:
	var safe_top := _safe_area_top()
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.offset_top = 160 + safe_top
	scroll.offset_bottom = -24
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 40)
	margin.add_theme_constant_override("margin_right", 40)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 40)
	scroll.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 32)
	margin.add_child(vbox)

	_build_stat_grid(vbox)
	_build_hand_type_section(vbox)


## —— 四项核心纪录（R-6.3.1）——
func _build_stat_grid(parent: VBoxContainer) -> void:
	var stats: Dictionary = PlayerData.stats
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 20)
	parent.add_child(grid)

	var profit := int(stats.get("total_profit", 0))
	var profit_text := ("+" if profit >= 0 else "") + GameData.format_chips(profit)
	var profit_color := PROFIT_UP if profit >= 0 else PROFIT_DOWN

	grid.add_child(_build_stat_card(
		"leaderboard_top_balance",
		GameData.format_chips(int(stats.get("peak_balance", 0))),
		GOLD))
	grid.add_child(_build_stat_card(
		"leaderboard_biggest_pot",
		GameData.format_chips(int(stats.get("biggest_pot_won", 0))),
		GOLD))
	grid.add_child(_build_stat_card(
		"leaderboard_longest_streak",
		str(int(stats.get("max_win_streak", 0))),
		Color(0.6, 0.85, 1.0)))
	grid.add_child(_build_stat_card("leaderboard_total_profit", profit_text, profit_color))


func _build_stat_card(title_key: String, value_text: String, value_color: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(0, 200)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _card_style())

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = tr(title_key)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_size_override("font_size", UIScale.s(UIScale.LABEL))
	title.add_theme_color_override("font_color", Color(0.75, 0.78, 0.85))
	vbox.add_child(title)

	var value := Label.new()
	value.text = value_text
	PokerType.apply(value, PokerType.numeric())
	value.add_theme_font_size_override("font_size", UIScale.s(UIScale.HERO))
	value.add_theme_color_override("font_color", value_color)
	vbox.add_child(value)

	return panel


## —— 牌型获胜分布（R-6.3.1：各牌型最佳时刻，以获胜次数呈现）——
func _build_hand_type_section(parent: VBoxContainer) -> void:
	var section := VBoxContainer.new()
	section.add_theme_constant_override("separation", 16)
	parent.add_child(section)

	var title := Label.new()
	title.text = tr("leaderboard_hand_types")
	PokerType.apply(title, PokerType.title())
	title.add_theme_font_size_override("font_size", UIScale.s(UIScale.HEAD))
	title.add_theme_color_override("font_color", GOLD)
	section.add_child(title)

	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 14)
	section.add_child(list)

	var counts: Dictionary = PlayerData.stats.get("hand_type_counts", {})
	for category in HandRank.NAME_KEYS:
		var count := int(counts.get(str(category), 0))
		if count <= 0:
			continue
		list.add_child(_build_hand_type_row(String(HandRank.NAME_KEYS[category]), count))


func _build_hand_type_row(name_key: String, count: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(0, 116)
	panel.add_theme_stylebox_override("panel", _card_style())

	var row := HBoxContainer.new()
	panel.add_child(row)

	var name_label := Label.new()
	name_label.text = tr(name_key)
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.BODY))
	row.add_child(name_label)

	var count_label := Label.new()
	count_label.text = "× %d" % count
	count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	PokerType.apply(count_label, PokerType.numeric())
	count_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.BODY))
	count_label.add_theme_color_override("font_color", Color(0.7, 0.9, 1.0))
	row.add_child(count_label)

	return panel


func _card_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = CARD_BG
	style.corner_radius_top_left = 16
	style.corner_radius_top_right = 16
	style.corner_radius_bottom_left = 16
	style.corner_radius_bottom_right = 16
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 16
	style.content_margin_bottom = 16
	return style
