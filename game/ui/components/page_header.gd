class_name PageHeader
extends Control
## 二级页统一页头：圆形返回键 + 居中金色标题 +（可选）右侧槽位 / 副标题。
##
## 抽出来的原因：此前 7 个页面写了 3 套顶栏，安全区各算各的，history 干脆漏算。
## 安全区在这里统一处理，页面只管调 bottom() 取内容起始 Y。

## mockup 顶栏：36px 设计的方圆返回块（≈100）、18px 设计侧距（≈50）
const BAR_HEIGHT := 100.0
const TOP_MARGIN := 16.0
const SIDE_MARGIN := 50.0
const SUBTITLE_HEIGHT := 48.0
## 页头与内容之间的呼吸
const GAP := 16.0

## 不接就走默认的 SceneRouter.goto(back_scene)
signal back_pressed

var _back_scene := "lobby"
var _bar: HBoxContainer
var _right_slot: Control
var _subtitle_label: Label
var _safe_top := 0.0


## 便捷构造：PageHeader.make(tr("profile_title"))
## back_scene 传 "" → 不画返回键（左侧仍留占位，标题保持视觉居中）
static func make(title_text: String, back_scene: String = "lobby") -> PageHeader:
	var header := PageHeader.new()
	header._back_scene = back_scene
	header._build(title_text)
	return header


## 右侧槽位：商店的余额药丸这类有状态的控件由页面自己持有，塞进来即可。
func set_right(control: Control) -> void:
	var index := _right_slot.get_index()
	_bar.remove_child(_right_slot)
	_right_slot.queue_free()
	_right_slot = control
	_bar.add_child(control)
	_bar.move_child(control, index)


## 预留副标题那一行的高度。必须在读 bottom() 之前调用（PageShell 会替页面代劳），
## 否则内容区已经按没有副标题的高度摆好，后补的小字会压在内容上。
func reserve_subtitle() -> void:
	if _subtitle_label != null:
		return
	_subtitle_label = PokerStyle.body_label("", UIScale.CAPTION, PokerStyle.IVORY_DIM)
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.position = Vector2(0, TOP_MARGIN + _safe_top + BAR_HEIGHT + 6)
	_subtitle_label.size = Vector2(1080, SUBTITLE_HEIGHT - 6)
	add_child(_subtitle_label)


## 标题下方的一行小字（成就页的「12 / 30」进度走这里），可重复调用刷新。
func set_subtitle(text: String) -> void:
	reserve_subtitle()
	_subtitle_label.text = text


## 内容区应当从这个 Y 开始（已含安全区与副标题）。
func bottom() -> float:
	var h := TOP_MARGIN + _safe_top + BAR_HEIGHT + GAP
	if _subtitle_label != null:
		h += SUBTITLE_HEIGHT
	return h


func _build(title_text: String) -> void:
	_safe_top = PokerStyle.safe_top()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_WIDE)

	_bar = HBoxContainer.new()
	_bar.position = Vector2(SIDE_MARGIN, TOP_MARGIN + _safe_top)
	_bar.size = Vector2(1080 - SIDE_MARGIN * 2, BAR_HEIGHT)
	_bar.add_theme_constant_override("separation", 16)
	add_child(_bar)

	_bar.add_child(_build_back() if _back_scene != "" else _spacer())

	var title := PokerStyle.title_label(title_text, UIScale.TITLE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar.add_child(title)

	# 与返回键等宽的占位，标题才真正居中；set_right() 会把它换掉
	_right_slot = _spacer()
	_bar.add_child(_right_slot)


func _build_back() -> Button:
	var back := Button.new()
	PokerStyle.apply_icon_button(back, BAR_HEIGHT, "ghost")
	back.tooltip_text = tr("common_back")
	var icon := PokerSkin.icon_rect("back", 42)
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.add_child(icon)
	back.pressed.connect(_on_back_pressed)
	return back


func _spacer() -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(BAR_HEIGHT, BAR_HEIGHT)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return spacer


func _on_back_pressed() -> void:
	AudioManager.play_sfx("button")
	if back_pressed.get_connections().is_empty():
		SceneRouter.goto(_back_scene)
	else:
		back_pressed.emit()
