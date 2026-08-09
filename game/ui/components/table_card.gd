class_name TableLevelCard
extends Control
## 大厅桌型卡片（新手/初级/中级/高级…）。
## 左侧金色书脊 + 桌型信息，右侧牌桌缩略图与「开始游戏」；锁定时转珊瑚红并显示解锁进度。
## 只负责呈现，是否解锁 / 买入范围一律由调用方（lobby.gd）从 PlayerData/GameData 取。

signal play_pressed(level_def: Dictionary)

const CARD_W := 1040.0
const CARD_H_UNLOCKED := 285.0
const CARD_H_LOCKED := 400.0
const RAIL_W := 66.0
const THUMB_W := 400.0

const TABLE_TEXTURE := preload("res://assets/generated/art/table_background.png")

var level_def: Dictionary = {}
var unlocked: bool = true

var _panel: GoldPanel


func setup(definition: Dictionary, is_unlocked: bool, balance: int) -> void:
	level_def = definition
	unlocked = is_unlocked
	custom_minimum_size = Vector2(0, CARD_H_UNLOCKED if unlocked else CARD_H_LOCKED)
	_build(balance)


func _build(balance: int) -> void:
	for child in get_children():
		child.queue_free()

	_panel = GoldPanel.new()
	_panel.variant = "emerald" if unlocked else "danger"
	_panel.radius = PokerStyle.RADIUS_CARD
	_panel.padding = 18
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	_panel.add_child(row)

	row.add_child(_build_rail())
	row.add_child(_build_info(balance))
	row.add_child(_build_action())


## 左侧金色书脊：解锁显示黑桃，锁定显示锁。
func _build_rail() -> Control:
	var rail := CenterContainer.new()
	rail.custom_minimum_size = Vector2(RAIL_W, 0)
	rail.add_child(PokerSkin.icon_rect("spade" if unlocked else "lock", 52))
	return rail


func _build_info(balance: int) -> Control:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_theme_constant_override("separation", 12)

	var name_label := PokerStyle.body_label(
		tr(String(level_def["name_key"])), UIScale.HEAD,
		PokerStyle.IVORY if unlocked else PokerStyle.CORAL)
	box.add_child(name_label)

	box.add_child(_stat_row(
		tr("table_sb") + "/" + tr("table_bb"),
		"%s/%s" % [
			GameData.format_chips(int(level_def["sb"])),
			GameData.format_chips(int(level_def["bb"])),
		]))
	box.add_child(_stat_row(
		tr("lobby_buy_in"),
		"%s - %s" % [
			GameData.format_chips(int(level_def["buy_in_min"])),
			GameData.format_chips(int(level_def["buy_in_max"])),
		]))

	if not unlocked:
		var unlock_at := int(level_def["unlock_balance"])
		var hint := PokerStyle.body_label(
			tr("lobby_locked_hint").format({"amount": GameData.format_chips(unlock_at)}),
			UIScale.LABEL, PokerStyle.GOLD)
		box.add_child(hint)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(0, 18)
		bar.min_value = 0
		bar.max_value = maxi(unlock_at, 1)
		bar.value = clampi(balance, 0, unlock_at)
		bar.show_percentage = false
		box.add_child(bar)

	return box


func _stat_row(key_text: String, value_text: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	var key_label := PokerStyle.body_label(
		key_text, UIScale.LABEL,
		PokerStyle.IVORY_DIM if unlocked else Color(PokerStyle.IVORY_DIM, 0.6))
	key_label.custom_minimum_size = Vector2(230, 0)
	row.add_child(key_label)
	var value_label := PokerStyle.body_label(
		value_text, UIScale.BODY, PokerStyle.TEAL if unlocked else Color(PokerStyle.CORAL, 0.75),
		PokerType.numeric())
	row.add_child(value_label)
	return row


## 右侧：牌桌缩略图 + 开始游戏（锁定时为锁标记）。
func _build_action() -> Control:
	# 面板 padding 已经让开金框，这里直接铺满自己的格子
	var wrap := Control.new()
	wrap.custom_minimum_size = Vector2(THUMB_W, 0)
	var stack := wrap

	var thumb := TextureRect.new()
	thumb.texture = _thumbnail()
	thumb.set_anchors_preset(Control.PRESET_FULL_RECT)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not unlocked:
		thumb.modulate = Color(0.55, 0.45, 0.45, 0.75)
	stack.add_child(thumb)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	stack.add_child(center)

	if unlocked:
		var play := GoldButton.make(tr("lobby_play"), "gold", UIScale.HEAD)
		play.custom_minimum_size = Vector2(300, 100)
		play.pressed.connect(func() -> void: play_pressed.emit(level_def))
		center.add_child(play)
	else:
		center.add_child(PokerSkin.icon_rect("lock", 88))

	return wrap


## 各桌型的专用缩略图；缺图时回落到牌桌大图靠上的一条。
func _thumbnail() -> Texture2D:
	var dedicated := PokerSkin.table_thumb(String(level_def.get("id", "")))
	if dedicated != null:
		return dedicated
	var size := TABLE_TEXTURE.get_size()
	var atlas := AtlasTexture.new()
	atlas.atlas = TABLE_TEXTURE
	atlas.region = Rect2(0, size.y * 0.02, size.x, size.y * 0.30)
	return atlas
