extends Control
## 离桌结算页（PRD 7.1）：读 SceneRouter.params 里的 {net, hands, duration, best_category}，
## 居中大卡片展示本次盈亏 / 手数 / 时长 / 最佳牌型 / 余额现值，按钮回大厅。
## 流程页：不挂底部导航、不给返回箭头（CTA 就是「回大厅」）。

const CARD_WIDTH := 920.0
## 净盈亏数字背后垫的筹码纹饰
const CHIP_SIZE := 150.0
## 净盈亏数字的滚动计数时长
const COUNT_UP_SEC := 0.7

var _net_label: Label
var _net_target := 0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var params: Dictionary = SceneRouter.params
	var net := int(params.get("net", 0))
	var hands := int(params.get("hands", 0))
	var duration := int(params.get("duration", 0))
	var best_category := int(params.get("best_category", 0))

	var shell := PageShell.make(tr("session_title"), "", "")
	add_child(shell)
	shell.body.alignment = BoxContainer.ALIGNMENT_CENTER
	shell.body.add_child(_build_card(net, hands, duration, best_category))

	AudioManager.play_sfx("win_big" if net > 0 else "win_small")


func _build_card(net: int, hands: int, duration: int, best_category: int) -> Control:
	var center := CenterContainer.new()

	var panel := GoldPanel.new()
	panel.padding = 44
	panel.custom_minimum_size = Vector2(CARD_WIDTH, 0)
	center.add_child(panel)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 20)
	panel.add_child(content)

	content.add_child(PokerStyle.ornament(CARD_WIDTH - 160))
	content.add_child(_build_net_block(net))
	content.add_child(PokerStyle.ornament(CARD_WIDTH - 160))

	content.add_child(StatRow.make(tr("session_hands"), str(hands)))
	content.add_child(StatRow.make(tr("session_duration"), _format_duration(duration)))
	# PRD 7.1 清单：获得 XP 与连胜
	var params := SceneRouter.params
	content.add_child(StatRow.make(
		tr("session_xp"), "+%d" % int(params.get("xp_gained", 0))))
	content.add_child(StatRow.make(
		tr("session_streak"), str(int(params.get("win_streak", 0)))))
	if best_category > 0:
		content.add_child(StatRow.make(
			tr("session_best_hand"), tr(HandRank.NAME_KEYS[best_category])))
	content.add_child(StatRow.make(
		tr("lobby_balance"), GameData.format_chips(PlayerData.balance)))

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 12)
	content.add_child(gap)

	var button := GoldButton.make(tr("session_back_lobby"), "gold", UIScale.HEAD)
	button.custom_minimum_size = Vector2(0, 112)
	button.pressed.connect(_on_back_pressed)
	content.add_child(button)

	return center


func _build_net_block(net: int) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)

	var caption := PokerStyle.body_label(
		tr("session_net"), UIScale.LABEL, PokerStyle.IVORY_DIM)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(caption)

	# CenterContainer 会把每个子节点按各自最小尺寸居中，正好用来做「筹码垫在数字后面」的叠放
	var stack := CenterContainer.new()
	stack.custom_minimum_size = Vector2(0, CHIP_SIZE)
	box.add_child(stack)

	var chip := PokerSkin.ornament_rect("poker_chip_256", Vector2(CHIP_SIZE, CHIP_SIZE))
	chip.modulate = Color(1, 1, 1, 0.22)
	stack.add_child(chip)

	var signed := StatRow.signed(net, true)
	_net_target = net
	_net_label = PokerStyle.title_label("", UIScale.DISPLAY, signed[1])
	stack.add_child(_net_label)
	_start_count_up()

	return box


## 数字从 0 滚上来，比直接跳出一个数字有分量。
func _start_count_up() -> void:
	if _net_target == 0:
		_net_label.text = _signed_exact(0)
		return
	var tween := create_tween()
	tween.tween_method(
		func(value: float) -> void: _net_label.text = _signed_exact(int(value)),
		0.0, float(_net_target), COUNT_UP_SEC).set_trans(Tween.TRANS_CUBIC)


func _signed_exact(amount: int) -> String:
	var text := GameData.format_chips_exact(amount)
	return ("+" + text) if amount > 0 else text


func _format_duration(seconds: int) -> String:
	var s := maxi(0, seconds)
	return "%02d:%02d" % [s / 60, s % 60]


func _on_back_pressed() -> void:
	AudioManager.play_sfx("button")
	SceneRouter.goto("lobby")
