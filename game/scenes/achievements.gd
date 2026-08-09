extends Control
## 成就页（PRD 6.2 / R-6.2.3 / R-6.2.4）：GameData.achievements() 全列表垂直滚动。
## 每行：名称 + 奖励（金币+XP）+ 解锁状态（已解锁高亮 ✓ / 未解锁灰）；
## counter 型触发额外显示 current/threshold 进度（tr("ach_progress")）。

const ROW_HEIGHT := 172.0
const ROW_SPACING := 18.0
const CONTENT_WIDTH := 1040.0

const COLOR_UNLOCKED_BG := Color(0.28, 0.22, 0.06, 1.0)
const COLOR_UNLOCKED_BORDER := Color(0.95, 0.75, 0.25, 1.0)
const COLOR_UNLOCKED_NAME := Color(1.0, 0.92, 0.65)
const COLOR_UNLOCKED_REWARD := Color(1.0, 0.85, 0.4)
const COLOR_LOCKED_BG := Color(0.13, 0.14, 0.17, 1.0)
const COLOR_LOCKED_BORDER := Color(0.24, 0.25, 0.29, 1.0)
const COLOR_LOCKED_NAME := Color(0.6, 0.62, 0.66)
const COLOR_LOCKED_REWARD := Color(0.45, 0.47, 0.5)
const COLOR_PROGRESS := Color(0.7, 0.85, 0.95)

var _title_label: Label
var _progress_label: Label
var _list_box: VBoxContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_build_top_bar()
	_build_list()
	_refresh()
	PlayerData.achievement_unlocked.connect(_on_achievement_unlocked)
	PlayerData.stats_changed.connect(_on_stats_changed)
	PlayerData.balance_changed.connect(_on_balance_changed)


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
	_title_label.text = tr("ach_title")
	_title_label.position = Vector2(0, 40 + safe_top)
	_title_label.size = Vector2(1080, 100)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	PokerType.apply(_title_label, PokerType.title())
	_title_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.TITLE))
	_title_label.add_theme_color_override("font_color", Color(1, 1, 1))
	add_child(_title_label)

	_progress_label = Label.new()
	_progress_label.position = Vector2(0, 166 + safe_top)
	_progress_label.size = Vector2(1080, 66)
	_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_progress_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.BODY))
	_progress_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.9))
	add_child(_progress_label)


func _build_list() -> void:
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(20, 256)
	scroll.size = Vector2(CONTENT_WIDTH, 2340 - 256 - 40)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.custom_minimum_size = Vector2(CONTENT_WIDTH, 0)
	_list_box.add_theme_constant_override("separation", int(ROW_SPACING))
	scroll.add_child(_list_box)


func _refresh() -> void:
	var defs := GameData.achievements()
	var unlocked_count := 0
	for def: Dictionary in defs:
		if PlayerData.unlocked_achievements.has(String(def["id"])):
			unlocked_count += 1
	_progress_label.text = tr("ach_progress").format(
		{"current": unlocked_count, "total": defs.size()})

	for child in _list_box.get_children():
		child.queue_free()
	for def: Dictionary in defs:
		_list_box.add_child(_build_row(def))


func _build_row(def: Dictionary) -> PanelContainer:
	var id := String(def["id"])
	var unlocked := PlayerData.unlocked_achievements.has(id)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(CONTENT_WIDTH, ROW_HEIGHT)
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_UNLOCKED_BG if unlocked else COLOR_LOCKED_BG
	style.border_color = COLOR_UNLOCKED_BORDER if unlocked else COLOR_LOCKED_BORDER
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

	var status := Label.new()
	status.text = "✓" if unlocked else "🔒"
	status.custom_minimum_size = Vector2(76, 0)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status.add_theme_font_size_override("font_size", UIScale.s(UIScale.HEAD))
	status.add_theme_color_override(
		"font_color", COLOR_UNLOCKED_BORDER if unlocked else COLOR_LOCKED_BORDER)
	row.add_child(status)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 4)
	row.add_child(info)

	var name_label := Label.new()
	name_label.text = tr(String(def["name_key"]))
	PokerType.apply(name_label, PokerType.strong())
	name_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.BODY))
	name_label.add_theme_color_override(
		"font_color", COLOR_UNLOCKED_NAME if unlocked else COLOR_LOCKED_NAME)
	info.add_child(name_label)

	var reward_label := Label.new()
	reward_label.text = "💰 %s   ⭐ +%d" % [
		GameData.format_chips(int(def.get("reward_coins", 0))), int(def.get("reward_xp", 0))]
	reward_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.LABEL))
	reward_label.add_theme_color_override(
		"font_color", COLOR_UNLOCKED_REWARD if unlocked else COLOR_LOCKED_REWARD)
	info.add_child(reward_label)

	if String(def["trigger"]) == "counter" and not unlocked:
		var threshold := int(def["threshold"])
		var current := mini(int(PlayerData.stats.get(String(def["counter"]), 0)), threshold)
		var progress_label := Label.new()
		progress_label.text = tr("ach_progress").format({"current": current, "total": threshold})
		progress_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.CAPTION))
		progress_label.add_theme_color_override("font_color", COLOR_PROGRESS)
		info.add_child(progress_label)

	return panel


func _on_back_pressed() -> void:
	AudioManager.play_sfx("button")
	SceneRouter.goto("lobby")


func _on_achievement_unlocked(_id: String, _definition: Dictionary) -> void:
	_refresh()


func _on_stats_changed() -> void:
	_refresh()


func _on_balance_changed(_new_balance: int) -> void:
	_refresh()
