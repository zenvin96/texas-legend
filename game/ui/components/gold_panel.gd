class_name GoldPanel
extends PanelContainer
## 金色玻璃面板：大厅每日奖励、弹层、商品卡等统一容器。
## variant: glass（半透明深底）/ emerald（翡翠绿实底）/ danger（珊瑚红描边）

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
	# 用了金框贴图时，内容至少让开描线厚度，避免压在金线上
	var inset := PokerSkin.FRAME_INSET if box is StyleBoxTexture else 0.0
	box.content_margin_left = maxf(padding, inset)
	box.content_margin_right = maxf(padding, inset)
	box.content_margin_top = maxf(padding * 0.75, inset)
	box.content_margin_bottom = maxf(padding * 0.75, inset)
	add_theme_stylebox_override("panel", box)
