class_name ActionPanel
extends Control
## 行动面板（7.3）：三键布局 + 上滑加注面板（快捷档/竖向滑条/stepper）+ 预选动作。
## 数据源 = get_legal_actions（R-7.3.1）；All-in 与 open-fold 误触保护（R-7.3.5）。

signal action_chosen(action: Dictionary)

const Motion := preload("res://game/ui/poker_motion.gd")
## 加注面板收起时的落位；打开动画从这里下方 60px 滑入（Spec §9 sizing panel 180ms）
const RAISE_PANEL_POS := Vector2(545, -750)

var _legal: Dictionary = {}
var _bb := 100
var _pot := 0
var _my_stack := 0

var _buttons_row: HBoxContainer
var _fold_btn: Button
var _check_call_btn: Button
var _raise_btn: Button
var _raise_panel: PanelContainer
var _slider: VSlider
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
	var buttons := HBoxContainer.new()
	# 三键 58px 设计高（Spec §3：永不缩小），行上移给高度让位
	buttons.position = Vector2(10, 240)
	buttons.size = Vector2(1020, Palette.ACTION_BUTTON_H)
	buttons.add_theme_constant_override("separation", 14)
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
	_raise_btn.pressed.connect(_on_open_raise_panel)
	buttons.add_child(_raise_btn)

	# 左右手模式（7.7）：镜像按钮排列
	if bool(SettingsManager.get_value("left_handed")):
		buttons.move_child(_raise_btn, 0)
		buttons.move_child(_fold_btn, 2)

	_build_raise_panel()
	_build_confirm_panel()
	_build_preselect_row()
	hide_actions()


func _make_button(text: String, variant: String) -> Button:
	var b := GoldButton.make(text, variant, UIScale.HEAD)
	# 58px 设计高 ≈ 11mm 实体高，压过 44pt 底线还带误触余量（Spec §3）
	b.custom_minimum_size = Vector2(320, Palette.ACTION_BUTTON_H)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


func _build_raise_panel() -> void:
	_raise_panel = PanelContainer.new()
	_raise_panel.position = RAISE_PANEL_POS
	_raise_panel.size = Vector2(490, 990)
	add_child(_raise_panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_raise_panel.add_child(vbox)

	_amount_label = Label.new()
	_amount_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	PokerType.apply(_amount_label, PokerType.numeric())
	_amount_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.HERO))
	_amount_label.add_theme_color_override("font_color", PokerStyle.GOLD_BRIGHT)
	vbox.add_child(_amount_label)
	_detail_label = Label.new()
	_detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_label.add_theme_font_size_override("font_size", UIScale.s(UIScale.LABEL))
	_detail_label.add_theme_color_override("font_color", PokerStyle.IVORY_DIM)
	vbox.add_child(_detail_label)

	# 快捷档（R-7.3.2）：最小 / 1/2 池 / 3/4 池 / 满池 / All-in
	var quick := GridContainer.new()
	quick.columns = 2
	quick.add_theme_constant_override("h_separation", 8)
	quick.add_theme_constant_override("v_separation", 8)
	vbox.add_child(quick)
	for entry in [
		["table_raise_min", "min"], ["table_raise_half_pot", "half"],
		["table_raise_three_quarter", "threequarter"], ["table_raise_pot", "pot"],
		["table_raise_allin", "allin"],
	]:
		# All-in 档位红点染（mockup presetRow：最后一档是唯一的红档）
		var b := GoldButton.make(
			tr(entry[0]), "danger" if entry[1] == "allin" else "ghost", UIScale.LABEL)
		b.custom_minimum_size = Vector2(210, Palette.PRESET_BUTTON_H)  # 42px 设计高（Spec §3）
		b.pressed.connect(_on_quick.bind(entry[1]))
		quick.add_child(b)

	# 竖向滑条 + stepper（步进 1BB）
	var slider_row := HBoxContainer.new()
	slider_row.add_theme_constant_override("separation", 16)
	slider_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(slider_row)
	var minus := GoldButton.make("−", "ghost", UIScale.HEAD)
	minus.custom_minimum_size = Vector2(88, 88)
	minus.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	minus.pressed.connect(_on_step.bind(-1))
	slider_row.add_child(minus)
	_slider = VSlider.new()
	_slider.custom_minimum_size = Vector2(80, 260)
	_slider.value_changed.connect(_on_slider_changed)
	slider_row.add_child(_slider)
	var plus := GoldButton.make("＋", "ghost", UIScale.HEAD)
	plus.custom_minimum_size = Vector2(88, 88)
	plus.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	plus.pressed.connect(_on_step.bind(1))
	slider_row.add_child(plus)

	var confirm_row := HBoxContainer.new()
	confirm_row.add_theme_constant_override("separation", 10)
	vbox.add_child(confirm_row)
	var cancel := GoldButton.make(tr("common_cancel"), "ghost", UIScale.LABEL)
	cancel.custom_minimum_size = Vector2(210, 92)
	cancel.pressed.connect(func() -> void: _raise_panel.visible = false)
	confirm_row.add_child(cancel)
	var ok := GoldButton.make(tr("common_confirm"), "gold", UIScale.LABEL)
	ok.custom_minimum_size = Vector2(210, 92)
	ok.pressed.connect(_on_confirm_raise)
	confirm_row.add_child(ok)
	_raise_panel.visible = false


func _build_confirm_panel() -> void:
	# 二次确认卡（R-7.3.5 / mockup 04「All-in confirm」）：标题 + 红点染风险注
	# + 返回（中性）与红渐变确认键——唯一的破坏性主按钮
	_confirm_panel = PanelContainer.new()
	_confirm_panel.position = Vector2(20, -160)
	_confirm_panel.size = Vector2(1000, 560)
	var box: StyleBox = PokerStyle.glass(Palette.RADIUS_FEATURE)
	box.set_content_margin_all(40)
	_confirm_panel.add_theme_stylebox_override("panel", box)
	add_child(_confirm_panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 22)
	_confirm_panel.add_child(vbox)
	_confirm_label = Label.new()
	_confirm_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
	_confirm_note.add_child(_confirm_note_label)
	vbox.add_child(_confirm_note)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	vbox.add_child(row)
	var no := GoldButton.make(tr("common_back"), "green", UIScale.HEAD)
	no.custom_minimum_size = Vector2(0, Palette.ACTION_BUTTON_H)
	no.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	no.pressed.connect(func() -> void:
		_confirm_panel.visible = false
		_buttons_row.visible = true)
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
	# 预选行落在放灰三键上方（mockup 04：presetRow 在 ButtonRow 之上），互不遮叠
	row.position = Vector2(10, 56)
	row.size = Vector2(1020, 88)
	row.add_theme_constant_override("separation", 20)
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
	if legal["can_check"]:
		_check_call_btn.text = tr("table_action_check")
		_check_call_btn.disabled = false
	elif legal["can_call"]:
		_check_call_btn.text = "%s %s" % [
			tr("table_action_call"), GameData.format_chips(legal["call_amount"])]
		_check_call_btn.disabled = false
	else:
		_check_call_btn.text = tr("table_action_call")
		_check_call_btn.disabled = true
	if legal["can_bet"]:
		_raise_btn.text = tr("table_action_bet")
		_raise_btn.disabled = false
	elif legal["can_raise"]:
		_raise_btn.text = tr("table_action_raise")
		_raise_btn.disabled = false
	else:
		_raise_btn.text = tr("table_action_raise")
		_raise_btn.disabled = true
	_fold_btn.visible = true
	_check_call_btn.visible = true
	_raise_btn.visible = true


func hide_actions() -> void:
	_fold_btn.visible = false
	_check_call_btn.visible = false
	_raise_btn.visible = false
	_raise_panel.visible = false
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
		PokerStyle.apply_button(btn, "ghost")
	_fold_btn.text = tr("table_action_fold")
	_check_call_btn.text = tr("table_action_call") if facing_bet else tr("table_action_check")
	_raise_btn.text = tr("table_action_raise") if facing_bet else tr("table_action_bet")


func _restore_button_variants() -> void:
	PokerStyle.apply_button(_fold_btn, "danger")
	PokerStyle.apply_button(_check_call_btn, "green")
	PokerStyle.apply_button(_raise_btn, "gold")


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


func _on_open_raise_panel() -> void:
	_raise_panel.visible = true
	var min_v := _min_amount()
	var max_v := _max_amount()
	_slider.min_value = min_v
	_slider.max_value = max_v
	_slider.step = _bb  # stepper 步进 1BB（R-7.3.2）
	var default_v: int = clampi(_pot, min_v, max_v)
	_slider.value = default_v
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


func _min_amount() -> int:
	return int(_legal["bet_min"]) if _legal.get("can_bet", false) else int(_legal.get("raise_min_to", 0))


func _max_amount() -> int:
	return int(_legal["bet_max"]) if _legal.get("can_bet", false) else int(_legal.get("raise_max_to", 0))


func _on_quick(kind: String) -> void:
	var v := 0
	match kind:
		"min":
			v = _min_amount()
		"half":
			v = _pot / 2
		"threequarter":
			v = _pot * 3 / 4
		"pot":
			v = _pot
		"allin":
			v = _max_amount()
	_slider.value = clampi(v, _min_amount(), _max_amount())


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
	# 确认卡独占行动区（mockup 04 卡 3）：底下的三键先收起来，取消时再回来
	_buttons_row.visible = false
	_confirm_panel.visible = true


func _on_confirmed() -> void:
	_confirm_panel.visible = false
	_emit(_confirm_action)


func _emit(action: Dictionary) -> void:
	hide_actions()
	AudioManager.play_sfx("button")
	action_chosen.emit(action)
