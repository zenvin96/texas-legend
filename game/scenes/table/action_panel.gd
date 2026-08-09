class_name ActionPanel
extends Control
## 行动面板（7.3）：三键布局 + 上滑加注面板（快捷档/竖向滑条/stepper）+ 预选动作。
## 数据源 = get_legal_actions（R-7.3.1）；All-in 与 open-fold 误触保护（R-7.3.5）。

signal action_chosen(action: Dictionary)

var _legal: Dictionary = {}
var _bb := 100
var _pot := 0
var _my_stack := 0

var _fold_btn: Button
var _check_call_btn: Button
var _raise_btn: Button
var _raise_panel: PanelContainer
var _slider: VSlider
var _amount_label: Label
var _detail_label: Label
var _confirm_panel: PanelContainer
var _confirm_label: Label
var _confirm_action: Dictionary = {}
## 预选（R-7.3.4）："" / check_fold / call_any / check
var preselect: String = ""
var _pre_check_fold: CheckBox
var _pre_call_any: CheckBox
var _pre_check: CheckBox


func _ready() -> void:
	custom_minimum_size = Vector2(1040, 420)
	var buttons := HBoxContainer.new()
	buttons.position = Vector2(10, 300)
	buttons.size = Vector2(1020, 110)
	buttons.add_theme_constant_override("separation", 14)
	add_child(buttons)

	_fold_btn = _make_button(tr("table_action_fold"))
	_fold_btn.pressed.connect(_on_fold)
	buttons.add_child(_fold_btn)
	_check_call_btn = _make_button(tr("table_action_check"))
	_check_call_btn.pressed.connect(_on_check_call)
	buttons.add_child(_check_call_btn)
	_raise_btn = _make_button(tr("table_action_raise"))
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


func _make_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(320, 104)  # ≥44pt 触控目标（R-7.2.3）
	b.add_theme_font_size_override("font_size", UIScale.s(34))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


func _build_raise_panel() -> void:
	_raise_panel = PanelContainer.new()
	_raise_panel.position = Vector2(560, -560)
	_raise_panel.size = Vector2(470, 840)
	add_child(_raise_panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_raise_panel.add_child(vbox)

	_amount_label = Label.new()
	_amount_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_amount_label.add_theme_font_size_override("font_size", UIScale.s(40))
	vbox.add_child(_amount_label)
	_detail_label = Label.new()
	_detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_label.add_theme_font_size_override("font_size", UIScale.s(22))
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
		var b := Button.new()
		b.text = tr(entry[0])
		b.custom_minimum_size = Vector2(210, 76)
		b.add_theme_font_size_override("font_size", UIScale.s(26))
		b.pressed.connect(_on_quick.bind(entry[1]))
		quick.add_child(b)

	# 竖向滑条 + stepper（步进 1BB）
	var slider_row := HBoxContainer.new()
	slider_row.add_theme_constant_override("separation", 16)
	slider_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(slider_row)
	var minus := Button.new()
	minus.text = "−"
	minus.custom_minimum_size = Vector2(88, 88)
	minus.add_theme_font_size_override("font_size", UIScale.s(40))
	minus.pressed.connect(_on_step.bind(-1))
	slider_row.add_child(minus)
	_slider = VSlider.new()
	_slider.custom_minimum_size = Vector2(80, 300)
	_slider.value_changed.connect(_on_slider_changed)
	slider_row.add_child(_slider)
	var plus := Button.new()
	plus.text = "＋"
	plus.custom_minimum_size = Vector2(88, 88)
	plus.add_theme_font_size_override("font_size", UIScale.s(40))
	plus.pressed.connect(_on_step.bind(1))
	slider_row.add_child(plus)

	var confirm_row := HBoxContainer.new()
	confirm_row.add_theme_constant_override("separation", 10)
	vbox.add_child(confirm_row)
	var cancel := Button.new()
	cancel.text = tr("common_cancel")
	cancel.custom_minimum_size = Vector2(210, 84)
	cancel.add_theme_font_size_override("font_size", UIScale.s(28))
	cancel.pressed.connect(func() -> void: _raise_panel.visible = false)
	confirm_row.add_child(cancel)
	var ok := Button.new()
	ok.text = tr("common_confirm")
	ok.custom_minimum_size = Vector2(210, 84)
	ok.add_theme_font_size_override("font_size", UIScale.s(28))
	ok.pressed.connect(_on_confirm_raise)
	confirm_row.add_child(ok)
	_raise_panel.visible = false


func _build_confirm_panel() -> void:
	# 二次确认弹层（R-7.3.5：All-in / 免费过牌时弃牌）
	_confirm_panel = PanelContainer.new()
	_confirm_panel.position = Vector2(140, 60)
	_confirm_panel.size = Vector2(760, 220)
	add_child(_confirm_panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	_confirm_panel.add_child(vbox)
	_confirm_label = Label.new()
	_confirm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_label.add_theme_font_size_override("font_size", UIScale.s(30))
	vbox.add_child(_confirm_label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	vbox.add_child(row)
	var no := Button.new()
	no.text = tr("common_cancel")
	no.custom_minimum_size = Vector2(300, 88)
	no.add_theme_font_size_override("font_size", UIScale.s(30))
	no.pressed.connect(func() -> void: _confirm_panel.visible = false)
	row.add_child(no)
	var yes := Button.new()
	yes.text = tr("common_confirm")
	yes.custom_minimum_size = Vector2(300, 88)
	yes.add_theme_font_size_override("font_size", UIScale.s(30))
	yes.pressed.connect(_on_confirmed)
	row.add_child(yes)
	_confirm_panel.visible = false


func _build_preselect_row() -> void:
	var row := HBoxContainer.new()
	row.position = Vector2(10, 240)
	row.size = Vector2(1020, 52)
	row.add_theme_constant_override("separation", 20)
	add_child(row)
	_pre_check_fold = CheckBox.new()
	_pre_check_fold.text = tr("table_preselect_check_fold")
	_pre_check_fold.add_theme_font_size_override("font_size", UIScale.s(24))
	_pre_check_fold.toggled.connect(_on_preselect_toggle.bind("check_fold"))
	row.add_child(_pre_check_fold)
	_pre_check = CheckBox.new()
	_pre_check.text = tr("table_preselect_check")
	_pre_check.add_theme_font_size_override("font_size", UIScale.s(24))
	_pre_check.toggled.connect(_on_preselect_toggle.bind("check"))
	row.add_child(_pre_check)
	_pre_call_any = CheckBox.new()
	_pre_call_any.text = tr("table_preselect_call_any")
	_pre_call_any.add_theme_font_size_override("font_size", UIScale.s(24))
	_pre_call_any.toggled.connect(_on_preselect_toggle.bind("call_any"))
	row.add_child(_pre_call_any)


## —— 对外接口 ——


## 显示行动按钮（轮到英雄）；legal 来自 get_legal_actions
func show_actions(legal: Dictionary, pot: int, bb: int, my_stack: int) -> void:
	_legal = legal
	_pot = pot
	_bb = bb
	_my_stack = my_stack
	_set_preselect_visible(false)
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


## 非我行动时显示预选（R-7.3.4）
func show_preselect(facing_bet: bool) -> void:
	hide_actions()
	_set_preselect_visible(true)
	_pre_check_fold.visible = true
	_pre_check.visible = not facing_bet
	_pre_call_any.visible = true


## 轮到英雄时消费预选：仍合法则返回动作，否则返回空
func consume_preselect(legal: Dictionary) -> Dictionary:
	var choice := preselect
	preselect = ""
	_pre_check_fold.set_pressed_no_signal(false)
	_pre_check.set_pressed_no_signal(false)
	_pre_call_any.set_pressed_no_signal(false)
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


func _on_preselect_toggle(pressed: bool, kind: String) -> void:
	preselect = kind if pressed else ""
	if pressed:
		for pair in [[_pre_check_fold, "check_fold"], [_pre_check, "check"], [_pre_call_any, "call_any"]]:
			if pair[1] != kind:
				pair[0].set_pressed_no_signal(false)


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
			_ask_confirm(tr("table_confirm_allin"), {"type": "call"})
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
		_ask_confirm(tr("table_confirm_allin"), action)  # R-7.3.5 All-in 二次确认
		return
	_emit(action)


func _ask_confirm(text: String, action: Dictionary) -> void:
	_confirm_label.text = text
	_confirm_action = action
	_confirm_panel.visible = true


func _on_confirmed() -> void:
	_confirm_panel.visible = false
	_emit(_confirm_action)


func _emit(action: Dictionary) -> void:
	hide_actions()
	AudioManager.play_sfx("button")
	action_chosen.emit(action)
