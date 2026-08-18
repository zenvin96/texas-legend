class_name ActionPanel
extends Control
## 行动面板（7.3 / mockup 03 底部下注区）：常驻快捷档行 + 三键（跟注/加注带金额副行）
## + 上滑加注片层（横向滑条 + ±1BB stepper + 全套快捷档）+ 预选动作。
## 数据源 = get_legal_actions（R-7.3.1）；All-in 与 open-fold 误触保护（R-7.3.5）。

signal action_chosen(action: Dictionary)

const Motion := preload("res://game/ui/poker_motion.gd")
## mockup 03 底部行动区（padding 8/14/22、gap 9）换算到 1080 画布（设计 px × 2.769）：
## 面板自身左偏 20，行再内缩 19 → 屏幕左右留白 39；行间距 25；三键下沿距屏底 61
const ROW_X := 19.0
const ROW_W := 1002.0
const ROW_GAP := 25.0
const PRESET_GAP := 17  ## 快捷档 chip 间距（mockup 6px）
const BUTTON_GAP := 22  ## 三键间距（mockup 8px）
const PRESET_ROW_Y := 77.0
const BUTTON_ROW_Y := PRESET_ROW_Y + Palette.PRESET_BUTTON_H + ROW_GAP
## 常驻快捷档（mockup 03 presetRow）：⅓ 池 / ½ 池 / 满池 / All-in，档位带实时金额
const QUICK_PRESETS := [
	["table_raise_third_pot", "third"],
	["table_raise_half_pot", "half"],
	["table_raise_pot", "pot"],
	["table_raise_allin", "allin"],
]
## 加注片层内的全套档位（R-7.3.2）
const SHEET_PRESETS := [
	["table_raise_min", "min"],
	["table_raise_half_pot", "half"],
	["table_raise_three_quarter", "threequarter"],
	["table_raise_pot", "pot"],
	["table_raise_allin", "allin"],
]
## 高度取到 380：上沿刚好盖过英雄名牌顶端（1729），不留一道露在片层外的绿边
const RAISE_PANEL_SIZE := Vector2(ROW_W, 380.0)
## 加注片层收起时的落位：下沿压在快捷档行下沿（原位替换），打开从下方 60px 滑入
const RAISE_PANEL_POS := Vector2(
	ROW_X, PRESET_ROW_Y + Palette.PRESET_BUTTON_H - RAISE_PANEL_SIZE.y)

var _legal: Dictionary = {}
var _bb := 100
var _pot := 0
var _my_stack := 0

var _buttons_row: HBoxContainer
var _fold_btn: Button
var _check_call_btn: Button
var _raise_btn: Button
## 三键的「主文案 + 金额副行」标签（Button 只认单行文本，副行另铺一层）
var _two_line: Dictionary = {}
var _preset_row: HBoxContainer
var _preset_chips: Array[Button] = []
var _raise_panel: PanelContainer
var _sizing_row: HBoxContainer  # SIZING 态替换三键行的「取消/确认加注」（mockup 04）
var _slider: HSlider
var _amount_label: Label
var _detail_label: Label
var _confirm_panel: PanelContainer
var _confirm_label: Label
var _confirm_note: PanelContainer
var _confirm_note_label: Label
var _confirm_yes: Button
var _confirm_action: Dictionary = {}
## 预选（R-7.3.4）："" / check_fold / call_any / check
var preselect: String = ""
var _pre_check_fold: Button
var _pre_call_any: Button
var _pre_check: Button


func _ready() -> void:
	custom_minimum_size = Vector2(1040, 420)
	_build_preset_row()

	var buttons := HBoxContainer.new()
	# 三键 58px 设计高（Spec §3：永不缩小），下沿距屏底 22px 设计留白
	buttons.position = Vector2(ROW_X, BUTTON_ROW_Y)
	buttons.size = Vector2(ROW_W, Palette.ACTION_BUTTON_H)
	buttons.add_theme_constant_override("separation", BUTTON_GAP)
	add_child(buttons)
	_buttons_row = buttons

	_fold_btn = _make_button(tr("table_action_fold"), "danger")
	_fold_btn.pressed.connect(_on_fold)
	buttons.add_child(_fold_btn)
	_check_call_btn = _make_button(tr("table_action_check"), "green")
	_check_call_btn.pressed.connect(_on_check_call)
	buttons.add_child(_check_call_btn)
	_raise_btn = _make_button(tr("table_action_raise"), "gold")
	# 主行动比另外两键宽一档（Spec §6 ButtonRow stretch_ratio 1.15）
	_raise_btn.size_flags_stretch_ratio = 1.15
	_raise_btn.pressed.connect(_on_raise_pressed)
	buttons.add_child(_raise_btn)

	# 左右手模式（7.7）：镜像按钮排列
	if bool(SettingsManager.get_value("left_handed")):
		buttons.move_child(_raise_btn, 0)
		buttons.move_child(_fold_btn, 2)

	_build_raise_panel()
	_build_confirm_panel()
	_build_preselect_row()
	hide_actions()


## —— 构建 ——


## 常驻快捷档行（mockup 03）：三键上方一排带金额的 chip。点一下只是把加注面板
## 按该档打开，确认永远是第二次点按——单击绝不下注。
func _build_preset_row() -> void:
	_preset_row = HBoxContainer.new()
	_preset_row.position = Vector2(ROW_X, PRESET_ROW_Y)
	_preset_row.size = Vector2(ROW_W, Palette.PRESET_BUTTON_H)
	_preset_row.add_theme_constant_override("separation", PRESET_GAP)
	add_child(_preset_row)
	for entry: Array in QUICK_PRESETS:
		var kind := String(entry[1])
		var chip := Button.new()
		chip.custom_minimum_size = Vector2(0, Palette.PRESET_BUTTON_H)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.set_meta("kind", kind)
		chip.set_meta("text_key", String(entry[0]))
		chip.add_theme_font_override("font", PokerType.strong())
		chip.add_theme_font_size_override("font_size", UIScale.s(UIScale.CAPTION))
		chip.pressed.connect(_on_preset_chip.bind(kind))
		_style_chip(chip)
		_preset_row.add_child(chip)
		_preset_chips.append(chip)
	# 左右手模式（7.7）：档位行跟三键一起镜像，All-in 始终留在离拇指最远的一端
	if bool(SettingsManager.get_value("left_handed")):
		for i in range(_preset_chips.size()):
			_preset_row.move_child(_preset_chips[i], 0)
	_preset_row.visible = false


## chip 两态（mockup 03）：常态描边，All-in 永远是这一行里唯一的红档
func _style_chip(chip: Button) -> void:
	PokerStyle.apply_button(
		chip, "danger" if String(chip.get_meta("kind")) == "allin" else "ghost")
	PokerStyle.set_button_radius(chip, Palette.RADIUS_CHIP)


func _make_button(text: String, variant: String) -> Button:
	var b := GoldButton.make("", variant, UIScale.HEAD)
	# 58px 设计高 ≈ 11mm 实体高，压过 44pt 底线还带误触余量（Spec §3）
	b.custom_minimum_size = Vector2(0, Palette.ACTION_BUTTON_H)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# mockup 03：跟注/加注是两行——主文案在上、金额副行在下。Button 的 text
	# 只有一行，所以主副行另铺一层鼠标穿透的 VBox，Button 自己不写文字。
	var stack := VBoxContainer.new()
	stack.set_anchors_preset(Control.PRESET_FULL_RECT)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_theme_constant_override("separation", 4)
	b.add_child(stack)
	var main := Label.new()
	main.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	main.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main.add_theme_font_override("font", PokerType.strong())
	main.add_theme_font_size_override("font_size", UIScale.s(UIScale.HEAD))
	stack.add_child(main)
	var sub := Label.new()
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub.add_theme_font_override("font", PokerType.numeric())
	sub.add_theme_font_size_override("font_size", UIScale.s(UIScale.MICRO))
	sub.visible = false
	stack.add_child(sub)
	_two_line[b] = {"main": main, "sub": sub, "variant": variant}
	_set_button_label(b, text, "")
	return b


func _set_button_label(btn: Button, main_text: String, sub_text: String) -> void:
	var refs: Dictionary = _two_line[btn]
	var main: Label = refs["main"]
	var sub: Label = refs["sub"]
	main.text = main_text
	sub.text = sub_text
	sub.visible = sub_text != ""
	_tint_button(btn)


## 变体换档（放灰 / 还原）时字色跟着走——两行标签不吃 Button 的 font_color
func _set_button_variant(btn: Button, variant: String) -> void:
	PokerStyle.apply_button(btn, variant)
	(_two_line[btn] as Dictionary)["variant"] = variant
	_tint_button(btn)


func _tint_button(btn: Button) -> void:
	var refs: Dictionary = _two_line[btn]
	var variant := String(refs["variant"])
	var fc := PokerStyle.button_font_color(variant)
	if btn.disabled:
		fc = Color(PokerStyle.GOLD_DIM, 0.95) if variant == "gold" else Color(fc, 0.6)
	(refs["main"] as Label).add_theme_color_override("font_color", fc)
	# 金底副行压深墨字降透明（mockup opacity .7），中性底副行走元信息灰
	var sub_color := Color(fc, fc.a * 0.7) if variant == "gold" else Palette.TEXT_MUTE
	if btn.disabled:
		sub_color = Color(sub_color, sub_color.a * 0.6)
	(refs["sub"] as Label).add_theme_color_override("font_color", sub_color)


func _build_raise_panel() -> void:
	# 加注面板（mockup 04「Sizing open」）：全宽片层——头行「加注到 + 金额/BB/占比」、
	# 横向滑条（± 步进 1BB，R-7.3.2/3）、全套快捷档；确认是第二次点按，拖动永不下注。
	_raise_panel = PanelContainer.new()
	_raise_panel.position = RAISE_PANEL_POS
	_raise_panel.size = RAISE_PANEL_SIZE
	var box: StyleBox = PokerStyle.glass(
		Palette.RADIUS_ROW, Palette.hairline(0.08), Palette.HAIRLINE_W, Color("#111A22"))
	box.content_margin_left = 34
	box.content_margin_right = 34
	box.content_margin_top = 26
	box.content_margin_bottom = 26
	_raise_panel.add_theme_stylebox_override("panel", box)
	add_child(_raise_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	_raise_panel.add_child(vbox)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	vbox.add_child(head)
	var caption := PokerStyle.overline_label(tr("table_raise_to"))
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(caption)
	_detail_label = PokerStyle.body_label("", UIScale.CAPTION, PokerStyle.IVORY_DIM)
	_detail_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_detail_label)
	_amount_label = PokerStyle.body_label(
		"", UIScale.MONEY, PokerStyle.GOLD_BRIGHT, PokerType.numeric())
	head.add_child(_amount_label)

	# 横向滑条 + stepper（步进 1BB）
	var slider_row := HBoxContainer.new()
	slider_row.add_theme_constant_override("separation", 18)
	vbox.add_child(slider_row)
	var minus := GoldButton.make("−", "ghost", UIScale.BODY)
	minus.custom_minimum_size = Vector2(96, 96)
	minus.pressed.connect(_on_step.bind(-1))
	slider_row.add_child(minus)
	_slider = HSlider.new()
	_slider.custom_minimum_size = Vector2(0, 96)
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.value_changed.connect(_on_slider_changed)
	slider_row.add_child(_slider)
	var plus := GoldButton.make("＋", "ghost", UIScale.BODY)
	plus.custom_minimum_size = Vector2(96, 96)
	plus.pressed.connect(_on_step.bind(1))
	slider_row.add_child(plus)

	# 快捷档单行（R-7.3.2）：最小 / 1/2 池 / 3/4 池 / 满池 / All-in（唯一红档）
	var quick := HBoxContainer.new()
	quick.add_theme_constant_override("separation", 12)
	vbox.add_child(quick)
	for entry: Array in SHEET_PRESETS:
		var b := GoldButton.make(
			tr(String(entry[0])), "danger" if entry[1] == "allin" else "ghost", UIScale.LABEL)
		b.custom_minimum_size = Vector2(0, Palette.PRESET_BUTTON_H)  # 42px 设计高（Spec §3）
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_on_quick.bind(String(entry[1])))
		quick.add_child(b)
	_raise_panel.visible = false

	# SIZING 态行动行（mockup：Cancel + Confirm raise 原位替换三键）
	_sizing_row = HBoxContainer.new()
	_sizing_row.position = Vector2(ROW_X, BUTTON_ROW_Y)
	_sizing_row.size = Vector2(ROW_W, Palette.ACTION_BUTTON_H)
	_sizing_row.add_theme_constant_override("separation", BUTTON_GAP)
	add_child(_sizing_row)
	var cancel := GoldButton.make(tr("common_cancel"), "green", UIScale.HEAD)
	cancel.custom_minimum_size = Vector2(0, Palette.ACTION_BUTTON_H)
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(_close_sizing)
	_sizing_row.add_child(cancel)
	var ok := GoldButton.make(tr("table_confirm_raise"), "gold", UIScale.HEAD)
	ok.custom_minimum_size = Vector2(0, Palette.ACTION_BUTTON_H)
	ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ok.size_flags_stretch_ratio = 1.6
	ok.pressed.connect(_on_confirm_raise)
	_sizing_row.add_child(ok)
	_sizing_row.visible = false


func _close_sizing() -> void:
	_raise_panel.visible = false
	_sizing_row.visible = false
	_buttons_row.visible = true
	_preset_row.visible = _can_size()


func _build_confirm_panel() -> void:
	# 二次确认卡（R-7.3.5 / mockup 04「All-in confirm」）：标题 + 红点染风险注
	# + 返回（中性）与红渐变确认键——唯一的破坏性主按钮
	_confirm_panel = PanelContainer.new()
	_confirm_panel.size = Vector2(ROW_W, 0)
	var box: StyleBox = PokerStyle.glass(Palette.RADIUS_FEATURE)
	box.set_content_margin_all(40)
	_confirm_panel.add_theme_stylebox_override("panel", box)
	add_child(_confirm_panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 22)
	_confirm_panel.add_child(vbox)
	_confirm_label = Label.new()
	_confirm_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# 自动换行的标签得先知道折到多宽，否则量出来的最小高度是按 0 宽折行算的天文数字
	_confirm_label.custom_minimum_size.x = ROW_W - 80.0
	_confirm_label.add_theme_font_override("font", PokerType.strong())
	_confirm_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.HEAD))
	vbox.add_child(_confirm_label)

	_confirm_note = PanelContainer.new()
	var note_box := PokerStyle.inset(Palette.RADIUS_PLATE, Color(Palette.DANGER, 0.10))
	note_box.border_color = Color(Palette.DANGER, 0.30)
	note_box.set_border_width_all(Palette.HAIRLINE_W)
	note_box.set_content_margin_all(26)
	_confirm_note.add_theme_stylebox_override("panel", note_box)
	_confirm_note_label = PokerStyle.body_label("", UIScale.LABEL, Color("#F2A0A2"))
	_confirm_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_note_label.custom_minimum_size.x = ROW_W - 80.0 - 52.0
	_confirm_note.add_child(_confirm_note_label)
	vbox.add_child(_confirm_note)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	vbox.add_child(row)
	var no := GoldButton.make(tr("common_back"), "green", UIScale.HEAD)
	no.custom_minimum_size = Vector2(0, Palette.ACTION_BUTTON_H)
	no.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	no.pressed.connect(_on_confirm_back)
	row.add_child(no)
	_confirm_yes = GoldButton.make(tr("common_confirm"), "danger_fill", UIScale.HEAD)
	_confirm_yes.custom_minimum_size = Vector2(0, Palette.ACTION_BUTTON_H)
	_confirm_yes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_yes.size_flags_stretch_ratio = 1.5
	_confirm_yes.pressed.connect(_on_confirmed)
	row.add_child(_confirm_yes)
	_confirm_panel.visible = false


func _build_preselect_row() -> void:
	var row := HBoxContainer.new()
	# 预选行占快捷档那一格（mockup 04「Not your turn」：三键原位放灰，上方一行仍可点）
	row.position = Vector2(ROW_X, PRESET_ROW_Y)
	row.size = Vector2(ROW_W, Palette.PRESET_BUTTON_H)
	row.add_theme_constant_override("separation", PRESET_GAP)
	add_child(row)
	_pre_check_fold = _preselect_chip("table_preselect_check_fold", "check_fold")
	row.add_child(_pre_check_fold)
	_pre_check = _preselect_chip("table_preselect_check", "check")
	row.add_child(_pre_check)
	_pre_call_any = _preselect_chip("table_preselect_call_any", "call_any")
	row.add_child(_pre_call_any)


func _preselect_chip(text_key: String, kind: String) -> Button:
	var chip := PokerStyle.toggle_chip(
		tr(text_key), false, _on_preselect_toggle_pressed.bind(kind))
	chip.custom_minimum_size = Vector2(0, Palette.PRESET_BUTTON_H)
	chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return chip


## —— 对外接口 ——


## 显示行动按钮（轮到英雄）；legal 来自 get_legal_actions
func show_actions(legal: Dictionary, pot: int, bb: int, my_stack: int) -> void:
	_legal = legal
	_pot = pot
	_bb = bb
	_my_stack = my_stack
	_set_preselect_visible(false)
	_restore_button_variants()
	_buttons_row.visible = true
	_fold_btn.disabled = false
	_set_button_label(_fold_btn, tr("table_action_fold"), "")
	if legal["can_check"]:
		_check_call_btn.disabled = false
		_set_button_label(_check_call_btn, tr("table_action_check"), "")
	elif legal["can_call"]:
		_check_call_btn.disabled = false
		# mockup 03：跟注额走副行，价钱标在动作下面才是「读到」而不是「猜到」
		_set_button_label(_check_call_btn, tr("table_action_call"),
			GameData.format_chips(int(legal["call_amount"])))
	else:
		_check_call_btn.disabled = true
		_set_button_label(_check_call_btn, tr("table_action_call"), "")
	var can_size := _can_size()
	_raise_btn.disabled = not can_size
	var raise_text: String = tr("table_action_bet") if legal.get("can_bet", false) \
		else tr("table_action_raise")
	# 副行是「点下去会打开的默认加注额」，与加注面板初值同源
	_set_button_label(
		_raise_btn, raise_text,
		GameData.format_chips(_default_amount()) if can_size else "")
	_fold_btn.visible = true
	_check_call_btn.visible = true
	_raise_btn.visible = true
	_refresh_preset_row()


func hide_actions() -> void:
	_fold_btn.visible = false
	_check_call_btn.visible = false
	_raise_btn.visible = false
	_preset_row.visible = false
	_raise_panel.visible = false
	_sizing_row.visible = false
	_confirm_panel.visible = false


## 非我行动时显示预选（R-7.3.4）+ 三键原位置放灰（mockup 04「Not your turn」：
## 按钮不挪窝只失活，肌肉记忆不被打乱）
func show_preselect(facing_bet: bool) -> void:
	hide_actions()
	_set_preselect_visible(true)
	_pre_check_fold.visible = true
	_pre_check.visible = not facing_bet
	_pre_call_any.visible = true
	_buttons_row.visible = true
	for btn: Button in [_fold_btn, _check_call_btn, _raise_btn]:
		btn.visible = true
		btn.disabled = true
		_set_button_variant(btn, "ghost")
	_set_button_label(_fold_btn, tr("table_action_fold"), "")
	_set_button_label(_check_call_btn,
		tr("table_action_call") if facing_bet else tr("table_action_check"), "")
	_set_button_label(_raise_btn,
		tr("table_action_raise") if facing_bet else tr("table_action_bet"), "")


func _restore_button_variants() -> void:
	_set_button_variant(_fold_btn, "danger")
	_set_button_variant(_check_call_btn, "green")
	_set_button_variant(_raise_btn, "gold")


## 轮到英雄时消费预选：仍合法则返回动作，否则返回空
func consume_preselect(legal: Dictionary) -> Dictionary:
	var choice := preselect
	preselect = ""
	for chip: Button in [_pre_check_fold, _pre_check, _pre_call_any]:
		PokerStyle.set_toggle(chip, false)
	_set_preselect_visible(false)
	match choice:
		"check_fold":
			if legal["can_check"]:
				return {"type": "check"}
			return {"type": "fold"}
		"check":
			if legal["can_check"]:
				return {"type": "check"}
		"call_any":
			if legal["can_call"]:
				return {"type": "call"}
			if legal["can_check"]:
				return {"type": "check"}
	return {}


func _set_preselect_visible(on: bool) -> void:
	_pre_check_fold.visible = on
	_pre_check.visible = on
	_pre_call_any.visible = on


## —— 内部 ——


func _on_preselect_toggle_pressed(pressed: bool, kind: String) -> void:
	preselect = kind if pressed else ""
	if not pressed:
		return
	# 三个预选互斥：点亮一个就把另外两个熄掉（连样式一起复位）
	for pair: Array in [
		[_pre_check_fold, "check_fold"], [_pre_check, "check"], [_pre_call_any, "call_any"],
	]:
		if pair[1] != kind:
			PokerStyle.set_toggle(pair[0], false)


func _on_fold() -> void:
	# R-7.3.5：可免费过牌时弃牌需确认
	if _legal.get("can_check", false):
		_ask_confirm(tr("table_confirm_free_fold"), {"type": "fold"})
		return
	_emit({"type": "fold"})


func _on_check_call() -> void:
	if _legal.get("can_check", false):
		_emit({"type": "check"})
	elif _legal.get("can_call", false):
		if _legal.get("call_is_all_in", false):
			_ask_confirm(tr("table_confirm_allin"), {"type": "call"},
				tr("table_allin_note").format({"amount": GameData.format_chips(_my_stack)}),
				"%s %s" % [tr("table_raise_allin"), GameData.format_chips(_my_stack)])
			return
		_emit({"type": "call"})


## 常驻档位（mockup 03）：All-in 直接进红色确认卡（唯一的破坏性动作，必须显式确认），
## 其余档把加注面板按该档打开，确认仍是第二次点按。
func _on_preset_chip(kind: String) -> void:
	if not _can_size():
		return
	if kind == "allin":
		_ask_confirm(tr("table_confirm_allin"),
			{"type": "bet" if _legal.get("can_bet", false) else "raise",
				"amount": _max_amount()},
			tr("table_allin_note").format({"amount": GameData.format_chips(_my_stack)}),
			"%s %s" % [tr("table_raise_allin"), GameData.format_chips(_my_stack)])
		return
	_open_raise_panel(_preset_amount(kind))


func _on_raise_pressed() -> void:
	if not _can_size():
		return
	_open_raise_panel(_default_amount())


func _open_raise_panel(start_amount: int) -> void:
	_set_preselect_visible(false)
	_raise_panel.visible = true
	_buttons_row.visible = false
	_preset_row.visible = false
	_sizing_row.visible = true
	var min_v := _min_amount()
	var max_v := _max_amount()
	_slider.min_value = min_v
	_slider.max_value = max_v
	# 滑条走 1 筹码粒度，档位金额才落得准（步进 1BB 是 ± 键的事，R-7.3.2）；
	# 若让滑条按 BB 吸附，「满池 1210」点进来会被吸成 1180，两处数字对不上。
	_slider.step = 1.0
	_slider.value = clampi(start_amount, min_v, max_v)
	_update_amount_display(int(_slider.value))
	_animate_raise_panel_open()


## 上滑 + 淡入（Spec §9 sizing panel open：180ms QUAD/EASE_OUT）
func _animate_raise_panel_open() -> void:
	if Motion.is_instant():
		_raise_panel.position = RAISE_PANEL_POS
		_raise_panel.modulate.a = 1.0
		return
	_raise_panel.position = RAISE_PANEL_POS + Vector2(0, 60)
	_raise_panel.modulate.a = 0.0
	var tween := _raise_panel.create_tween().set_parallel(true)
	tween.tween_property(
		_raise_panel, "position", RAISE_PANEL_POS, Motion.scaled(Motion.PANEL_OPEN)) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(_raise_panel, "modulate:a", 1.0, Motion.scaled(Motion.PANEL_OPEN))


func _can_size() -> bool:
	return _legal.get("can_bet", false) or _legal.get("can_raise", false)


func _min_amount() -> int:
	return int(_legal["bet_min"]) if _legal.get("can_bet", false) else int(_legal.get("raise_min_to", 0))


func _max_amount() -> int:
	return int(_legal["bet_max"]) if _legal.get("can_bet", false) else int(_legal.get("raise_max_to", 0))


## 加注面板默认停在满池档——mockup 03 里 Raise 键副行显示的就是这个数
func _default_amount() -> int:
	return _preset_amount("pot")


## 池底档一律按「加注到」口径算：跟平后的池子 × 比例 + 需跟注额，
## 满池 = 再加注一个跟平后的池子。to_call = 0 时自然退化成 bet 的池比例。
func _preset_amount(kind: String) -> int:
	var to_call := int(_legal.get("to_call", 0))
	var after_call := _pot + to_call
	var v := 0
	match kind:
		"min":
			v = _min_amount()
		"third":
			v = to_call + after_call / 3
		"half":
			v = to_call + after_call / 2
		"threequarter":
			v = to_call + after_call * 3 / 4
		"pot":
			v = to_call + after_call
		"allin":
			v = _max_amount()
	return clampi(v, _min_amount(), _max_amount())


## 刷新常驻档位的金额与可见性；不能加注时整行收起——留白也好过一排死键
func _refresh_preset_row() -> void:
	_preset_row.visible = _can_size()
	if not _preset_row.visible:
		return
	for chip: Button in _preset_chips:
		var kind := String(chip.get_meta("kind"))
		var label := tr(String(chip.get_meta("text_key")))
		# All-in 只写字不写数——金额留在确认卡上（mockup 03）
		chip.text = label if kind == "allin" else "%s %s" % [
			label, GameData.format_chips(_preset_amount(kind))]


func _on_quick(kind: String) -> void:
	_slider.value = _preset_amount(kind)


func _on_step(direction: int) -> void:
	_slider.value += direction * _bb


func _on_slider_changed(_value: float) -> void:
	_update_amount_display(int(_slider.value))


func _update_amount_display(v: int) -> void:
	# 实时显示：金额、折合 BB、占剩余筹码百分比（R-7.3.3）
	_amount_label.text = GameData.format_chips(v)
	var pct := 0
	if _my_stack > 0:
		pct = v * 100 / (_my_stack + int(_legal.get("to_call", 0)))
	_detail_label.text = "%.1f BB · %d%%" % [float(v) / float(_bb), mini(pct, 100)]


func _on_confirm_raise() -> void:
	var v := int(_slider.value)
	v = clampi(v, _min_amount(), _max_amount())
	var action := {"type": "bet" if _legal.get("can_bet", false) else "raise", "amount": v}
	_raise_panel.visible = false
	_sizing_row.visible = false
	if v >= _max_amount():
		# R-7.3.5 All-in 二次确认（mockup 04：风险注 + 金额上按钮）
		_ask_confirm(tr("table_confirm_allin"), action,
			tr("table_allin_note").format({"amount": GameData.format_chips(_my_stack)}),
			"%s %s" % [tr("table_raise_allin"), GameData.format_chips(_my_stack)])
		return
	_emit(action)


## note 非空时显示红点染风险注；yes_text 非空时替换确认键文案（如「All-in 214」）
func _ask_confirm(
	text: String, action: Dictionary, note: String = "", yes_text: String = ""
) -> void:
	_confirm_label.text = text
	_confirm_note.visible = note != ""
	_confirm_note_label.text = note
	_confirm_yes.text = yes_text if yes_text != "" else tr("common_confirm")
	_confirm_action = action
	# 确认卡独占行动区（mockup 04 卡 3）：三键与档位行先收起来，取消时再回来
	_buttons_row.visible = false
	_preset_row.visible = false
	_raise_panel.visible = false
	_sizing_row.visible = false
	# 卡高随文案走（英文/大字号下风险注会折两行），量到真实高度再贴着三键下沿对齐；
	# 下一帧才显形，免得先在旧位置闪一下。
	_confirm_panel.size = Vector2(ROW_W, 0)
	_align_confirm_panel.call_deferred()


func _align_confirm_panel() -> void:
	_confirm_panel.position = Vector2(
		ROW_X, BUTTON_ROW_Y + Palette.ACTION_BUTTON_H - _confirm_panel.size.y)
	_confirm_panel.visible = true


func _on_confirm_back() -> void:
	_confirm_panel.visible = false
	_buttons_row.visible = true
	_preset_row.visible = _can_size()


func _on_confirmed() -> void:
	_confirm_panel.visible = false
	_emit(_confirm_action)


func _emit(action: Dictionary) -> void:
	hide_actions()
	AudioManager.play_sfx("button")
	action_chosen.emit(action)
