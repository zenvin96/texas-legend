class_name GoldPanel
extends PanelContainer
## 统一面板容器：大厅每日奖励、弹层、商品卡等。
## variant: glass（平面深底 + 发丝边）/ emerald（呢面绿点染特性卡）/ danger（红色点染）

@export_enum("glass", "emerald", "danger") var variant: String = "glass":
	set(value):
		variant = value
		_apply()

@export var radius: int = PokerStyle.RADIUS_CARD:
	set(value):
		radius = value
		_apply()

@export var padding: int = 24:
	set(value):
		padding = value
		_apply()


func _ready() -> void:
	_apply()


func _apply() -> void:
	var box: StyleBox
	match variant:
		"emerald":
			box = PokerStyle.emerald_panel(radius)
		"danger":
			box = PokerStyle.danger_panel(radius)
		_:
			box = PokerStyle.glass(radius)
	box.content_margin_left = padding
	box.content_margin_right = padding
	box.content_margin_top = padding * 0.75
	box.content_margin_bottom = padding * 0.75
	add_theme_stylebox_override("panel", box)
