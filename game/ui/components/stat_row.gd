class_name StatRow
extends HBoxContainer
## 「左标题 · 右数值」一行。资料页统计、分桌战绩、结算页明细、排行榜牌型分布共用。
##
## 行高只设下限不写死：大字号（text_scale 1.15）与英文长文案下由容器自己长高。

const MIN_HEIGHT := 76.0


## value_text 留空则只建标题，之后用 set_value() 填。
static func make(
	label_text: String, value_text: String = "", value_color: Color = PokerStyle.IVORY
) -> StatRow:
	var row := StatRow.new()
	row.custom_minimum_size = Vector2(0, MIN_HEIGHT)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 16)

	var label := PokerStyle.body_label(label_text, UIScale.BODY, PokerStyle.IVORY_DIM)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(label)

	var value := PokerStyle.body_label(
		value_text, UIScale.BODY, value_color, PokerType.numeric())
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.name = "Value"
	# 只挂列（add_column）的行不需要这个槽：隐藏的控件不占位也不吃 separation
	value.visible = value_text != ""
	row.add_child(value)
	return row


func set_value(text: String, color: Color = PokerStyle.IVORY) -> void:
	var value: Label = get_node("Value")
	value.visible = true
	value.text = text
	value.add_theme_color_override("font_color", color)


## 追加一列定宽数值（分桌战绩的「手数 / 总盈亏」）。返回 Label 供页面持有刷新。
func add_column(
	text: String, width: float, color: Color = PokerStyle.IVORY
) -> Label:
	var label := PokerStyle.body_label(text, UIScale.BODY, color, PokerType.numeric())
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.custom_minimum_size = Vector2(width, 0)
	add_child(label)
	return label


## 「正数加 +、正绿负珊瑚」——此前在 profile(×2) / session_summary / history /
## leaderboard 复制了 5 遍。返回 [文本, 颜色]。
static func signed(amount: int, exact: bool = false) -> Array:
	var text: String = GameData.format_chips_exact(amount) if exact \
		else GameData.format_chips(amount)
	if amount > 0:
		text = "+" + text
	return [text, PokerStyle.TEAL if amount >= 0 else PokerStyle.CORAL]
