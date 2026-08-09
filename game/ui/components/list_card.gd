class_name ListCard
extends GoldPanel
## 列表行/统计卡的通用外壳：一个 GoldPanel 里裹一条横向内容槽。
## 历史行、成就行、排行榜卡片都是这个形状，此前各自手写 StyleBoxFlat。

## 页面往这里塞内容
var row: HBoxContainer


## variant 复用 GoldPanel 的 glass / emerald / danger。
## min_height 只是下限，内容更高时由容器自己长（大字号与英文长文案）。
static func make(variant_name: String = "glass", min_height: float = 0.0) -> ListCard:
	var card := ListCard.new()
	card.variant = variant_name
	card.padding = 20
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if min_height > 0.0:
		card.custom_minimum_size = Vector2(0, min_height)

	card.row = HBoxContainer.new()
	card.row.add_theme_constant_override("separation", 16)
	card.add_child(card.row)
	return card


## 左侧固定宽度的图标 / 状态列。
func set_leading(control: Control, width: float = 76.0) -> void:
	control.custom_minimum_size.x = maxf(control.custom_minimum_size.x, width)
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(control)
	row.move_child(control, 0)
