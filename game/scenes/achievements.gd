extends Control
## 成就页（PRD 6.2 / R-6.2.3 / R-6.2.4）：GameData.achievements() 全列表垂直滚动。
## 每行：名称 + 奖励（金币+XP）+ 解锁状态（已解锁翡翠卡 ✓ / 未解锁玻璃卡压暗）；
## counter 型触发额外显示 current/threshold 进度条与文字（tr("ach_progress")）。

const ROW_MIN_HEIGHT := 172.0
const ICON_BOX := 56.0
## 未解锁行整体压暗，不再维护第二套配色常量
const LOCKED_MODULATE := Color(1, 1, 1, 0.72)

var _shell: PageShell
var _list_box: VBoxContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	_shell = PageShell.make(tr("ach_title"), "achievements", "lobby", true)
	add_child(_shell)
	_shell.body.add_theme_constant_override("separation", 18)
	_list_box = _shell.body

	_refresh()
	PlayerData.achievement_unlocked.connect(_on_achievement_unlocked)
	PlayerData.stats_changed.connect(_on_stats_changed)
	PlayerData.balance_changed.connect(_on_balance_changed)


func _refresh() -> void:
	var defs := GameData.achievements()
	var unlocked_count := 0
	for def: Dictionary in defs:
		if PlayerData.unlocked_achievements.has(String(def["id"])):
			unlocked_count += 1
	_shell.header.set_subtitle(
		tr("ach_progress").format({"current": unlocked_count, "total": defs.size()}))

	for child in _list_box.get_children():
		child.queue_free()
	for def: Dictionary in defs:
		_list_box.add_child(_build_row(def))


func _build_row(def: Dictionary) -> Control:
	var unlocked := PlayerData.unlocked_achievements.has(String(def["id"]))

	var card := ListCard.make("emerald" if unlocked else "glass", ROW_MIN_HEIGHT)
	if not unlocked:
		card.modulate = LOCKED_MODULATE
	card.set_leading(
		PokerSkin.icon_rect("check" if unlocked else "lock", ICON_BOX, unlocked))

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.add_theme_constant_override("separation", 8)
	card.row.add_child(info)

	info.add_child(PokerStyle.body_label(
		tr(String(def["name_key"])), UIScale.BODY,
		PokerStyle.GOLD_BRIGHT if unlocked else PokerStyle.IVORY,
		PokerType.strong()))
	info.add_child(_build_reward_line(def, unlocked))

	if String(def["trigger"]) == "counter" and not unlocked:
		info.add_child(_build_progress(def))

	return card


## 奖励行：金币与 XP 用图标而不是 emoji（💰⭐ 在 iOS 与桌面渲染不一致）
func _build_reward_line(def: Dictionary, unlocked: bool) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var color := PokerStyle.GOLD if unlocked else PokerStyle.IVORY_DIM

	row.add_child(PokerSkin.ornament_rect("poker_chip_256", Vector2(40, 40)))
	row.add_child(PokerStyle.body_label(
		GameData.format_chips(int(def.get("reward_coins", 0))),
		UIScale.LABEL, color, PokerType.numeric()))

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(18, 0)
	row.add_child(gap)

	row.add_child(PokerSkin.icon_rect("trophy", 40))
	row.add_child(PokerStyle.body_label(
		"+%d" % int(def.get("reward_xp", 0)), UIScale.LABEL, color, PokerType.numeric()))
	return row


## counter 型成就：进度条比一行「3/10」直观得多
func _build_progress(def: Dictionary) -> Control:
	var threshold := maxi(1, int(def["threshold"]))
	var current := mini(int(PlayerData.stats.get(String(def["counter"]), 0)), threshold)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)

	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 18)
	bar.show_percentage = false
	bar.min_value = 0
	bar.max_value = threshold
	bar.value = current
	box.add_child(bar)

	box.add_child(PokerStyle.body_label(
		tr("ach_progress").format({"current": current, "total": threshold}),
		UIScale.CAPTION, PokerStyle.TEAL, PokerType.numeric()))
	return box


func _on_achievement_unlocked(_id: String, _definition: Dictionary) -> void:
	_refresh()


func _on_stats_changed() -> void:
	_refresh()


func _on_balance_changed(_new_balance: int) -> void:
	_refresh()
