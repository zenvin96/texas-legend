extends Control
## 本地个人纪录榜（R-6.3.1）：最高资产/最大单池/最长连胜/总盈利 + 各牌型获胜分布。
## 数据全部来自 PlayerData.stats（第 13 章本地统计计数器），不接网络。

const CARD_MIN_HEIGHT := 210.0
const ROW_MIN_HEIGHT := 116.0
const ICON_BOX := 52.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var shell := PageShell.make(tr("leaderboard_title"), "leaderboard")
	add_child(shell)
	shell.body.add_theme_constant_override("separation", 32)
	shell.body.add_child(_build_stat_grid())
	shell.body.add_child(_build_hand_type_section())


## —— 四项核心纪录（R-6.3.1）——


func _build_stat_grid() -> Control:
	var stats: Dictionary = PlayerData.stats
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 20)

	var profit := StatRow.signed(int(stats.get("total_profit", 0)))

	grid.add_child(_build_stat_card(
		"leaderboard_top_balance", "chip",
		GameData.format_chips(int(stats.get("peak_balance", 0))), PokerStyle.GOLD_BRIGHT))
	grid.add_child(_build_stat_card(
		"leaderboard_biggest_pot", "trophy",
		GameData.format_chips(int(stats.get("biggest_pot_won", 0))), PokerStyle.GOLD_BRIGHT))
	grid.add_child(_build_stat_card(
		"leaderboard_longest_streak", "spade",
		str(int(stats.get("max_win_streak", 0))), PokerStyle.TEAL))
	grid.add_child(_build_stat_card(
		"leaderboard_total_profit", "diamond", String(profit[0]), profit[1]))
	return grid


func _build_stat_card(
	title_key: String, icon: String, value_text: String, value_color: Color
) -> Control:
	var card := ListCard.make("emerald", CARD_MIN_HEIGHT)
	card.row.alignment = BoxContainer.ALIGNMENT_CENTER

	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_theme_constant_override("separation", 8)
	card.row.add_child(box)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.add_child(PokerSkin.icon_rect(icon, ICON_BOX))
	var title := PokerStyle.body_label(tr(title_key), UIScale.CAPTION, PokerStyle.IVORY_DIM)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	box.add_child(head)

	box.add_child(PokerStyle.body_label(
		value_text, UIScale.HERO, value_color, PokerType.numeric()))
	return card


## —— 牌型获胜分布（R-6.3.1：各牌型最佳时刻，以获胜次数呈现）——


func _build_hand_type_section() -> Control:
	var section := VBoxContainer.new()
	section.add_theme_constant_override("separation", 16)

	var title := PokerStyle.body_label(
		tr("leaderboard_hand_types"), UIScale.HEAD, PokerStyle.GOLD_BRIGHT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	section.add_child(title)
	section.add_child(PokerStyle.ornament(PageShell.CONTENT_W - 200))

	var counts: Dictionary = PlayerData.stats.get("hand_type_counts", {})
	var peak := 1
	for category in HandRank.NAME_KEYS:
		peak = maxi(peak, int(counts.get(str(category), 0)))

	var any := false
	for category in HandRank.NAME_KEYS:
		var count := int(counts.get(str(category), 0))
		if count <= 0:
			continue
		any = true
		section.add_child(
			_build_hand_type_row(String(HandRank.NAME_KEYS[category]), count, peak))

	if not any:
		var empty := PokerStyle.body_label(
			tr("leaderboard_hand_types_empty"), UIScale.BODY, PokerStyle.IVORY_DIM)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		section.add_child(empty)

	return section


## 次数之外再画一条相对占比条：一串「× 3」看不出谁多谁少。
func _build_hand_type_row(name_key: String, count: int, peak: int) -> Control:
	var card := ListCard.make("glass", ROW_MIN_HEIGHT)

	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_theme_constant_override("separation", 8)
	card.row.add_child(box)

	var line := HBoxContainer.new()
	box.add_child(line)
	var name_label := PokerStyle.body_label(tr(name_key), UIScale.BODY, PokerStyle.IVORY)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(name_label)
	line.add_child(PokerStyle.body_label(
		"× %d" % count, UIScale.BODY, PokerStyle.TEAL, PokerType.numeric()))

	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 14)
	bar.show_percentage = false
	bar.min_value = 0
	bar.max_value = peak
	bar.value = count
	box.add_child(bar)

	return card
